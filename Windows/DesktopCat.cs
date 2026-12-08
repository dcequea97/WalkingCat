using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace DesktopCat
{
    // MARK: animation clips
    //
    // The sheet is 8 rows of however many columns it was cut into.
    // Row 0 idle - 1 walk - 2 run - 3 sit - 4 sleep - 5 leap - 6 paw - 7 stretch

    sealed class Clip
    {
        /// Which row of the sheet this clip is cut from.
        public readonly int Row;
        /// Columns of that row, in play order.
        public readonly int[] Cols;
        public readonly double Fps;
        public readonly bool Loops;
        /// Columns played once before Cols: the sit-down, the crouch before a leap.
        public readonly int[] Intro;
        /// How long each frame is held, in play order. Empty means every frame
        /// lasts 1/Fps; a bite holds its contact frame longer than its lift.
        public readonly double[] Holds;

        public Clip(int row, int[] cols, double fps, bool loops)
            : this(row, cols, fps, loops, new int[0]) { }

        public Clip(int row, int[] cols, double fps, bool loops, int[] intro)
            : this(row, cols, fps, loops, intro, new double[0]) { }

        public Clip(int row, int[] cols, double fps, bool loops, int[] intro, double[] holds)
        {
            Row = row;
            Cols = cols;
            Fps = fps;
            Loops = loops;
            Intro = intro;
            Holds = holds;
        }
    }

    enum Action { Idle, Walk, Run, Chase, Sit, Sleep, Play, Pounce, Jump, Stretch, Trot, Stalk, Zoom, Roll, Crouch, Mount, Bite, Pinned, Kicked }

    // MARK: cat-to-cat behaviour

    /// What a cat is doing with the other cat, if anything.
    enum Social { None, Greet, Follow, Play, Leapfrog, Cuddle, Parade, Mirror, Bite }

    /// The stages of a mount-and-bite, in order.
    enum BiteStage { Off, Stalk, Crouch, Mount, Chomp, Leave }

    static class Clips
    {
        public static Clip For(Action a)
        {
            switch (a)
            {
                // Idle, sit, sleep and paw play back and forth, so the loop never
                // snaps from the last frame to the first. Walk and run are real
                // cycles, so reversing them would look like moonwalking.
                case Action.Idle:    return new Clip(0, new[] { 0, 1, 2, 3, 4, 5, 4, 3, 2, 1 }, 2.4, true);
                case Action.Walk:    return new Clip(1, new[] { 0, 1, 2, 3, 4, 5 }, 9, true);
                case Action.Run:     return new Clip(2, new[] { 0, 1, 2, 3, 4, 5 }, 14, true);
                case Action.Chase:   return new Clip(2, new[] { 0, 1, 2, 3, 4, 5 }, 14, true);
                case Action.Sit:     return new Clip(3, new[] { 1, 2, 3, 4, 5, 4, 3, 2 }, 2.4, true, new[] { 0 });
                case Action.Sleep:   return new Clip(4, new[] { 0, 1, 2, 3, 4, 5, 4, 3, 2, 1 }, 1.6, true);
                // The paw row also holds a lunge (columns 3-5): the pounce.
                case Action.Play:    return new Clip(6, new[] { 0, 1, 2, 1 }, 5, true);
                case Action.Pounce:  return new Clip(6, new[] { 3, 4, 5, 5 }, 8, false);
                case Action.Jump:    return new Clip(5, new[] { 1, 2, 3, 4, 5 }, 9, false, new[] { 0 });
                // Column 3 of the stretch row is the cat mirrored by mistake on the
                // sheet, so the stretch skips it and eases back out again.
                case Action.Stretch: return new Clip(7, new[] { 0, 1, 2, 4, 5, 4, 2, 1 }, 3.5, false);
                // The walk cycle played faster, for a brisk trot.
                case Action.Trot:    return new Clip(1, new[] { 0, 1, 2, 3, 4, 5 }, 13, true);
                // The two crouch frames of the leap row, crept along: the stalk.
                case Action.Stalk:   return new Clip(5, new[] { 5, 0 }, 1.6, true);
                // Zoomies: the run cycle at full tilt, with a bounce added in Move.
                case Action.Zoom:    return new Clip(2, new[] { 0, 1, 2, 3, 4, 5 }, 20, true);
                // The leap, played in the air while the view turns the cat right over.
                case Action.Roll:    return new Clip(5, new[] { 1, 2, 3, 4, 5 }, 7, true);
                // The mount-and-bite. The biter coils low, leaps onto the other cat
                // and chomps at its neck; the other cat lies down and kicks.
                case Action.Crouch:  return new Clip(5, new[] { 5, 0 }, 1.6, true);
                case Action.Mount:   return new Clip(5, new[] { 1, 2, 3, 4, 5 }, 9, false);
                // The teeth going down onto the neck, then coming back up. The contact
                // frame is held longer than the lift, so the bite reads as a bite.
                case Action.Bite:    return new Clip(6, new[] { 4, 3 }, 7, true, new int[0], new[] { 0.19, 0.1 });
                case Action.Pinned:  return new Clip(4, new[] { 0 }, 1, true);
                case Action.Kicked:  return new Clip(5, new[] { 0 }, 1, true);
                default: throw new ArgumentOutOfRangeException("a");
            }
        }
    }

    // MARK: which cat

    /// The two cats, each with its own sheet of frames.
    enum CatSheet { Cocoa = 0, Mango = 1 }

    /// How many cats live on the screen.
    enum CatChoice { Cocoa = 0, Mango = 1, Both = 2 }

    // MARK: window

    /// The window the cat is drawn into: layered, click-through, always on top,
    /// and never activated. It never paints itself - Layered.Present hands it a
    /// premultiplied bitmap every frame.
    sealed class PetWindow : Form
    {
        const int WS_EX_TRANSPARENT = 0x00000020;
        const int WS_EX_TOOLWINDOW = 0x00000080;
        const int WS_EX_LAYERED = 0x00080000;
        const int WS_EX_NOACTIVATE = 0x08000000;

        public PetWindow()
        {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            TopMost = true;
            StartPosition = FormStartPosition.Manual;
            Size = new Size(1, 1);
        }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams p = base.CreateParams;
                p.ExStyle |= WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_LAYERED | WS_EX_NOACTIVATE;
                return p;
            }
        }
    }

    /// Per-pixel alpha for a form: UpdateLayeredWindow with a 32bpp ARGB DIB.
    static class Layered
    {
        [StructLayout(LayoutKind.Sequential)]
        public struct POINT { public int X; public int Y; }

        [StructLayout(LayoutKind.Sequential)]
        public struct SIZE { public int Cx; public int Cy; }

        [StructLayout(LayoutKind.Sequential, Pack = 1)]
        public struct BLENDFUNCTION
        {
            public byte BlendOp;
            public byte BlendFlags;
            public byte SourceConstantAlpha;
            public byte AlphaFormat;
        }

        const int ULW_ALPHA = 2;
        const byte AC_SRC_OVER = 0;
        const byte AC_SRC_ALPHA = 1;

        [DllImport("user32.dll", SetLastError = true)]
        static extern bool UpdateLayeredWindow(IntPtr hWnd, IntPtr hdcDst, ref POINT pptDst,
            ref SIZE psize, IntPtr hdcSrc, ref POINT pptSrc, int crKey,
            ref BLENDFUNCTION pblend, int dwFlags);

        [DllImport("user32.dll")]
        static extern IntPtr GetDC(IntPtr hWnd);

        [DllImport("user32.dll")]
        static extern int ReleaseDC(IntPtr hWnd, IntPtr hDC);

        [DllImport("gdi32.dll")]
        static extern IntPtr CreateCompatibleDC(IntPtr hDC);

        [DllImport("gdi32.dll")]
        static extern bool DeleteDC(IntPtr hDC);

        [DllImport("gdi32.dll")]
        static extern IntPtr SelectObject(IntPtr hDC, IntPtr hObject);

        [DllImport("gdi32.dll")]
        static extern bool DeleteObject(IntPtr hObject);

        /// Moves the window to (x, y) in screen pixels and replaces its
        /// contents with the bitmap. The bitmap must be premultiplied.
        public static void Present(Form form, Bitmap bitmap, int x, int y)
        {
            IntPtr screenDc = GetDC(IntPtr.Zero);
            IntPtr memDc = CreateCompatibleDC(screenDc);
            IntPtr hBitmap = bitmap.GetHbitmap(Color.FromArgb(0));
            IntPtr previous = SelectObject(memDc, hBitmap);
            try
            {
                var dst = new POINT { X = x, Y = y };
                var size = new SIZE { Cx = bitmap.Width, Cy = bitmap.Height };
                var src = new POINT { X = 0, Y = 0 };
                var blend = new BLENDFUNCTION
                {
                    BlendOp = AC_SRC_OVER,
                    BlendFlags = 0,
                    SourceConstantAlpha = 255,
                    AlphaFormat = AC_SRC_ALPHA
                };
                UpdateLayeredWindow(form.Handle, screenDc, ref dst, ref size, memDc,
                    ref src, 0, ref blend, ULW_ALPHA);
            }
            finally
            {
                SelectObject(memDc, previous);
                DeleteObject(hBitmap);
                DeleteDC(memDc);
                ReleaseDC(IntPtr.Zero, screenDc);
            }
        }
    }

    // MARK: the pet

    sealed class CatPet
    {
        // MARK tuning
        const double WalkSpeed = 62;
        const double TrotSpeed = 125;
        const double RunSpeed = 210;
        const double StalkSpeed = 26;
        const double JumpHeight = 120;
        const double JumpDuration = 0.55;
        const double RollHeight = 90;
        const double RollDuration = 0.75;
        const double FadeDuration = 0.14;
        const double ChaseCooldown = 5;
        /// Cat attitude: how often a click actually gets a reaction.
        const double AttentionChance = 0.3;
        /// Less chasing: how often a darting cursor is worth the trouble at all.
        const double ChaseChance = 0.35;
        const double PounceSpeed = 300;
        const double SocialChance = 0.6;
        /// Further apart than this the cats can't see each other, so they only follow.
        const double GreetRange = 520;
        // The mount-and-bite, as fractions of the pinned cat's frame width:
        // where its neck is, where the biter's head is, and how high the biter
        // rides with its paws beside the other cat's body.
        const double BiteNeck = 0.55;
        const double BiteHead = 0.85;
        const double BiteRide = 0.3;
        /// How long each part of the bite lasts.
        const double BiteCrouch = 0.3;
        const double BiteMount = 0.56;
        const double BiteChomp = 1.45;
        const double BiteLeave = 0.6;
        /// How high the biter arcs over the other cat, in ride heights.
        const double BiteHop = 2;
        const int VK_LBUTTON = 0x01;
        const int VK_RBUTTON = 0x02;

        static readonly Random Rng = new Random();

        // MARK state
        readonly CatSheet sheet;
        /// Where this cat aims relative to the cursor, so two cats don't stack.
        readonly double targetOffset;
        readonly PetWindow window = new PetWindow();
        /// Keyed "r<row>c<col>", so a sheet cut into more columns just works.
        readonly Dictionary<string, Bitmap> frames = new Dictionary<string, Bitmap>();
        readonly Timer tickTimer = new Timer { Interval = 16 };
        readonly Timer reactTimer = new Timer { Interval = 300 };
        readonly Timer wakeTimer = new Timer { Interval = 1000 };

        Bitmap surface;          // what the window shows
        Graphics paint;
        byte[] pixels = new byte[0];
        Bitmap previous;        // the frame being cross-faded from
        int w = 1, h = 1;       // the scaled size of the biggest frame
        int baseW = 1, baseH = 1;   // its size as drawn on the sheet
        double scale = 1;

        Action action = Action.Idle;
        Clip clip = Clips.For(Action.Idle);
        double clipTime;
        int framePos;
        double fade = 1;
        bool facingLeft;
        /// Which way the cat is travelling: 1 to the right, -1 to the left.
        double direction = 1;

        double x;                // world x of the cat's feet
        double jumpOffset;
        double jumpT;
        /// The arc of the current jump: a leapfrog takes a longer, higher one.
        double jumpHeight = JumpHeight;
        double jumpDuration = JumpDuration;
        /// Sideways speed while airborne or lunging; 0 for a jump on the spot.
        double jumpVX;
        double lunge;
        /// Turn of the whole cat, in degrees: the barrel roll.
        double rotation;
        double stalkUntil;
        double zoomFlipIn;
        bool pendingSleep;
        double decisionIn = 2;
        double cooldown;
        double mouseStillFor;
        double dartUntil;
        double clock;
        double lastTick;
        Point lastMouse;

        /// The other cat, when two are on screen.
        public CatPet Partner;
        Social social = Social.None;
        double socialUntil;
        double socialCooldown;
        /// When the current session began: the mirror routine is timed off the
        /// cat that started it, so both cats change move at the same moment.
        double socialStart;
        /// In a game of chase, whether this cat is the one doing the chasing.
        bool isChaser;
        /// In a game of chase, when the next pounce is allowed.
        double pounceReadyAt;
        /// The stage of the mount-and-bite. The biter keeps it; the cat being
        /// bitten reads it off the other cat.
        public BiteStage biteStage = BiteStage.Off;
        /// When the current stage of the bite started.
        double biteStart;
        /// Where the biter leaps from, and where it lands on the other cat.
        double biteFromX, biteToX;
        /// The frame of the chomp cycle the biter is on, so it knows when the
        /// teeth land.
        int biteFrame = -1;
        /// When the pinned cat should kick, and when the kick is over.
        double biteKickAt, biteKickEnd;

        /// The button is down on the cat (it might be a stroke rather than a click).
        bool pressing;
        Point pressPoint;
        double pressAt;
        /// Being stroked: the cat settles down, and dozes off if it goes on.
        bool petting;
        double pettedFor;

        bool lastLeft, lastRight;
        double lastClickAt;
        Point lastClickPoint;
        Point reactAt;

        /// True while the cat is off doing its own thing.
        public bool IsAway;
        public DateTime? AwayUntil;

        /// Called when the cat goes away or comes back, so the menu can reflect
        /// it. (System.Action: plain "Action" is this file's animation enum.)
        public System.Action OnAwayChange;

        /// The cat's painted rectangle in screen coordinates (for click tests).
        public Rectangle CatRect;

        public CatPet(CatSheet sheet, double targetOffset)
        {
            this.sheet = sheet;
            this.targetOffset = targetOffset;

            LoadFrames();

            tickTimer.Tick += Tick;
            reactTimer.Tick += (s, e) =>
            {
                reactTimer.Stop();
                // Still held: a stroke, which Stroke picks up from here.
                if (!pressing) React(reactAt);
            };
            wakeTimer.Tick += (s, e) => { wakeTimer.Stop(); ComeBack(); };
        }

        // MARK setup

        void LoadFrames()
        {
            string dir = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Frames");
            string prefix = sheet == CatSheet.Cocoa ? "a_" : "b_";
            foreach (string path in Directory.GetFiles(dir, prefix + "*.png"))
            {
                // "a_r3c2.png" -> "r3c2"
                string name = Path.GetFileNameWithoutExtension(path);
                frames[name.Substring(prefix.Length)] = new Bitmap(path);
            }

            List<Bitmap> loaded = frames.Values.ToList();
            if (loaded.Count > 0)
            {
                baseW = loaded.Max(f => f.Width);
                baseH = loaded.Max(f => f.Height);
            }
            else
            {
                Trace.WriteLine("CatPet: no frames found in " + dir + " for " + sheet);
            }

            SetScale(scale);
        }

        /// Resize the cat (1 = as drawn on the sheet). The next tick repaints.
        public void SetScale(double value)
        {
            scale = value;
            w = Math.Max(1, (int)Math.Round(baseW * scale));
            h = Math.Max(1, (int)Math.Round(baseH * scale));

            if (paint != null) paint.Dispose();
            if (surface != null) surface.Dispose();
            surface = new Bitmap(w, h, PixelFormat.Format32bppArgb);
            paint = Graphics.FromImage(surface);
            // Pixel art stays crisp at full size; shrinking it needs smoothing.
            paint.InterpolationMode = scale < 1
                ? InterpolationMode.HighQualityBicubic
                : InterpolationMode.NearestNeighbor;
        }

        public Icon TrayIcon
        {
            get
            {
                Bitmap first;
                if (!frames.TryGetValue("r0c0", out first)) return null;
                using (var icon = new Bitmap(32, 32, PixelFormat.Format32bppArgb))
                using (Graphics g = Graphics.FromImage(icon))
                {
                    g.Clear(Color.Transparent);
                    double scale = Math.Min(32.0 / first.Width, 32.0 / first.Height);
                    int iw = (int)(first.Width * scale), ih = (int)(first.Height * scale);
                    g.DrawImage(first, (32 - iw) / 2, (32 - ih) / 2, iw, ih);
                    // ponytail: the HICON leaks once per cat switch; destroy it if that ever matters
                    return Icon.FromHandle(icon.GetHicon());
                }
            }
        }

        public void Start()
        {
            // Start on the screen the cursor is on.
            Point mouse = Cursor.Position;
            Rectangle b = Screen.FromPoint(mouse).Bounds;
            x = (b.Left + b.Right) / 2.0 + targetOffset * 2;
            lastMouse = mouse;

            window.Show();
            lastTick = Now;
            Place();
            tickTimer.Start();
        }

        /// Take the cat off the screen for good (used when switching cats).
        public void Dismiss()
        {
            tickTimer.Stop();
            reactTimer.Stop();
            wakeTimer.Stop();
            window.Close();
        }

        // MARK going away

        /// Double click: the cat slips off for 15 to 45 minutes.
        public void Vanish()
        {
            if (IsAway) return;
            IsAway = true;
            social = Social.None;
            double away = 15 * 60 + Rng.NextDouble() * 30 * 60;
            AwayUntil = DateTime.Now.AddSeconds(away);
            reactTimer.Stop();
            tickTimer.Stop();
            window.Hide();
            if (OnAwayChange != null) OnAwayChange();

            wakeTimer.Interval = (int)(away * 1000);
            wakeTimer.Start();
        }

        /// Bring the cat back early.
        public void CallBack()
        {
            if (!IsAway) return;
            wakeTimer.Stop();
            ComeBack();
        }

        void ComeBack()
        {
            if (!IsAway) return;
            IsAway = false;
            AwayUntil = null;
            window.Show();
            lastTick = Now;
            tickTimer.Start();
            SetAction(Action.Stretch);
            if (OnAwayChange != null) OnAwayChange();
        }

        /// The bottom edge of the screen the cat is standing on. Displays can
        /// sit at different heights, so the floor is looked up per position
        /// rather than taken from the union.
        static int FloorAt(double x)
        {
            Screen[] screens = Screen.AllScreens;
            foreach (Screen s in screens)
            {
                if (x >= s.Bounds.Left && x <= s.Bounds.Right) return s.Bounds.Bottom;
            }
            Screen nearest = screens
                .OrderBy(s => Math.Abs((s.Bounds.Left + s.Bounds.Right) / 2.0 - x))
                .FirstOrDefault();
            return nearest == null ? 0 : nearest.Bounds.Bottom;
        }

        /// The stretch of screen the cat can walk on: the whole desktop, minus
        /// half a cat at each end so it never hangs off the edge.
        void UpdateSpan()
        {
            Rectangle v = SystemInformation.VirtualScreen;
            double half = w / 2.0;
            lo = Math.Min(v.Left + half, v.Right - half);
            hi = Math.Max(v.Left + half, v.Right - half);
        }

        double lo, hi;

        // MARK frame

        void Tick(object sender, EventArgs e)
        {
            double dt = Now - lastTick;
            lastTick = Now;
            if (dt < 0.001) return;   // two timer ticks back to back
            if (dt > 0.1) dt = 0.1;   // the machine was busy: don't teleport

            clock += dt;
            Point mouse = Cursor.Position;
            double moved = Dist(mouse, lastMouse);
            lastMouse = mouse;
            mouseStillFor = moved > 1.5 ? 0 : mouseStillFor + dt;
            cooldown = Math.Max(0, cooldown - dt);

            // A darting cursor is worth chasing.
            if (moved / dt > 450) dartUntil = clock + 1.5;

            UpdateSpan();
            ReadClicks(mouse);
            if (IsAway) return;

            Stroke(mouse, dt);
            AdvanceClip(dt);
            Move(dt, mouse);
            // A bite is a commitment: a chase in the middle of it would break
            // the mount in half. A click still ends it (see React).
            if (cooldown == 0 && !petting && clock < dartUntil && social != Social.Bite
                && Math.Abs(AimX(mouse) - x) > 130)
            {
                switch (action)
                {
                    case Action.Idle:
                    case Action.Walk:
                    case Action.Trot:
                    case Action.Sit:
                    case Action.Play:
                    case Action.Stalk:
                    case Action.Zoom:
                        // Less chasing: most of the time the cursor isn't worth
                        // it. The cooldown is spent either way, or this rolls
                        // every frame.
                        cooldown = ChaseCooldown;
                        if (Rng.NextDouble() < ChaseChance) SetAction(Action.Chase);
                        break;
                    case Action.Sleep:
                        // A napping cat mostly sleeps through it too.
                        cooldown = ChaseCooldown;
                        if (Rng.NextDouble() < ChaseChance) SetAction(Action.Stretch);
                        break;
                }
            }
            Decide(dt, mouse);
            SocialStep(dt);
            Place();
        }

        /// The window ignores mouse events, so clicks are picked up by polling
        /// the button state at tick rate.
        // ponytail: a click shorter than one tick (~17ms) is missed; a low-level mouse hook if that ever matters
        void ReadClicks(Point mouse)
        {
            bool left = Down(VK_LBUTTON), right = Down(VK_RBUTTON);
            bool leftEdge = left && !lastLeft, rightEdge = right && !lastRight;
            lastLeft = left;
            lastRight = right;
            if (!left && pressing)
            {
                pressing = false;
                StopPetting();
            }
            if (!leftEdge && !rightEdge) return;

            Rectangle hit = CatRect;
            hit.Inflate(12, 12);
            if (!hit.Contains(mouse)) return;

            if (rightEdge)
            {
                React(mouse);
                return;
            }

            // A single click gets the cat's attention; a double click sends it
            // away for a while.
            double now = Now;
            bool isDouble = now - lastClickAt < 0.45 && Dist(mouse, lastClickPoint) < 14;
            lastClickAt = now;
            lastClickPoint = mouse;
            // Held down rather than clicked: Stroke turns that into petting.
            pressing = true;
            pressPoint = mouse;
            pressAt = now;
            if (isDouble)
            {
                reactTimer.Stop();
                Vanish();
            }
            else
            {
                // Wait a moment: the second click of a double click cancels this.
                reactTimer.Stop();
                reactAt = mouse;
                reactTimer.Start();
            }
        }

        /// Where this cat wants to be: the cursor, nudged so two cats don't pile
        /// up on the same spot.
        double AimX(Point mouse)
        {
            return mouse.X + targetOffset;
        }

        /// Holding the button down on the cat is a stroke, not a click: the cat
        /// settles down, and if it goes on long enough it dozes off.
        void Stroke(Point mouse, double dt)
        {
            if (!pressing) return;
            if (!petting && Now - pressAt > 0.6 && Dist(mouse, pressPoint) < 60)
            {
                Rectangle hit = CatRect;
                hit.Inflate(12, 12);
                if (hit.Contains(mouse))
                {
                    petting = true;
                    pettedFor = 0;
                    EndSocial();            // a stroke comes before the other cat
                    SetAction(Action.Sit);
                }
            }
            if (petting)
            {
                pettedFor += dt;
                if (pettedFor > 6 && action == Action.Sit) SetAction(Action.Sleep);
            }
        }

        void StopPetting()
        {
            if (!petting) return;
            petting = false;
            if (action == Action.Sit) SetAction(Action.Idle);
            decisionIn = 1;
        }

        void AdvanceClip(double dt)
        {
            clipTime += dt;
            int count = clip.Intro.Length + clip.Cols.Length;
            while (clipTime >= FrameDuration(framePos))
            {
                clipTime -= FrameDuration(framePos);
                framePos++;
                if (framePos >= count)
                {
                    if (clip.Loops)
                    {
                        framePos = clip.Intro.Length;   // the intro plays once
                    }
                    else
                    {
                        framePos = count - 1;
                        EndOfClip();
                        break;
                    }
                }
            }
            if (fade < 1) fade = Math.Min(1, fade + dt / FadeDuration);
        }

        /// How long the frame on screen stays there.
        double FrameDuration(int pos)
        {
            if (pos < clip.Holds.Length) return clip.Holds[pos];
            return 1.0 / clip.Fps;
        }

        Bitmap CurrentImage
        {
            get
            {
                int col = framePos < clip.Intro.Length ? clip.Intro[framePos] : clip.Cols[framePos - clip.Intro.Length];
                Bitmap image;
                return frames.TryGetValue("r" + clip.Row + "c" + col, out image) ? image : null;
            }
        }

        void EndOfClip()
        {
            switch (action)
            {
                case Action.Pounce:
                case Action.Jump:
                case Action.Stretch:
                    SetAction(Action.Idle);
                    break;
            }
        }

        // MARK movement

        void Move(double dt, Point mouse)
        {
            jumpOffset = 0;              // set again by the actions that leave the ground
            switch (action)
            {
                case Action.Walk:
                    facingLeft = direction < 0;
                    Step(direction * WalkSpeed * dt);
                    break;
                case Action.Trot:
                    facingLeft = direction < 0;
                    Step(direction * TrotSpeed * dt);
                    break;
                case Action.Stalk:
                    // Creep along low, then spring.
                    facingLeft = direction < 0;
                    Step(direction * StalkSpeed * dt);
                    if (clock >= stalkUntil) StartPounce(PounceSpeed);
                    break;
                case Action.Zoom:
                    // Zoomies: sprint about, doubling back at random, bouncing along.
                    zoomFlipIn -= dt;
                    if (zoomFlipIn <= 0)
                    {
                        direction = -direction;
                        zoomFlipIn = 0.35 + Rng.NextDouble() * 0.75;
                    }
                    facingLeft = direction < 0;
                    jumpOffset = Math.Abs(Math.Sin(clock * 13)) * 16;
                    Step(direction * RunSpeed * 1.6 * dt);
                    break;
                case Action.Roll:
                    // A barrel roll: the leap, with the whole cat turning right over.
                    jumpT += dt;
                    double r = Math.Min(1, jumpT / RollDuration);
                    jumpOffset = RollHeight * (4 * r * (1 - r));
                    rotation = direction * 360 * r;   // GDI+ turns clockwise for positive
                    if (r >= 1) SetAction(Action.Idle);
                    break;
                case Action.Pounce:
                    if (lunge != 0)
                    {
                        facingLeft = direction < 0;
                        Step(lunge * dt);
                    }
                    break;
                case Action.Run:
                    facingLeft = direction < 0;
                    Step(direction * RunSpeed * dt);
                    break;
                case Action.Chase:
                    // The cursor can sit past the end of the cat's stretch of screen:
                    // chase the closest point on it, so the cat never runs in circles.
                    double dx = Math.Min(Math.Max(AimX(mouse), lo), hi) - x;
                    if (Math.Abs(dx) > 26)
                    {
                        direction = dx < 0 ? -1 : 1;
                        facingLeft = direction < 0;
                        Step(direction * RunSpeed * dt);
                    }
                    else if (mouse.Y < FloorAt(x) - 70)
                    {
                        // The cursor is up in the air: pounce at it.
                        SetAction(Action.Jump);
                        jumpT = 0;
                    }
                    else
                    {
                        SetAction(Action.Play);
                    }
                    break;
                case Action.Jump:
                    // Crouch first: the arc starts once the wind-up frame is done.
                    if (framePos < clip.Intro.Length) break;
                    jumpT += dt;
                    double t = Math.Min(1, jumpT / jumpDuration);
                    jumpOffset = jumpHeight * (4 * t * (1 - t));
                    if (jumpVX != 0) Step(jumpVX * dt);
                    if (t >= 1) SetAction(Action.Idle);
                    break;
            }

            // Turn to face the cursor when standing still.
            if (action == Action.Idle || action == Action.Sit || action == Action.Sleep)
            {
                if (mouse.X < x - 12) facingLeft = true;
                else if (mouse.X > x + 12) facingLeft = false;
            }
        }

        /// Spring forward, in the direction the cat is travelling.
        void StartPounce(double speed)
        {
            SetAction(Action.Pounce);
            if (speed == 0) return;       // on the spot: keep facing where it was
            facingLeft = direction < 0;
            lunge = direction * speed;
        }

        void Step(double delta)
        {
            double span = hi - lo;
            if (span <= 1) return;
            x += delta;

            if (pendingSleep)
            {
                // Trotting off to bed: stop at the edge instead of wrapping round.
                if (x < lo)
                {
                    x = lo;
                    StartSleeping();
                }
                else if (x > hi)
                {
                    x = hi;
                    StartSleeping();
                }
                return;
            }

            // Run off one edge and come back in on the other, like an endless runner.
            if (x > hi) x -= span;
            else if (x < lo) x += span;
        }

        // MARK decisions

        void Decide(double dt, Point mouse)
        {
            decisionIn -= dt;
            if (decisionIn > 0) return;
            decisionIn = 2.5 + Rng.NextDouble() * 4.0;

            if (social != Social.None || petting) return;   // busy with the other cat, or being stroked

            if (action == Action.Sleep)
            {
                if (mouseStillFor < 1.0)
                {
                    pendingSleep = false;
                    SetAction(Action.Stretch);
                }
                return;
            }
            // Don't interrupt a chase or a one-shot animation.
            if (action == Action.Chase || action == Action.Pounce
                || action == Action.Jump || action == Action.Stretch
                || action == Action.Roll) return;

            // Drowsy: trot off to the edge and curl up on the taskbar.
            if (mouseStillFor > 16 && Rng.NextDouble() < 0.5)
            {
                pendingSleep = true;
                direction = 1;                    // trot off towards the right edge
                bool far = SystemInformation.VirtualScreen.Right - x > 300;
                SetAction(far ? Action.Run : Action.Walk);
                return;
            }

            // Two cats on screen: say hello, play, or tag along.
            CatPet other = Partner;
            if (other != null && cooldown == 0 && clock >= socialCooldown && IsFree)
            {
                if (other.action == Action.Sleep && !other.IsAway && Rng.NextDouble() < 0.4)
                {
                    // The other cat is having a nap: go and curl up beside it.
                    Join(Social.Cuddle, true, 20 + Rng.NextDouble() * 20);
                    return;
                }
                if (other.IsFree && Rng.NextDouble() < SocialChance)
                {
                    StartSocial(other);
                    return;
                }
            }

            // Otherwise, pot about.
            double roll = Rng.NextDouble();
            if (roll < 0.30) SetAction(Action.Idle);
            else if (roll < 0.52) { SetAction(Action.Walk); direction = Rng.Next(2) == 0 ? 1 : -1; }
            else if (roll < 0.62) { SetAction(Action.Trot); direction = Rng.Next(2) == 0 ? 1 : -1; }
            else if (roll < 0.74) SetAction(Action.Sit);
            else if (roll < 0.82) SetAction(Action.Play);
            else if (roll < 0.88) SetAction(Action.Stretch);
            else if (roll < 0.94) { zoomFlipIn = 0.4 + Rng.NextDouble() * 0.6; SetAction(Action.Zoom); }
            else
            {
                // Stalk towards the cursor if it is anywhere near, otherwise at nothing.
                direction = Math.Abs(mouse.X - x) < 600 ? (mouse.X < x ? -1 : 1) : (Rng.Next(2) == 0 ? 1 : -1);
                stalkUntil = clock + 1.5 + Rng.NextDouble() * 1.5;
                SetAction(Action.Stalk);
            }
        }

        void StartSleeping()
        {
            pendingSleep = false;
            SetAction(Action.Sleep);
        }

        void React(Point point)
        {
            // Cat attitude: most of the time a click is beneath its notice. It
            // glances over and carries on with whatever it was doing.
            if (Rng.NextDouble() >= AttentionChance)
            {
                facingLeft = point.X < x;
                return;
            }
            EndSocial();                       // the user always comes first
            cooldown = 1.5;
            facingLeft = point.X < x;
            if (action == Action.Sleep)
            {
                SetAction(Action.Stretch);
            }
            else
            {
                switch (Rng.Next(5))
                {
                    case 0: SetAction(Action.Jump); break;
                    case 1: StartPounce(0); break;
                    case 2: SetAction(Action.Play); break;
                    case 3: direction = point.X < x ? -1 : 1; SetAction(Action.Roll); break;
                    default: SetAction(Action.Zoom); break;
                }
            }
        }

        // MARK cat-to-cat

        /// True while this cat can be socialised with: on screen, awake, not
        /// already busy with the other cat, and not mid one-shot animation.
        public bool IsFree
        {
            get
            {
                return !IsAway && !pendingSleep && !petting && social == Social.None
                    && action != Action.Sleep && action != Action.Chase
                    && action != Action.Pounce && action != Action.Jump
                    && action != Action.Stretch && action != Action.Roll;
            }
        }

        /// The other cat has started something: take part in it. The length is
        /// given rather than an end time, so each cat's own clock decides when it
        /// ends.
        public void Join(Social kind, bool chaser, double duration)
        {
            if (IsAway) return;
            social = kind;
            socialUntil = clock + duration;
            socialStart = clock;
            isChaser = chaser;
            pendingSleep = false;
            if (kind == Social.Greet)
            {
                SetAction(Action.Walk);
            }
            else if (kind == Social.Play)
            {
                direction = Rng.Next(2) == 0 ? 1 : -1;
                SetAction(Action.Run);
            }
            else if (kind == Social.Parade)
            {
                if (chaser) direction = Rng.Next(2) == 0 ? 1 : -1;
                SetAction(Action.Trot);
            }
            else if (kind == Social.Bite)
            {
                // The biter goes in for the kill. The cat being bitten sits and
                // watches it coming.
                biteStage = BiteStage.Stalk;
                if (!chaser) SetAction(Action.Sit);
            }
        }

        void StartSocial(CatPet other)
        {
            Social kind = Social.Follow;       // too far apart to say hello: catch up first
            if (Math.Abs(WrappedDx(other.x)) < GreetRange)
            {
                double roll = Rng.NextDouble();
                kind = roll < 0.22 ? Social.Greet : roll < 0.40 ? Social.Play
                     : roll < 0.52 ? Social.Leapfrog : roll < 0.64 ? Social.Bite
                     : roll < 0.78 ? Social.Parade : roll < 0.90 ? Social.Mirror : Social.Follow;
            }
            // A bite has to walk up to the other cat first, so it gets longer.
            double duration = kind == Social.Bite ? 20 : 7 + Rng.NextDouble() * 5;
            Join(kind, true, duration);
            // Everything but following takes two cats.
            if (kind != Social.Follow) other.Join(kind, false, duration);
        }

        void EndSocial()
        {
            if (social == Social.None) return;
            social = Social.None;
            socialCooldown = clock + 10 + Rng.NextDouble() * 15;
            biteStage = BiteStage.Off;
            biteKickAt = 0;
            if (action == Action.Sit || action == Action.Play
                || action == Action.Walk || action == Action.Run
                || action == Action.Trot || action == Action.Zoom || action == Action.Stalk)
            {
                SetAction(Action.Idle);
            }
            decisionIn = 1;
        }

        /// Whether the other cat is still part of what this cat is doing.
        bool Together(CatPet other)
        {
            switch (social)
            {
                case Social.Follow: return true;
                // A cat can curl up beside one that is already asleep.
                case Social.Cuddle: return other.action == Action.Sleep || other.social == Social.Cuddle;
                default: return other.social == social && other.action != Action.Sleep;
            }
        }

        /// Runs every frame while the cat is doing something with the other cat.
        void SocialStep(double dt)
        {
            if (social == Social.None) return;
            CatPet other = Partner;
            if (other == null || other.IsAway || action == Action.Chase || !Together(other))
            {
                EndSocial();                   // the other cat left, or the cursor took over
                return;
            }
            if (action == Action.Pounce || action == Action.Jump || action == Action.Roll) return; // mid-leap: finish it first

            double dx = WrappedDx(other.x);    // > 0 when the other cat is to the right
            double near = Math.Abs(dx);

            switch (social)
            {
                case Social.Greet:
                    if (action == Action.Sit)
                    {
                        Face(dx);
                        if (clock >= socialUntil) { SetAction(Action.Play); socialUntil = clock + 2.4; }
                    }
                    else if (action == Action.Play)
                    {
                        Face(dx);
                        if (clock >= socialUntil) EndSocial();
                    }
                    else if (near > w * 0.9)
                    {
                        Approach(dx, near, dt, 0);
                    }
                    else if (near < w * 0.6)
                    {
                        BackOff(dx, dt);      // on top of each other: take a step back first
                    }
                    else
                    {
                        SetAction(Action.Sit); // nose to nose
                        socialUntil = clock + 1.6;
                    }
                    break;

                case Social.Follow:
                    // Two thresholds (stop at 1.2 widths, set off again at 2), or the
                    // follower flips between walking and idling every frame.
                    bool moving = action == Action.Walk || action == Action.Run;
                    if (near > w * (moving ? 1.2 : 2.0))
                    {
                        Approach(dx, near, dt, 0);
                    }
                    else
                    {
                        if (moving) SetAction(Action.Idle);
                        Face(dx);
                    }
                    if (clock >= socialUntil) EndSocial();
                    break;

                case Social.Play:
                    if (isChaser)
                    {
                        if (clock < pounceReadyAt)
                        {
                            // One of them has just pounced: catch its breath and watch
                            // the other cat run off.
                            SetAction(Action.Idle);
                            Face(dx);
                        }
                        else if (near <= w * 0.7)
                        {
                            // Caught it: pounce, and now the other cat does the
                            // chasing. Neither pounces again for a moment, so the cat
                            // that just pounced gets time to run off.
                            SetAction(Action.Pounce);
                            isChaser = false;
                            other.isChaser = true;
                            // Each deadline is on its own cat's clock (see `Join`).
                            pounceReadyAt = clock + 1.5;
                            other.pounceReadyAt = other.clock + 1.5;
                        }
                        else
                        {
                            Approach(dx, near, dt, PounceSpeed);
                        }
                    }
                    else
                    {
                        // Being chased: keep running, and never through the chaser.
                        if ((dx < 0 && direction < 0) || (dx > 0 && direction > 0)) direction = -direction;
                        facingLeft = direction < 0;
                        SetAction(Action.Run);
                        Step(direction * RunSpeed * dt);
                    }
                    if (clock >= socialUntil) EndSocial();
                    break;

                case Social.Leapfrog:
                    // Take turns: one runs up and vaults over the other, who sits and
                    // watches. isChaser means "it is my turn to jump".
                    if (!isChaser)
                    {
                        Face(dx);
                        SetAction(Action.Sit);
                    }
                    else if (clock < pounceReadyAt)
                    {
                        SetAction(Action.Idle);    // just landed: wait for the other cat's turn
                        Face(dx);
                    }
                    else if (near < w * 0.9)
                    {
                        // Carry a cat and a half, so it comes down clear of the other.
                        SetAction(Action.Jump);
                        jumpHeight = 150;
                        jumpDuration = 0.6;
                        jumpVX = (dx < 0 ? -1 : 1) * w * 1.5 / jumpDuration;
                        isChaser = false;
                        other.isChaser = true;
                        // Each deadline is on its own cat's clock (see Join).
                        pounceReadyAt = clock + 1.4;
                        other.pounceReadyAt = other.clock + 1.0;
                    }
                    else
                    {
                        Approach(dx, near, dt, 0);
                    }
                    if (clock >= socialUntil) EndSocial();
                    break;

                case Social.Cuddle:
                    // Curl up together for a nap.
                    if (near > w * 0.85)
                    {
                        Approach(dx, near, dt, 0);
                    }
                    else if (near < w * 0.5)
                    {
                        BackOff(dx, dt);       // on top of each other: take a step back first
                    }
                    else
                    {
                        Face(dx);
                        SetAction(Action.Sleep);
                    }
                    if (clock >= socialUntil) EndSocial();
                    break;

                case Social.Parade:
                    // Trot along side by side, the way the leader goes. Whoever is
                    // behind hurries to catch up; whoever is ahead waits.
                    if (!isChaser) direction = other.direction;
                    double speed = TrotSpeed;
                    if (near > w * 1.6) speed = dx * direction > 0 ? RunSpeed : 0;
                    if (speed == 0)
                    {
                        SetAction(Action.Idle);
                        Face(dx);
                    }
                    else
                    {
                        SetAction(speed == RunSpeed ? Action.Run : Action.Trot);
                        facingLeft = direction < 0;
                        Step(direction * speed * dt);
                    }
                    if (clock >= socialUntil) EndSocial();
                    break;

                case Social.Mirror:
                    // The same moves at the same moment, like a little routine. The
                    // cat that started it calls the changes.
                    if (near > w * 1.1)
                    {
                        Approach(dx, near, dt, 0);
                    }
                    else if (near < w * 0.7)
                    {
                        BackOff(dx, dt);
                    }
                    else
                    {
                        Face(dx);
                        CatPet lead = isChaser ? this : other;
                        Action[] moves = { Action.Sit, Action.Play, Action.Jump, Action.Stretch, Action.Play, Action.Pounce };
                        Action next = moves[(int)((lead.clock - lead.socialStart) / 1.4) % moves.Length];
                        // Let a move that plays once finish before the next one.
                        if (action != next && action != Action.Jump
                            && action != Action.Pounce && action != Action.Stretch)
                        {
                            SetAction(next);
                        }
                    }
                    if (clock >= socialUntil) EndSocial();
                    break;

                case Social.Bite:
                    if (isChaser) BiteStep(dt, other);
                    else BittenStep(other);
                    break;
            }
        }

        // MARK: the mount and the bite

        /// The width of the frame the pinned cat lies in, and the width of the
        /// frame the biter bites in.
        double PinnedWidth
        {
            get
            {
                Bitmap f;
                return frames.TryGetValue("r4c0", out f) ? f.Width : baseW;
            }
        }

        double BiteHeadWidth
        {
            get
            {
                Bitmap f;
                return frames.TryGetValue("r6c4", out f) ? f.Width : baseW;
            }
        }

        /// How high the biter rides: its paws are beside the pinned cat's body.
        double RideHeight
        {
            get { return BiteRide * PinnedWidth * scale; }
        }

        /// Where the biter lands: its head on the other cat's neck. Whichever
        /// side it came from, the head ends up on the neck.
        double MountSpot(CatPet other)
        {
            double neck = (BiteNeck - 0.5) * PinnedWidth * scale;
            double head = (BiteHead - 0.5) * BiteHeadWidth * scale;
            return other.x + (WrappedDx(other.x) < 0 ? head - neck : neck - head);
        }

        /// Slow at the ends, quick in the middle.
        static double Smooth(double t)
        {
            return t * t * (3 - 2 * t);
        }

        /// The biter: up to the other cat, on top of it, and biting its neck.
        void BiteStep(double dt, CatPet other)
        {
            double dx = WrappedDx(other.x);
            double near = Math.Abs(dx);
            // The pair always face the same way, so the biter's head can reach
            // the other cat's neck whichever side it came from.
            bool mirrored = dx < 0;

            if (biteStage == BiteStage.Stalk)
            {
                if (near > w * 0.45)
                {
                    direction = dx < 0 ? -1 : 1;
                    SetAction(Action.Trot);      // Move does the stepping
                }
                else
                {
                    biteStage = BiteStage.Crouch;
                    biteStart = clock;
                    SetAction(Action.Crouch);
                }
            }
            else if (biteStage == BiteStage.Crouch)
            {
                // The wind-up: a beat of stillness before the leap.
                SetAction(Action.Crouch);
                if (clock >= biteStart + BiteCrouch)
                {
                    biteStage = BiteStage.Mount;
                    biteStart = clock;
                    biteFromX = x;
                    biteToX = MountSpot(other);
                    facingLeft = mirrored;
                    SetAction(Action.Mount);
                    window.BringToFront();        // the biter is drawn over the other cat
                }
            }
            else if (biteStage == BiteStage.Mount)
            {
                // The leap onto the other cat's back.
                double t = Math.Min(1, (clock - biteStart) / BiteMount);
                double e = Smooth(t);
                x = biteFromX + (biteToX - biteFromX) * e;
                jumpOffset = RideHeight * e + RideHeight * BiteHop * Math.Sin(Math.PI * t);
                if (t >= 1)
                {
                    biteStage = BiteStage.Chomp;
                    biteStart = clock;
                    biteFrame = -1;
                    SetAction(Action.Bite);
                }
            }
            else if (biteStage == BiteStage.Chomp)
            {
                // Chomp at the neck: the head goes down onto it and comes back up.
                x = biteToX;
                jumpOffset = RideHeight;
                if (framePos != biteFrame)
                {
                    biteFrame = framePos;
                    if (framePos == 0)
                    {
                        // The teeth land: press the head in, and make the other
                        // cat kick.
                        jumpOffset = RideHeight - 7;
                        rotation = -3;
                        other.biteKickAt = other.clock;
                    }
                    else
                    {
                        rotation = 0;
                    }
                }
                if (clock >= biteStart + BiteChomp)
                {
                    biteStage = BiteStage.Leave;
                    biteStart = clock;
                    biteFromX = x;
                    SetAction(Action.Mount);
                }
            }
            else if (biteStage == BiteStage.Leave)
            {
                // Hop off and land on the floor.
                double t = Math.Min(1, (clock - biteStart) / BiteLeave);
                double e = Smooth(t);
                x = biteFromX + (mirrored ? 1 : -1) * 0.45 * PinnedWidth * scale * e;
                jumpOffset = RideHeight * (1 - e);
                if (t >= 1)
                {
                    SetAction(Action.Idle);
                    EndSocial();
                }
            }
        }

        /// The cat being bitten: it goes down, kicks when the teeth land, and
        /// sits up again when the other cat hops off.
        void BittenStep(CatPet other)
        {
            // The pair face the same way, so the biter's head can reach the neck.
            facingLeft = WrappedDx(other.x) > 0;
            if (other.biteStage == BiteStage.Stalk || other.biteStage == BiteStage.Crouch)
            {
                SetAction(Action.Sit);              // watch it coming
            }
            else if (other.biteStage == BiteStage.Mount)
            {
                SetAction(Action.Pinned);            // brace for it
            }
            else if (other.biteStage == BiteStage.Chomp)
            {
                if (biteKickAt > 0 && clock >= biteKickAt)
                {
                    biteKickAt = 0;
                    biteKickEnd = clock + 0.2;
                    SetAction(Action.Kicked);        // it kicks its legs out
                }
                if (action == Action.Kicked && clock >= biteKickEnd) SetAction(Action.Pinned);
            }
            else if (other.biteStage == BiteStage.Leave)
            {
                SetAction(Action.Sit);               // sit up and shake it off
            }
        }

        /// Trot (or run, if it is a long way off) towards the other cat.
        void Approach(double dx, double distance, double dt, double speed)
        {
            direction = dx < 0 ? -1 : 1;
            facingLeft = direction < 0;
            bool fast = speed > 0 || distance > 320;
            SetAction(fast ? Action.Run : Action.Walk);
            Step(direction * (speed > 0 ? speed : fast ? RunSpeed : WalkSpeed) * dt);
        }

        /// Too close together: step back, still looking at the other cat.
        void BackOff(double dx, double dt)
        {
            direction = dx < 0 ? 1 : -1;
            facingLeft = dx < 0;
            SetAction(Action.Walk);
            Step(direction * WalkSpeed * dt);
        }

        void Face(double dx)
        {
            if (Math.Abs(dx) > 4) facingLeft = dx < 0;
        }

        /// Horizontal distance to the other cat measured the short way round the
        /// wrap-around, so the cats take the nearest way to each other.
        double WrappedDx(double otherX)
        {
            double span = hi - lo;
            double dx = otherX - x;
            if (span > 1)
            {
                if (dx > span / 2) dx -= span;
                else if (dx < -span / 2) dx += span;
            }
            return dx;
        }

        // MARK transitions

        void SetAction(Action next)
        {
            if (next == action) return;
            // "Trotting off to bed" only means anything while trotting. Anything
            // else (a chase, a click, the other cat) cancels the trip, or the
            // flag would keep the cat from wrapping round the edge and from
            // socialising.
            if (next != Action.Walk && next != Action.Run) pendingSleep = false;
            // Whatever the last leap or lunge left behind, the new action starts clean.
            rotation = 0;
            lunge = 0;
            jumpVX = 0;
            if (next == Action.Jump || next == Action.Roll) jumpT = 0;
            previous = CurrentImage;
            action = next;
            clip = Clips.For(next);
            clipTime = 0;
            framePos = 0;
            fade = 0;
        }

        // MARK placement

        void Place()
        {
            Bitmap current = CurrentImage;

            paint.Clear(Color.Transparent);
            if (fade < 1) DrawFrame(previous, 1 - fade);
            DrawFrame(current, fade);
            Premultiply(surface, ref pixels);

            // The frame is drawn bottom-aligned, so the window's bottom edge is
            // the cat's feet.
            int floor = FloorAt(x);
            int top = floor - 2 - (int)jumpOffset - h;
            Layered.Present(window, surface, (int)(x - w / 2.0), top);

            // Where the cat actually is, for click tests.
            if (current != null)
            {
                int cw = Scaled(current.Width), ch = Scaled(current.Height);
                CatRect = new Rectangle((int)(x - cw / 2.0),
                    floor - 2 - (int)jumpOffset - ch, cw, ch);
            }
        }

        /// Draws a frame (cross-faded) and mirrors it horizontally when the cat
        /// faces left.
        void DrawFrame(Bitmap image, double alpha)
        {
            if (image == null || alpha <= 0) return;
            using (var attributes = new ImageAttributes())
            {
                var matrix = new ColorMatrix();
                matrix.Matrix33 = (float)alpha;
                attributes.SetColorMatrix(matrix);

                if (rotation != 0)
                {
                    paint.TranslateTransform(w / 2f, h / 2f);
                    paint.RotateTransform((float)rotation);
                    paint.TranslateTransform(-w / 2f, -h / 2f);
                }
                if (facingLeft)
                {
                    paint.TranslateTransform(w, 0);
                    paint.ScaleTransform(-1, 1);
                }
                // feet stay on the floor line; body centred horizontally
                int iw = Scaled(image.Width), ih = Scaled(image.Height);
                paint.DrawImage(image,
                    new Rectangle((w - iw) / 2, h - ih, iw, ih),
                    0, 0, image.Width, image.Height, GraphicsUnit.Pixel, attributes);
                paint.ResetTransform();
            }
        }

        int Scaled(int pixels)
        {
            return Math.Max(1, (int)Math.Round(pixels * scale));
        }

        /// GDI+ hands back straight (non-premultiplied) alpha; UpdateLayeredWindow
        /// wants premultiplied, or the soft edges glow.
        static void Premultiply(Bitmap bitmap, ref byte[] buffer)
        {
            var area = new Rectangle(0, 0, bitmap.Width, bitmap.Height);
            BitmapData data = bitmap.LockBits(area, ImageLockMode.ReadWrite, PixelFormat.Format32bppArgb);
            try
            {
                int length = Math.Abs(data.Stride) * bitmap.Height;
                if (buffer.Length != length) buffer = new byte[length];
                Marshal.Copy(data.Scan0, buffer, 0, length);
                for (int i = 0; i < length; i += 4)
                {
                    int a = buffer[i + 3];
                    if (a == 255 || a == 0) continue;
                    buffer[i] = (byte)(buffer[i] * a / 255);
                    buffer[i + 1] = (byte)(buffer[i + 1] * a / 255);
                    buffer[i + 2] = (byte)(buffer[i + 2] * a / 255);
                }
                Marshal.Copy(buffer, 0, data.Scan0, length);
            }
            finally
            {
                bitmap.UnlockBits(data);
            }
        }

        // MARK helpers

        static double Now
        {
            get { return Stopwatch.GetTimestamp() / (double)Stopwatch.Frequency; }
        }

        static double Dist(Point a, Point b)
        {
            double dx = a.X - b.X, dy = a.Y - b.Y;
            return Math.Sqrt(dx * dx + dy * dy);
        }

        [DllImport("user32.dll")]
        static extern short GetAsyncKeyState(int vKey);

        static bool Down(int key)
        {
            return (GetAsyncKeyState(key) & 0x8000) != 0;
        }
    }

    // MARK: the app

    /// Desktop pet: a tray app (no taskbar window) that puts a cat on top of
    /// everything and lets it get on with its business.
    sealed class Tray : ApplicationContext
    {
        readonly NotifyIcon tray;
        readonly ToolStripMenuItem callBack;
        readonly ToolStripMenuItem[] choiceItems = new ToolStripMenuItem[3];
        readonly ToolStripMenuItem[] sizeItems = new ToolStripMenuItem[3];
        /// Large is the size the cats were drawn at; the others shrink from there.
        static readonly string[] SizeNames = { "Small", "Medium", "Large" };
        static readonly double[] SizeScales = { 0.45, 0.7, 1.0 };
        List<CatPet> pets = new List<CatPet>();
        CatChoice choice = CatChoice.Cocoa;
        double scale = 1;

        public Tray()
        {
            var cats = new ToolStripMenuItem("Cats");
            foreach (CatChoice c in new[] { CatChoice.Cocoa, CatChoice.Mango, CatChoice.Both })
            {
                var item = new ToolStripMenuItem(Title(c), null, (s, e) => SelectCats(c));
                choiceItems[(int)c] = item;
                cats.DropDownItems.Add(item);
            }

            var size = new ToolStripMenuItem("Size");
            foreach (int i in new[] { 0, 1, 2 })
            {
                var item = new ToolStripMenuItem(SizeNames[i], null, (s, e) => SelectSize(i));
                sizeItems[i] = item;
                size.DropDownItems.Add(item);
            }

            callBack = new ToolStripMenuItem("Call the cat back", null, (s, e) => CallBack());
            callBack.Enabled = false;

            var menu = new ContextMenuStrip();
            menu.Items.AddRange(new ToolStripItem[]
            {
                cats,
                size,
                callBack,
                new ToolStripSeparator(),
                new ToolStripMenuItem("Quit", null, (s, e) => ExitThread())
            });

            tray = new NotifyIcon { ContextMenuStrip = menu, Icon = SystemIcons.Application };
            tray.Visible = true;   // until the first cat's frame replaces the icon

            // Remember the last choice.
            int saved;
            if (int.TryParse(ReadValue("cats.txt"), out saved) && saved >= 0 && saved <= 2) choice = (CatChoice)saved;
            double savedScale;
            if (double.TryParse(ReadValue("size.txt"), NumberStyles.Float, CultureInfo.InvariantCulture, out savedScale)
                && SizeScales.Any(v => Math.Abs(v - savedScale) < 0.001)) scale = savedScale;
            SetCats(choice);
        }

        static string ValueFile(string name)
        {
            return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, name);
        }

        static string ReadValue(string name)
        {
            try
            {
                return File.Exists(ValueFile(name)) ? File.ReadAllText(ValueFile(name)) : null;
            }
            catch (IOException) { return null; }
            catch (UnauthorizedAccessException) { return null; }
        }

        static void WriteValue(string name, string value)
        {
            try
            {
                File.WriteAllText(ValueFile(name), value);
            }
            catch (IOException) { }                    // read-only folder: the choice just won't persist
            catch (UnauthorizedAccessException) { }
        }

        // MARK size

        void SelectSize(int index)
        {
            scale = SizeScales[index];
            WriteValue("size.txt", scale.ToString(CultureInfo.InvariantCulture));
            foreach (CatPet p in pets) p.SetScale(scale);
            RefreshMenu();
        }

        // MARK cats

        void SelectCats(CatChoice c)
        {
            WriteValue("cats.txt", ((int)c).ToString(CultureInfo.InvariantCulture));
            SetCats(c);
        }

        void SetCats(CatChoice c)
        {
            choice = c;
            foreach (CatPet p in pets) p.Dismiss();
            pets = new List<CatPet>();

            CatSheet[] sheets = c == CatChoice.Both
                ? new[] { CatSheet.Cocoa, CatSheet.Mango }
                : new[] { c == CatChoice.Cocoa ? CatSheet.Cocoa : CatSheet.Mango };
            for (int i = 0; i < sheets.Length; i++)
            {
                // The second cat aims a little to the side, so they don't stack.
                var pet = new CatPet(sheets[i], i == 0 ? 0 : 130 * scale);
                pet.SetScale(scale);
                pet.OnAwayChange = RefreshMenu;
                pets.Add(pet);
                pet.Start();
            }

            // Two cats on screen: they know about each other.
            if (pets.Count == 2)
            {
                pets[0].Partner = pets[1];
                pets[1].Partner = pets[0];
            }

            Icon icon = pets.Count > 0 ? pets[0].TrayIcon : null;
            if (icon != null) tray.Icon = icon;
            RefreshMenu();
        }

        // MARK menu state

        void RefreshMenu()
        {
            List<CatPet> away = pets.Where(p => p.IsAway).ToList();
            callBack.Enabled = away.Count > 0;

            string title = "Call the cat back";
            string tip = DisplayName(choice);
            if (away.Count > 0)
            {
                string when = away.Min(p => p.AwayUntil ?? DateTime.MaxValue).ToShortTimeString();
                title = "Call the cat back (back at " + when + ")";
                tip = DisplayName(choice) + " - away until " + when;
            }
            callBack.Text = title;
            tray.Text = tip;

            for (int i = 0; i < choiceItems.Length; i++)
            {
                choiceItems[i].Checked = i == (int)choice;
            }
            for (int i = 0; i < sizeItems.Length; i++)
            {
                sizeItems[i].Checked = Math.Abs(SizeScales[i] - scale) < 0.001;
            }
        }

        void CallBack()
        {
            foreach (CatPet p in pets) p.CallBack();
            RefreshMenu();
        }

        protected override void ExitThreadCore()
        {
            foreach (CatPet p in pets) p.Dismiss();
            tray.Visible = false;
            tray.Dispose();
            base.ExitThreadCore();
        }

        static string Title(CatChoice c)
        {
            switch (c)
            {
                case CatChoice.Cocoa: return "Cocoa";
                case CatChoice.Mango: return "Mango";
                default: return "Both cats";
            }
        }

        /// What to call them in the tray tooltip.
        static string DisplayName(CatChoice c)
        {
            return c == CatChoice.Both ? "Cocoa & Mango" : Title(c);
        }
    }

    static class Program
    {
        [STAThread]
        static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new Tray());
        }
    }
}

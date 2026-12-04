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
    // The sheet is 8 rows x 6 columns; frame index = row * 6 + column.
    // Row 0 idle - 1 walk - 2 run - 3 sit - 4 sleep - 5 leap - 6 paw - 7 stretch

    sealed class Clip
    {
        public readonly int[] Frames;
        public readonly double Fps;
        public readonly bool Loops;

        public Clip(int[] frames, double fps, bool loops)
        {
            Frames = frames;
            Fps = fps;
            Loops = loops;
        }
    }

    enum Action { Idle, Walk, Run, Chase, Sit, Sleep, Play, Jump, Stretch }

    // MARK: cat-to-cat behaviour

    /// What a cat is doing with the other cat, if anything.
    enum Social { None, Greet, Follow, Play }

    static class Clips
    {
        public static Clip For(Action a)
        {
            switch (a)
            {
                case Action.Idle:    return new Clip(new[] { 0, 1, 2, 3, 4, 5 }, 2.4, true);
                case Action.Walk:    return new Clip(new[] { 6, 7, 8, 9, 10, 11 }, 9, true);
                case Action.Run:     return new Clip(new[] { 12, 13, 14, 15, 16, 17 }, 14, true);
                case Action.Chase:   return new Clip(new[] { 12, 13, 14, 15, 16, 17 }, 14, true);
                case Action.Sit:     return new Clip(new[] { 19, 20, 21, 22, 23 }, 2.4, true);
                case Action.Sleep:   return new Clip(new[] { 24, 25, 26, 27, 28, 29 }, 1.6, true);
                case Action.Play:    return new Clip(new[] { 36, 37, 38 }, 5, true);
                case Action.Jump:    return new Clip(new[] { 31, 32, 33, 34, 35 }, 9, false);
                case Action.Stretch: return new Clip(new[] { 42, 43, 44, 45 }, 3.5, false);
                default: throw new ArgumentOutOfRangeException("a");
            }
        }
    }

    // MARK: which cat

    /// The two cats, each with its own sheet of 48 frames.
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
        const double RunSpeed = 210;
        const double JumpHeight = 120;
        const double JumpDuration = 0.55;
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
        const int VK_LBUTTON = 0x01;
        const int VK_RBUTTON = 0x02;

        static readonly Random Rng = new Random();

        // MARK state
        readonly CatSheet sheet;
        /// Where this cat aims relative to the cursor, so two cats don't stack.
        readonly double targetOffset;
        readonly PetWindow window = new PetWindow();
        readonly Bitmap[] frames = new Bitmap[48];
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
        /// In a game of chase, whether this cat is the one doing the chasing.
        bool isChaser;
        /// In a game of chase, when the next pounce is allowed.
        double pounceReadyAt;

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
            reactTimer.Tick += (s, e) => { reactTimer.Stop(); React(reactAt); };
            wakeTimer.Tick += (s, e) => { wakeTimer.Stop(); ComeBack(); };
        }

        // MARK setup

        void LoadFrames()
        {
            string dir = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Frames");
            string prefix = sheet == CatSheet.Cocoa ? "a_" : "b_";
            for (int row = 0; row < 8; row++)
            {
                for (int col = 0; col < 6; col++)
                {
                    string path = Path.Combine(dir, prefix + "r" + row + "c" + col + ".png");
                    if (File.Exists(path)) frames[row * 6 + col] = new Bitmap(path);
                }
            }

            List<Bitmap> loaded = frames.Where(f => f != null).ToList();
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
                Bitmap first = frames.FirstOrDefault(f => f != null);
                if (first == null) return null;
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

            AdvanceClip(dt);
            Move(dt, mouse);
            if (cooldown == 0 && clock < dartUntil && Math.Abs(AimX(mouse) - x) > 130)
            {
                switch (action)
                {
                    case Action.Idle:
                    case Action.Walk:
                    case Action.Sit:
                    case Action.Play:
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
            Decide(dt);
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

        void AdvanceClip(double dt)
        {
            clipTime += dt;
            double frameDuration = 1.0 / clip.Fps;
            while (clipTime >= frameDuration)
            {
                clipTime -= frameDuration;
                framePos++;
                if (framePos >= clip.Frames.Length)
                {
                    if (clip.Loops)
                    {
                        framePos = 0;
                    }
                    else
                    {
                        framePos = clip.Frames.Length - 1;
                        EndOfClip();
                        break;
                    }
                }
            }
            if (fade < 1) fade = Math.Min(1, fade + dt / FadeDuration);
        }

        Bitmap CurrentImage
        {
            get
            {
                int index = clip.Frames[Math.Min(framePos, clip.Frames.Length - 1)];
                return index >= 0 && index < frames.Length ? frames[index] : null;
            }
        }

        void EndOfClip()
        {
            switch (action)
            {
                case Action.Jump:
                case Action.Stretch:
                    SetAction(Action.Idle);
                    break;
            }
        }

        // MARK movement

        void Move(double dt, Point mouse)
        {
            switch (action)
            {
                case Action.Walk:
                    facingLeft = direction < 0;
                    Step(direction * WalkSpeed * dt);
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
                    jumpT += dt;
                    double t = Math.Min(1, jumpT / JumpDuration);
                    jumpOffset = JumpHeight * (4 * t * (1 - t));
                    if (t >= 1)
                    {
                        jumpOffset = 0;
                        jumpT = 0;
                        SetAction(Action.Idle);
                    }
                    break;
                default:
                    jumpOffset = 0;
                    break;
            }

            // Turn to face the cursor when standing still.
            if (action == Action.Idle || action == Action.Sit || action == Action.Sleep)
            {
                if (mouse.X < x - 12) facingLeft = true;
                else if (mouse.X > x + 12) facingLeft = false;
            }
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

        void Decide(double dt)
        {
            decisionIn -= dt;
            if (decisionIn > 0) return;
            decisionIn = 2.5 + Rng.NextDouble() * 4.0;

            if (social != Social.None) return;      // busy with the other cat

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
            if (action == Action.Chase || action == Action.Jump || action == Action.Stretch) return;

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
            if (other != null && cooldown == 0 && clock >= socialCooldown
                && IsFree && other.IsFree && Rng.NextDouble() < SocialChance)
            {
                StartSocial(other);
                return;
            }

            // Otherwise, pot about.
            double roll = Rng.NextDouble();
            if (roll < 0.40) SetAction(Action.Idle);
            else if (roll < 0.70) { SetAction(Action.Walk); direction = Rng.Next(2) == 0 ? 1 : -1; }
            else if (roll < 0.82) SetAction(Action.Sit);
            else if (roll < 0.94) SetAction(Action.Play);
            else SetAction(Action.Stretch);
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
            else if (Rng.NextDouble() < 0.5)
            {
                SetAction(Action.Jump);
                jumpT = 0;
            }
            else
            {
                SetAction(Action.Play);
            }
        }

        // MARK cat-to-cat

        /// True while this cat can be socialised with: on screen, awake, not
        /// already busy with the other cat, and not mid one-shot animation.
        public bool IsFree
        {
            get
            {
                return !IsAway && !pendingSleep && social == Social.None
                    && action != Action.Sleep && action != Action.Chase
                    && action != Action.Jump && action != Action.Stretch;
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
        }

        void StartSocial(CatPet other)
        {
            Social kind = Social.Follow;       // too far apart to say hello: catch up first
            if (Math.Abs(WrappedDx(other.x)) < GreetRange)
            {
                double roll = Rng.NextDouble();
                kind = roll < 0.45 ? Social.Greet : roll < 0.80 ? Social.Play : Social.Follow;
            }
            double duration = 7 + Rng.NextDouble() * 5;
            Join(kind, true, duration);
            // Greeting and chase take two cats; following does not.
            if (kind != Social.Follow) other.Join(kind, false, duration);
        }

        void EndSocial()
        {
            if (social == Social.None) return;
            social = Social.None;
            socialCooldown = clock + 10 + Rng.NextDouble() * 15;
            if (action == Action.Sit || action == Action.Play
                || action == Action.Walk || action == Action.Run)
            {
                SetAction(Action.Idle);
            }
            decisionIn = 1;
        }

        /// Runs every frame while the cat is doing something with the other cat.
        void SocialStep(double dt)
        {
            if (social == Social.None) return;
            CatPet other = Partner;
            if (other == null || other.IsAway || other.action == Action.Sleep
                || action == Action.Chase
                || (social != Social.Follow && other.social != social))
            {
                EndSocial();                   // the other cat left, or the cursor took over
                return;
            }
            if (action == Action.Jump) return; // mid-pounce: finish the leap first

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
                            SetAction(Action.Jump);
                            jumpT = 0;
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

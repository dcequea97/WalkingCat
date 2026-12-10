using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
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

    enum Action { Idle, Walk, Run, Chase, Sit, Lounge, Sleep, Play, Pounce, Jump, Stretch, Trot, Stalk, Zoom, Roll, Crouch, Mount, Bite, Pinned, Kicked, Eat, Drink, Dig, Dive }

    // MARK: cat-to-cat behaviour

    /// What a cat is doing with the other cat, if anything.
    enum Social { None, Greet, Follow, Play, Leapfrog, Cuddle, Parade, Mirror, Bite }

    /// The stages of a mount-and-bite, in order.
    enum BiteStage { Off, Stalk, Crouch, Mount, Chomp, Leave }

    /// What the cat is doing with the ball, if anything.
    enum BallPlay { None, Chase, Dive, Carry, Bat }

    /// What the cat is doing with the bird, if anything.
    enum BirdPlay { None, Hunt, Leap, Caught }

    static class Clips
    {
        public static Clip For(Action a, CatSheet sheet)
        {
            switch (a)
            {
                // Idle, sit, sleep and paw play back and forth, so the loop never
                // snaps from the last frame to the first. Walk and run are real
                // cycles, so reversing them would look like moonwalking.
                case Action.Idle:
                    return new Clip(0, new[] { 0, 6, 1, 7, 2, 8, 3, 9, 4, 10, 5, 10, 4, 9, 3, 8, 2, 7, 1, 6 }, 4.8, true);
                case Action.Walk:
                    if (sheet == CatSheet.Cocoa)
                        return new Clip(1, new[] { 0, 1, 2, 3, 4 }, 6.5, true);
                    return new Clip(1, new[] { 0, 1, 2, 3, 4, 5 }, 7.2, true);
                case Action.Run:
                    return new Clip(2, new[] { 0, 1, 2, 3, 4, 5 }, 15.5, true);
                case Action.Chase:
                    return new Clip(2, new[] { 0, 1, 2, 3, 4, 5 }, 15.5, true);
                case Action.Sit:
                    // Both sheets use optical-flow in-betweens on the sitting poses (c2-c5).
                    if (sheet == CatSheet.Mango)
                        return new Clip(3, new[] { 2, 6, 3, 7, 4, 8, 5, 8, 4, 7, 3, 6 }, 4.8, true, new[] { 1 });
                    return new Clip(3, new[] { 2, 7, 3, 8, 4, 9, 5, 9, 4, 8, 3, 7 }, 4.8, true, new[] { 0, 1 });
                case Action.Lounge:
                    // Awake cat-loaf resting pose on the floor (eyes open, no Zzz).
                    return new Clip(5, new[] { 0 }, 1.0, true);
                case Action.Sleep:
                    // Skip c5 (static pixel "zzz") since live floating Zzz particles are drawn.
                    return new Clip(4, new[] { 0, 6, 1, 7, 2, 8, 3, 9, 4, 9, 3, 8, 2, 7, 1, 6 }, 3.0, true);
                // The paw row also holds a lunge (columns 3-5): the pounce.
                case Action.Play:
                    return new Clip(6, new[] { 0, 6, 1, 7, 2, 7, 1, 6 }, 9.5, true);
                case Action.Pounce:
                    return new Clip(6, new[] { 3, 8, 4, 5, 5 }, 11.0, false);
                case Action.Jump:
                    return new Clip(5, new[] { 1, 2, 3, 4, 5 }, 9.5, false, new[] { 0 });
                case Action.Stretch:
                    if (sheet == CatSheet.Mango)
                        return new Clip(7, new[] { 0, 6, 1, 7, 2, 8, 3, 9, 4, 10, 5, 10, 4, 9, 3, 8, 2, 7, 1, 6 }, 8.0, false);
                    // Column 3 of Cocoa's stretch row is mirrored on the sheet, so skip it.
                    return new Clip(7, new[] { 0, 6, 1, 7, 2, 8, 4, 9, 5, 9, 4, 8, 2, 7, 1, 6 }, 7.2, false);
                // The walk cycle played faster, for a brisk trot.
                case Action.Trot:
                    if (sheet == CatSheet.Cocoa)
                        return new Clip(1, new[] { 0, 1, 2, 3, 4 }, 10.5, true);
                    return new Clip(1, new[] { 0, 1, 2, 3, 4, 5 }, 11.5, true);
                // The two crouch frames of the leap row, crept along: the stalk.
                case Action.Stalk:
                    return new Clip(5, new[] { 5, 0 }, 2.2, true);
                // Zoomies: the run cycle at full tilt, with a bounce added in Move.
                case Action.Zoom:
                    return new Clip(2, new[] { 0, 1, 2, 3, 4, 5 }, 19.0, true);
                // The leap, played in the air while the view turns the cat right over.
                case Action.Roll:
                    return new Clip(5, new[] { 1, 2, 3, 4, 5 }, 7.5, true);
                // The mount-and-bite.
                case Action.Crouch:
                    return new Clip(5, new[] { 5, 0 }, 1.6, true);
                case Action.Mount:
                    return new Clip(5, new[] { 1, 2, 3, 4, 5 }, 9, false);
                case Action.Bite:
                    return new Clip(6, new[] { 4, 3 }, 7, true, new int[0], new[] { 0.19, 0.1 });
                case Action.Pinned:
                    return new Clip(4, new[] { 0 }, 1, true);
                case Action.Kicked:
                    return new Clip(5, new[] { 0 }, 1, true);
                case Action.Eat:
                    return new Clip(6, new[] { 4, 3, 5, 3 }, 6.0, true, new int[0], new[] { 0.20, 0.14, 0.22, 0.14 });
                case Action.Drink:
                    return new Clip(6, new[] { 4, 3 }, 6.5, true, new int[0], new[] { 0.15, 0.15 });
                case Action.Dig:
                    return new Clip(6, new[] { 0, 6, 1, 7, 2, 7, 1, 6 }, 13.0, true);
                // The dive for the ball: a lunge, then the face down on the ball and
                // held there. The contact frame starts at 0.18 s in both sheets, so
                // the ball reaches the cat's nose exactly when the head goes down.
                case Action.Dive:
                    if (sheet == CatSheet.Mango)
                        return new Clip(6, new[] { 3, 3 }, 11, false, new[] { 4 }, new[] { 0.18, 0.34, 0.16 });
                    return new Clip(6, new[] { 4, 4 }, 11, false, new[] { 3, 8 }, new[] { 0.09, 0.09, 0.34, 0.16 });
                default:
                    throw new ArgumentOutOfRangeException("a");
            }
        }
    }

    // MARK: personality, particles & desktop context

    /// Simple per-cat personality profile (each trait in 0..1).
    sealed class CatPersonality
    {
        public readonly double Energy;
        public readonly double Curiosity;
        public readonly double Affection;
        public readonly double Laziness;

        public CatPersonality(double energy, double curiosity, double affection, double laziness)
        {
            Energy = energy;
            Curiosity = curiosity;
            Affection = affection;
            Laziness = laziness;
        }

        public static CatPersonality For(CatSheet sheet)
        {
            if (sheet == CatSheet.Cocoa) return new CatPersonality(0.78, 0.72, 0.65, 0.30);
            return new CatPersonality(0.38, 0.45, 0.85, 0.76);
        }
    }

    enum ParticleKind { Zzz, Heart, BreakHint, NeedFood, NeedWater, NeedLitter, Crumb, Splash, Sand, Feather }

    sealed class Particle
    {
        public readonly ParticleKind Kind;
        public double X;
        public double Y;
        public double Vx;
        public double Vy;
        public readonly double DriftPhase;
        public double Age;
        public readonly double Lifetime;
        public readonly float Size;
        public readonly string Label;

        public Particle(ParticleKind kind, double x, double y, double driftPhase, double lifetime, float size, string label)
            : this(kind, x, y, 0, 0, driftPhase, lifetime, size, label) { }

        public Particle(ParticleKind kind, double x, double y, double vx, double vy, double driftPhase, double lifetime, float size, string label)
        {
            Kind = kind;
            X = x;
            Y = y;
            Vx = vx;
            Vy = vy;
            DriftPhase = driftPhase;
            Lifetime = lifetime;
            Size = size;
            Label = label;
        }
    }

    /// Top edge of an active desktop window the cat can hop onto.
    sealed class WindowLedge
    {
        public readonly IntPtr Handle;
        public readonly double MinX;
        public readonly double MaxX;
        public readonly double TopY;

        public WindowLedge(IntPtr handle, double minX, double maxX, double topY)
        {
            Handle = handle;
            MinX = minX;
            MaxX = maxX;
            TopY = topY;
        }
    }

    static class DesktopProbe
    {
        [StructLayout(LayoutKind.Sequential)]
        public struct RECT { public int Left, Top, Right, Bottom; }

        const int DWMWA_EXTENDED_FRAME_BOUNDS = 9;
        static readonly uint OwnPid = (uint)Process.GetCurrentProcess().Id;

        delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

        [DllImport("user32.dll")]
        static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

        [DllImport("user32.dll")]
        static extern IntPtr GetForegroundWindow();

        [DllImport("user32.dll")]
        static extern IntPtr GetShellWindow();

        [DllImport("user32.dll")]
        static extern IntPtr GetDesktopWindow();

        [DllImport("user32.dll")]
        static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

        [DllImport("user32.dll")]
        static extern bool IsIconic(IntPtr hWnd);

        [DllImport("user32.dll")]
        static extern bool IsWindowVisible(IntPtr hWnd);

        [DllImport("user32.dll")]
        static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

        [DllImport("dwmapi.dll")]
        static extern int DwmGetWindowAttribute(IntPtr hwnd, int dwAttribute, out RECT pvAttribute, int cbAttribute);

        static bool TryGetVisibleRect(IntPtr hWnd, out RECT rect)
        {
            try
            {
                if (DwmGetWindowAttribute(hWnd, DWMWA_EXTENDED_FRAME_BOUNDS, out rect, Marshal.SizeOf(typeof(RECT))) == 0)
                    return true;
            }
            catch { }
            return GetWindowRect(hWnd, out rect);
        }

        public static void Inspect(int catW, int catH, out bool isFullscreen, out List<WindowLedge> ledges)
        {
            isFullscreen = false;
            ledges = new List<WindowLedge>();

            IntPtr shell = GetShellWindow();
            IntPtr desktop = GetDesktopWindow();
            IntPtr fg = GetForegroundWindow();

            if (fg != IntPtr.Zero && fg != shell && fg != desktop && IsWindowVisible(fg) && !IsIconic(fg))
            {
                uint fgPid;
                GetWindowThreadProcessId(fg, out fgPid);
                if (fgPid != OwnPid)
                {
                    var cls = new StringBuilder(64);
                    GetClassName(fg, cls, cls.Capacity);
                    string cn = cls.ToString();
                    if (cn != "Progman" && cn != "WorkerW" && cn != "Shell_TrayWnd" && cn != "Shell_SecondaryTrayWnd")
                    {
                        RECT fgRect;
                        if (TryGetVisibleRect(fg, out fgRect))
                        {
                            Rectangle fgSb = Screen.FromHandle(fg).Bounds;
                            if (fgRect.Left <= fgSb.Left + 2 && fgRect.Top <= fgSb.Top + 2
                                && fgRect.Right >= fgSb.Right - 2 && fgRect.Bottom >= fgSb.Bottom - 2)
                            {
                                isFullscreen = true;
                                return;
                            }
                        }
                    }
                }
            }

            var covered = new List<Rectangle>();
            var found = new List<WindowLedge>();
            EnumWindows(delegate(IntPtr hWnd, IntPtr lParam)
            {
                if (found.Count >= 6) return false;
                if (hWnd == IntPtr.Zero || hWnd == shell || hWnd == desktop) return true;
                if (!IsWindowVisible(hWnd) || IsIconic(hWnd)) return true;

                uint pid;
                GetWindowThreadProcessId(hWnd, out pid);
                if (pid == OwnPid) return true;

                var cls = new StringBuilder(64);
                GetClassName(hWnd, cls, cls.Capacity);
                string cn = cls.ToString();
                if (cn == "Progman" || cn == "WorkerW"
                    || cn == "Shell_TrayWnd" || cn == "Shell_SecondaryTrayWnd"
                    || cn == "Windows.UI.Core.CoreWindow")
                    return true;

                RECT rect;
                if (!TryGetVisibleRect(hWnd, out rect)) return true;
                int rw = rect.Right - rect.Left;
                int rh = rect.Bottom - rect.Top;
                if (rw < 200 || rh < 120) return true;

                var winRect = new Rectangle(rect.Left, rect.Top, rw, rh);
                Rectangle sb = Screen.FromHandle(hWnd).Bounds;

                bool hasHeadroom = rect.Top - catH - 8 >= sb.Top;
                bool aboveFloor = rect.Top < sb.Bottom - 70;
                bool wideEnough = rw >= Math.Max(240, (int)(catW * 2.2));
                if (hasHeadroom && aboveFloor && wideEnough)
                {
                    var topStrip = new Rectangle(rect.Left, rect.Top - 2, rw, 10);
                    int coveredW = 0;
                    for (int i = 0; i < covered.Count; i++)
                    {
                        Rectangle inter = Rectangle.Intersect(topStrip, covered[i]);
                        if (!inter.IsEmpty) coveredW += inter.Width;
                    }
                    if (coveredW < rw * 0.60)
                    {
                        found.Add(new WindowLedge(hWnd, rect.Left, rect.Right, rect.Top));
                    }
                }

                covered.Add(winRect);
                return true;
            }, IntPtr.Zero);

            ledges = found;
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
        static readonly IntPtr HWND_TOPMOST = new IntPtr(-1);
        const uint SWP_NOSIZE = 0x0001;
        const uint SWP_NOMOVE = 0x0002;
        const uint SWP_NOACTIVATE = 0x0010;

        [DllImport("user32.dll", SetLastError = true)]
        static extern bool UpdateLayeredWindow(IntPtr hWnd, IntPtr hdcDst, ref POINT pptDst,
            ref SIZE psize, IntPtr hdcSrc, ref POINT pptSrc, int crKey,
            ref BLENDFUNCTION pblend, int dwFlags);

        [DllImport("user32.dll", SetLastError = true)]
        static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter,
            int x, int y, int cx, int cy, uint uFlags);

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

        /// Keeps the pet above the taskbar even after the user clicks the taskbar.
        public static void EnsureTopMost(Form form)
        {
            if (form != null && form.IsHandleCreated && !form.IsDisposed)
            {
                SetWindowPos(form.Handle, HWND_TOPMOST, 0, 0, 0, 0,
                    SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
            }
        }

        /// Moves the window to (x, y) in screen pixels and replaces its
        /// contents with the bitmap. The bitmap must be premultiplied.
        public static void Present(Form form, Bitmap bitmap, int x, int y)
        {
            Present(form, bitmap, x, y, 255);
        }

        public static void Present(Form form, Bitmap bitmap, int x, int y, byte opacity)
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
                    SourceConstantAlpha = opacity,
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

    // MARK: food & water bowls

    enum CatGoal { None, GoEat, Eating, BegFood, GoDrink, Drinking, BegWater, GoLitter, UsingLitter, BegLitter, GoScratch, Scratching, GoSleepInHouse, SleepingInHouse }

    /// Pixel-art food and water bowls sitting in the bottom-right corner of the primary display.
    /// Click directly on either bowl (or use the tray menu) to refill it.
    sealed class BowlStation
    {
        const int VK_LBUTTON = 0x01;
        readonly PetWindow window = new PetWindow();
        readonly Timer pollTimer = new Timer { Interval = 33 };
        Bitmap surface;
        Graphics paint;
        byte[] pixels = new byte[0];
        bool lastLeft;
        bool disposed;

        public double FoodLevel = 1.0;
        public double WaterLevel = 1.0;
        public bool IsVisible = true;
        bool fullscreenHidden;
        double scale = 1.0;
        double foodFlash;
        double waterFlash;
        double topMostIn = 0.5;

        public Rectangle FoodRect;
        public Rectangle WaterRect;
        public System.Action<bool, bool> OnRefill;
        public System.Action OnChange;

        public double FoodEatX { get { return FoodRect.Left - 24 * scale; } }
        public double WaterDrinkX { get { return WaterRect.Left - 24 * scale; } }

        public BowlStation()
        {
            LoadState();
            pollTimer.Tick += OnTick;
        }

        public void Start()
        {
            if (disposed) return;
            Place();
            if (IsVisible && !fullscreenHidden)
            {
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
            pollTimer.Start();
        }

        public void Dismiss()
        {
            if (disposed) return;
            disposed = true;
            SaveState();
            pollTimer.Stop();
            pollTimer.Dispose();
            if (!window.IsDisposed) window.Close();
            window.Dispose();
            if (paint != null) { paint.Dispose(); paint = null; }
            if (surface != null) { surface.Dispose(); surface = null; }
        }

        public void SetScale(double s)
        {
            if (disposed) return;
            scale = s;
            Place();
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
        }

        public void SetVisible(bool visible)
        {
            IsVisible = visible;
            SaveState();
            if (visible && !fullscreenHidden)
            {
                Place();
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
            else
            {
                window.Hide();
            }
            if (OnChange != null) OnChange();
        }

        public void SetFullscreenHidden(bool hidden)
        {
            if (fullscreenHidden == hidden) return;
            fullscreenHidden = hidden;
            if (hidden)
            {
                window.Hide();
            }
            else if (IsVisible && !disposed)
            {
                Place();
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
        }

        public void Refill(bool food, bool water)
        {
            if (food) { FoodLevel = 1.0; foodFlash = 1.0; }
            if (water) { WaterLevel = 1.0; waterFlash = 1.0; }
            SaveState();
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
            if (OnRefill != null) OnRefill(food, water);
            if (OnChange != null) OnChange();
        }

        public bool ConsumeFood(double amount)
        {
            if (FoodLevel <= 0.04) return false;
            FoodLevel = Math.Max(0, FoodLevel - amount);
            SaveState();
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
            if (OnChange != null) OnChange();
            return true;
        }

        public bool ConsumeWater(double amount)
        {
            if (WaterLevel <= 0.04) return false;
            WaterLevel = Math.Max(0, WaterLevel - amount);
            SaveState();
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
            if (OnChange != null) OnChange();
            return true;
        }

        void OnTick(object sender, EventArgs e)
        {
            if (disposed || !IsVisible || fullscreenHidden) return;

            bool left = (GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0;
            bool leftEdge = left && !lastLeft;
            lastLeft = left;
            if (leftEdge)
            {
                Point p = Cursor.Position;
                Rectangle fHit = FoodRect; fHit.Inflate(8, 8);
                Rectangle wHit = WaterRect; wHit.Inflate(8, 8);
                if (fHit.Contains(p)) Refill(true, false);
                else if (wHit.Contains(p)) Refill(false, true);
            }

            if (foodFlash > 0 || waterFlash > 0)
            {
                foodFlash = Math.Max(0, foodFlash - 0.06);
                waterFlash = Math.Max(0, waterFlash - 0.06);
                if (window.IsHandleCreated) Redraw();
            }

            topMostIn -= 0.033;
            if (topMostIn <= 0)
            {
                topMostIn = 0.7;
                Layered.EnsureTopMost(window);
            }
        }

        int winX, winTop, totalW, totalH, px;

        void Place()
        {
            px = Math.Max(2, (int)Math.Round(3.0 * scale));
            int bowlW = px * 16;
            int gap = px * 4;
            totalW = px * 4 + bowlW * 2 + gap;
            totalH = px * 13;

            if (paint != null) paint.Dispose();
            if (surface != null) surface.Dispose();
            surface = new Bitmap(totalW, totalH, PixelFormat.Format32bppArgb);
            paint = Graphics.FromImage(surface);

            Rectangle screen = Screen.PrimaryScreen != null
                ? Screen.PrimaryScreen.Bounds
                : SystemInformation.VirtualScreen;
            winX = screen.Right - totalW - 14;
            winTop = screen.Bottom - 2 - totalH;

            int bowlH = px * 8;
            FoodRect = new Rectangle(winX + px * 2, screen.Bottom - 2 - bowlH, bowlW, bowlH);
            WaterRect = new Rectangle(winX + px * 2 + bowlW + gap, screen.Bottom - 2 - bowlH, bowlW, bowlH);
        }

        void Redraw()
        {
            if (paint == null || surface == null || !window.IsHandleCreated) return;
            paint.Clear(Color.Transparent);
            int bowlW = px * 16;
            int gap = px * 4;
            DrawBowl(px * 2, true, FoodLevel, foodFlash);
            DrawBowl(px * 2 + bowlW + gap, false, WaterLevel, waterFlash);
            Premultiply(surface, ref pixels);
            Layered.Present(window, surface, winX, winTop);
        }

        void Rect(int originX, int gx, int gyFromBottom, int gw, int gh, Color color)
        {
            int yTop = totalH - (gyFromBottom + gh) * px;
            using (var b = new SolidBrush(color))
            {
                paint.FillRectangle(b, originX + gx * px, yTop, gw * px, gh * px);
            }
        }

        void DrawBowl(int ox, bool isFood, double level, double flash)
        {
            Color outline = Color.FromArgb(255, 36, 28, 28);
            Color bodyMain = isFood ? Color.FromArgb(255, 214, 107, 66) : Color.FromArgb(255, 77, 148, 212);
            Color bodyDark = isFood ? Color.FromArgb(255, 163, 69, 38) : Color.FromArgb(255, 48, 105, 166);
            Color bodyLight = isFood ? Color.FromArgb(255, 242, 150, 107) : Color.FromArgb(255, 135, 199, 245);
            Color interior = isFood ? Color.FromArgb(255, 69, 51, 48) : Color.FromArgb(255, 48, 66, 87);

            Rect(ox, 1, 0, 14, 1, outline);
            Rect(ox, 0, 1, 16, 4, outline);
            Rect(ox, 1, 5, 14, 2, outline);

            Rect(ox, 1, 1, 14, 4, bodyMain);
            Rect(ox, 1, 1, 14, 1, bodyDark);
            Rect(ox, 12, 1, 3, 4, bodyDark);
            Rect(ox, 2, 3, 3, 1, bodyLight);
            Rect(ox, 2, 5, 12, 1, interior);

            if (isFood)
            {
                Color kibble = Color.FromArgb(255, 133, 79, 43);
                Color kibbleHi = Color.FromArgb(255, 173, 110, 64);
                if (level > 0.04)
                {
                    Rect(ox, 3, 5, 10, 1, kibble);
                    Rect(ox, 4, 5, 2, 1, kibbleHi);
                    Rect(ox, 9, 5, 2, 1, kibbleHi);
                }
                if (level > 0.35)
                {
                    Rect(ox, 3, 6, 10, 1, outline);
                    Rect(ox, 4, 6, 8, 1, kibble);
                    Rect(ox, 5, 6, 3, 1, kibbleHi);
                }
                if (level > 0.70)
                {
                    Rect(ox, 5, 7, 6, 1, outline);
                    Rect(ox, 6, 7, 4, 1, kibbleHi);
                }
            }
            else
            {
                Color water = Color.FromArgb(255, 92, 196, 247);
                Color shimmer = Color.FromArgb(255, 204, 242, 255);
                if (level > 0.04)
                {
                    int ww = level > 0.55 ? 12 : (level > 0.25 ? 10 : 6);
                    int start = 2 + (12 - ww) / 2;
                    Rect(ox, start, 5, ww, 1, water);
                    if (level > 0.30) Rect(ox, start + 1, 5, Math.Min(3, ww - 2), 1, shimmer);
                }
                if (level > 0.65)
                {
                    Rect(ox, 3, 6, 10, 1, water);
                    Rect(ox, 5, 6, 3, 1, shimmer);
                }
            }

            if (flash > 0.05)
            {
                int a = (int)Math.Round(flash * 255);
                Color sp = isFood ? Color.FromArgb(a, 255, 219, 115) : Color.FromArgb(a, 184, 242, 255);
                Rect(ox, 7, 9, 2, 1, sp);
                Rect(ox, 8, 8, 1, 3, sp);
                Rect(ox, 3, 8, 1, 1, sp);
                Rect(ox, 12, 8, 1, 1, sp);
            }
        }

        static string StateFile { get { return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "bowls.txt"); } }

        void LoadState()
        {
            try
            {
                if (!File.Exists(StateFile)) return;
                string[] parts = File.ReadAllText(StateFile).Split(',');
                double v;
                if (parts.Length >= 1 && double.TryParse(parts[0], NumberStyles.Float, CultureInfo.InvariantCulture, out v))
                    FoodLevel = Math.Min(1, Math.Max(0, v));
                if (parts.Length >= 2 && double.TryParse(parts[1], NumberStyles.Float, CultureInfo.InvariantCulture, out v))
                    WaterLevel = Math.Min(1, Math.Max(0, v));
                if (parts.Length >= 3) IsVisible = parts[2].Trim() != "0";
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        void SaveState()
        {
            try
            {
                string data = FoodLevel.ToString("0.###", CultureInfo.InvariantCulture) + ","
                    + WaterLevel.ToString("0.###", CultureInfo.InvariantCulture) + ","
                    + (IsVisible ? "1" : "0");
                File.WriteAllText(StateFile, data);
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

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
            finally { bitmap.UnlockBits(data); }
        }

        [DllImport("user32.dll")]
        static extern short GetAsyncKeyState(int vKey);
    }

    // MARK: pixel-art litter box (bottom-left of primary display)

    /// Pixel-art litter box sitting in the bottom-left corner of the primary display.
    /// Click directly on it (or use the tray menu) to scoop & clean it.
    sealed class LitterBoxStation
    {
        const int VK_LBUTTON = 0x01;
        readonly PetWindow window = new PetWindow();
        readonly Timer pollTimer = new Timer { Interval = 33 };
        Bitmap surface;
        Graphics paint;
        byte[] pixels = new byte[0];
        bool lastLeft;
        bool disposed;

        public int Uses;
        public bool IsVisible = true;
        bool fullscreenHidden;
        double scale = 1.0;
        double cleanFlash;
        double topMostIn = 0.5;

        public Rectangle BoxRect;
        public System.Action OnClean;
        public System.Action OnChange;

        public double UseX { get { return BoxRect.Left + BoxRect.Width / 2.0; } }

        public string StatusText
        {
            get
            {
                if (Uses <= 0) return "Clean";
                if (Uses == 1) return "Used (1/3)";
                if (Uses == 2) return "Used (2/3)";
                return "Needs cleaning!";
            }
        }

        public LitterBoxStation()
        {
            LoadState();
            pollTimer.Tick += OnTick;
        }

        public void Start()
        {
            if (disposed) return;
            Place();
            if (IsVisible && !fullscreenHidden)
            {
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
            pollTimer.Start();
        }

        public void Dismiss()
        {
            if (disposed) return;
            disposed = true;
            pollTimer.Stop();
            pollTimer.Dispose();
            window.Hide();
            window.Dispose();
            if (paint != null) { paint.Dispose(); paint = null; }
            if (surface != null) { surface.Dispose(); surface = null; }
        }

        public void SetScale(double value)
        {
            scale = value;
            Place();
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
        }

        public void SetVisible(bool visible)
        {
            IsVisible = visible;
            SaveState();
            if (visible && !fullscreenHidden)
            {
                Place();
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
            else
            {
                window.Hide();
            }
            if (OnChange != null) OnChange();
        }

        public void SetFullscreenHidden(bool hidden)
        {
            if (fullscreenHidden == hidden) return;
            fullscreenHidden = hidden;
            if (hidden || !IsVisible)
            {
                window.Hide();
            }
            else
            {
                Place();
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
        }

        public void Clean()
        {
            Uses = 0;
            cleanFlash = 1.0;
            SaveState();
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
            if (OnClean != null) OnClean();
            if (OnChange != null) OnChange();
        }

        public bool RecordUse()
        {
            if (Uses >= 3) return false;
            Uses = Math.Min(3, Uses + 1);
            SaveState();
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
            if (OnChange != null) OnChange();
            return true;
        }

        void OnTick(object sender, EventArgs e)
        {
            if (disposed || !IsVisible || fullscreenHidden) return;
            bool left = (GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0;
            if (left && !lastLeft)
            {
                Point p = Cursor.Position;
                Rectangle hit = BoxRect;
                hit.Inflate(6, 6);
                if (hit.Contains(p)) Clean();
            }
            lastLeft = left;

            if (cleanFlash > 0)
            {
                cleanFlash = Math.Max(0, cleanFlash - 0.06);
                Redraw();
            }
            topMostIn -= 0.033;
            if (topMostIn <= 0)
            {
                topMostIn = 0.5;
                Layered.EnsureTopMost(window);
            }
        }

        int px = 3, totalW = 1, totalH = 1, winX, winTop;

        void Place()
        {
            px = Math.Max(2, (int)Math.Round(3.0 * scale));
            totalW = px * 26;
            totalH = px * 15;

            if (paint != null) paint.Dispose();
            if (surface != null) surface.Dispose();
            surface = new Bitmap(totalW, totalH, PixelFormat.Format32bppArgb);
            paint = Graphics.FromImage(surface);

            Rectangle screen = Screen.PrimaryScreen != null
                ? Screen.PrimaryScreen.Bounds
                : SystemInformation.VirtualScreen;
            winX = screen.Left + 14;
            winTop = screen.Bottom - 2 - totalH;

            BoxRect = new Rectangle(winX + px, screen.Bottom - 2 - px * 10, px * 24, px * 10);
        }

        void Redraw()
        {
            if (paint == null || surface == null || !window.IsHandleCreated) return;
            paint.Clear(Color.Transparent);

            Color outline   = Color.FromArgb(255, 36, 38, 46);
            Color trayBody  = Color.FromArgb(255, 89, 166, 173);
            Color trayDark  = Color.FromArgb(255, 61, 122, 133);
            Color trayRim   = Color.FromArgb(255, 143, 209, 214);
            Color sand      = Color.FromArgb(255, 230, 212, 173);
            Color sandHi    = Color.FromArgb(255, 245, 232, 199);
            Color sandGrain = Color.FromArgb(255, 194, 173, 138);
            Color clump     = Color.FromArgb(255, 138, 105, 74);
            Color clumpDark = Color.FromArgb(255, 99, 71, 48);
            Color stink     = Color.FromArgb(215, 158, 209, 117);

            Rect(2, 6, 22, 4, outline);
            Rect(3, 6, 20, 3, trayDark);
            Rect(3, 8, 20, 1, trayRim);

            Rect(3, 5, 20, 3, sand);
            Rect(4, 7, 18, 1, sandHi);
            Rect(5, 6, 1, 1, sandGrain);
            Rect(10, 6, 1, 1, sandGrain);
            Rect(15, 6, 1, 1, sandGrain);
            Rect(20, 6, 1, 1, sandGrain);

            if (Uses >= 1)
            {
                Rect(6, 6, 3, 2, clump);
                Rect(7, 8, 1, 1, clumpDark);
            }
            if (Uses >= 2)
            {
                Rect(12, 6, 4, 2, clump);
                Rect(13, 8, 2, 1, clumpDark);
            }
            if (Uses >= 3)
            {
                Rect(18, 6, 3, 2, clump);
                Rect(19, 8, 1, 1, clumpDark);
                Rect(7, 11, 1, 1, stink); Rect(8, 12, 1, 1, stink); Rect(7, 13, 1, 1, stink);
                Rect(13, 11, 1, 1, stink); Rect(14, 12, 1, 1, stink); Rect(13, 13, 1, 1, stink);
                Rect(19, 11, 1, 1, stink); Rect(20, 12, 1, 1, stink); Rect(19, 13, 1, 1, stink);
            }

            Rect(1, 0, 24, 6, outline);
            Rect(2, 1, 22, 4, trayBody);
            Rect(2, 1, 22, 1, trayDark);
            Rect(2, 4, 22, 1, trayRim);
            Rect(12, 2, 2, 1, trayRim);
            Rect(11, 3, 1, 1, trayRim);
            Rect(14, 3, 1, 1, trayRim);

            if (cleanFlash > 0.02)
            {
                int a = (int)Math.Round(cleanFlash * 165);
                Rect(2, 1, 22, 8, Color.FromArgb(a, 217, 255, 240));
                int sa = (int)Math.Round(cleanFlash * 255);
                Color sp = Color.FromArgb(sa, 184, 255, 224);
                Rect(7, 11, 1, 2, sp); Rect(6, 12, 3, 1, sp);
                Rect(18, 10, 1, 2, sp); Rect(17, 11, 3, 1, sp);
            }

            Premultiply(surface, ref pixels);
            Layered.Present(window, surface, winX, winTop);
        }

        void Rect(int gx, int gyFromBottom, int gw, int gh, Color color)
        {
            int yTop = totalH - (gyFromBottom + gh) * px;
            using (var b = new SolidBrush(color))
            {
                paint.FillRectangle(b, gx * px, yTop, gw * px, gh * px);
            }
        }

        static string StateFile { get { return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "litter.txt"); } }

        void LoadState()
        {
            try
            {
                if (!File.Exists(StateFile)) return;
                string[] parts = File.ReadAllText(StateFile).Split(',');
                int u;
                if (parts.Length >= 1 && int.TryParse(parts[0].Trim(), out u)) Uses = Math.Min(3, Math.Max(0, u));
                if (parts.Length >= 2) IsVisible = parts[1].Trim() != "0";
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        void SaveState()
        {
            try
            {
                File.WriteAllText(StateFile, Uses.ToString(CultureInfo.InvariantCulture) + "," + (IsVisible ? "1" : "0"));
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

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
            finally { bitmap.UnlockBits(data); }
        }

        [DllImport("user32.dll")]
        static extern short GetAsyncKeyState(int vKey);
    }

    // MARK: pixel-art scratching post (bottom-right of secondary display)

    /// Pixel-art scratching post placed in the bottom-right corner of the secondary display
    /// (falls back to the primary display if only one monitor is connected).
    sealed class ScratchingPostStation
    {
        const int VK_LBUTTON = 0x01;
        readonly PetWindow window = new PetWindow();
        readonly Timer pollTimer = new Timer { Interval = 33 };
        Bitmap surface;
        Graphics paint;
        byte[] pixels = new byte[0];
        bool lastLeft;
        bool disposed;

        public bool IsVisible = true;
        bool fullscreenHidden;
        double scale = 1.0;
        double swingAmp;
        double swingPhase;
        double scratchSpark;
        double topMostIn = 0.5;

        public Rectangle PostRect;
        public System.Action OnInteract;
        public System.Action OnChange;

        public double ScratchX { get { return PostRect.Left - 22 * scale; } }

        public ScratchingPostStation()
        {
            LoadState();
            pollTimer.Tick += OnTick;
        }

        public void Start()
        {
            if (disposed) return;
            Place();
            if (IsVisible && !fullscreenHidden)
            {
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
            pollTimer.Start();
        }

        public void Dismiss()
        {
            if (disposed) return;
            disposed = true;
            pollTimer.Stop();
            pollTimer.Dispose();
            window.Hide();
            window.Dispose();
            if (paint != null) { paint.Dispose(); paint = null; }
            if (surface != null) { surface.Dispose(); surface = null; }
        }

        public void SetScale(double value)
        {
            scale = value;
            Place();
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
        }

        public void SetVisible(bool visible)
        {
            IsVisible = visible;
            SaveState();
            if (visible && !fullscreenHidden)
            {
                Place();
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
            else
            {
                window.Hide();
            }
            if (OnChange != null) OnChange();
        }

        public void SetFullscreenHidden(bool hidden)
        {
            if (fullscreenHidden == hidden) return;
            fullscreenHidden = hidden;
            if (hidden || !IsVisible)
            {
                window.Hide();
            }
            else
            {
                Place();
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
        }

        public void Jiggle(bool withSpark)
        {
            swingAmp = 1.0;
            if (withSpark) scratchSpark = 1.0;
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
        }

        void OnTick(object sender, EventArgs e)
        {
            if (disposed || !IsVisible || fullscreenHidden) return;
            bool left = (GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0;
            if (left && !lastLeft)
            {
                Point p = Cursor.Position;
                Rectangle hit = PostRect;
                hit.Inflate(6, 6);
                if (hit.Contains(p))
                {
                    Jiggle(false);
                    if (OnInteract != null) OnInteract();
                }
            }
            lastLeft = left;

            if (swingAmp > 0.01 || scratchSpark > 0.01)
            {
                swingPhase += 0.42;
                swingAmp = Math.Max(0, swingAmp - 0.025);
                scratchSpark = Math.Max(0, scratchSpark - 0.08);
                Redraw();
            }
            topMostIn -= 0.033;
            if (topMostIn <= 0)
            {
                topMostIn = 0.5;
                Layered.EnsureTopMost(window);
            }
        }

        int px = 3, totalW = 1, totalH = 1, winX, winTop;

        void Place()
        {
            px = Math.Max(2, (int)Math.Round(3.0 * scale));
            totalW = px * 22;
            totalH = px * 34;

            if (paint != null) paint.Dispose();
            if (surface != null) surface.Dispose();
            surface = new Bitmap(totalW, totalH, PixelFormat.Format32bppArgb);
            paint = Graphics.FromImage(surface);

            Screen sec = Screen.AllScreens.FirstOrDefault(s => !s.Primary);
            if (sec != null)
            {
                winX = sec.Bounds.Right - totalW - 14;
                winTop = sec.Bounds.Bottom - 2 - totalH;
            }
            else
            {
                Rectangle pri = Screen.PrimaryScreen != null
                    ? Screen.PrimaryScreen.Bounds
                    : SystemInformation.VirtualScreen;
                winX = pri.Right - totalW - (int)Math.Round(Math.Max(130, 150 * scale));
                winTop = pri.Bottom - 2 - totalH;
            }
            PostRect = new Rectangle(winX + px * 2, winTop + px * 4, px * 18, px * 30);
        }

        void Redraw()
        {
            if (paint == null || surface == null || !window.IsHandleCreated) return;
            paint.Clear(Color.Transparent);

            Color outline   = Color.FromArgb(255, 36, 31, 33);
            Color baseDark  = Color.FromArgb(255, 115, 77, 64);
            Color baseMid   = Color.FromArgb(255, 158, 110, 92);
            Color baseHi    = Color.FromArgb(255, 199, 153, 128);
            Color sisalDark = Color.FromArgb(255, 184, 145, 94);
            Color sisalMid  = Color.FromArgb(255, 217, 184, 133);
            Color sisalHi   = Color.FromArgb(255, 237, 212, 166);
            Color stringCol = Color.FromArgb(255, 102, 87, 77);
            Color ballMain  = Color.FromArgb(255, 240, 117, 133);
            Color ballHi    = Color.FromArgb(255, 255, 184, 194);

            Rect(2, 0, 18, 5, outline);
            Rect(3, 1, 16, 3, baseMid);
            Rect(3, 1, 16, 1, baseDark);
            Rect(3, 3, 16, 1, baseHi);

            Rect(7, 4, 8, 22, outline);
            for (int gy = 5; gy < 26; gy++)
            {
                int band = gy % 3;
                Color col = band == 0 ? sisalDark : (band == 1 ? sisalMid : sisalHi);
                Rect(8, gy, 6, 1, col);
                Rect(8 + (gy % 4), gy, 1, 1, band == 0 ? sisalMid : sisalDark);
            }

            Rect(3, 25, 16, 5, outline);
            Rect(4, 26, 14, 3, baseMid);
            Rect(4, 26, 14, 1, baseDark);
            Rect(4, 28, 14, 1, baseHi);

            int swingOffset = (int)Math.Round(Math.Sin(swingPhase) * swingAmp * 2.4);
            int anchorX = 5;
            for (int step = 0; step < 6; step++)
            {
                int sx = anchorX + (int)Math.Round(swingOffset * (step / 5.0));
                Rect(sx, 24 - step, 1, 1, stringCol);
            }
            int bx = Math.Max(1, Math.Min(18, anchorX + swingOffset - 1));
            int by = 16;
            Rect(bx - 1, by, 5, 4, outline);
            Rect(bx, by + 1, 3, 2, ballMain);
            Rect(bx, by + 2, 1, 1, ballHi);

            if (scratchSpark > 0.05)
            {
                int sa = (int)Math.Round(scratchSpark * 255);
                Color sp = Color.FromArgb(sa, 255, 230, 158);
                Rect(6, 12, 1, 1, sp); Rect(5, 13, 1, 1, sp);
                Rect(6, 16, 1, 1, sp); Rect(5, 15, 1, 1, sp);
                Rect(15, 14, 1, 1, sp); Rect(16, 15, 1, 1, sp);
            }

            Premultiply(surface, ref pixels);
            Layered.Present(window, surface, winX, winTop);
        }

        void Rect(int gx, int gyFromBottom, int gw, int gh, Color color)
        {
            int yTop = totalH - (gyFromBottom + gh) * px;
            using (var b = new SolidBrush(color))
            {
                paint.FillRectangle(b, gx * px, yTop, gw * px, gh * px);
            }
        }

        static string StateFile { get { return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "scratchpost.txt"); } }

        void LoadState()
        {
            try
            {
                if (!File.Exists(StateFile)) return;
                IsVisible = File.ReadAllText(StateFile).Trim() != "0";
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        void SaveState()
        {
            try { File.WriteAllText(StateFile, IsVisible ? "1" : "0"); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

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
            finally { bitmap.UnlockBits(data); }
        }

        [DllImport("user32.dll")]
        static extern short GetAsyncKeyState(int vKey);
    }

    // MARK: toggleable floating needs monitor HUD

    sealed class CatNeedSnapshot
    {
        public readonly string Name;
        public readonly string State;
        public readonly double Energy;
        public readonly double Hunger;
        public readonly double Thirst;
        public readonly double Bladder;
        public readonly double Mood;

        public CatNeedSnapshot(string name, string state, double energy, double hunger, double thirst, double bladder, double mood)
        {
            Name = name;
            State = state;
            Energy = energy;
            Hunger = hunger;
            Thirst = thirst;
            Bladder = bladder;
            Mood = mood;
        }
    }

    sealed class NeedsMonitor
    {
        readonly PetWindow window = new PetWindow();
        readonly Timer timer = new Timer { Interval = 250 };
        Bitmap surface;
        Graphics paint;
        byte[] pixels = new byte[0];
        bool disposed;
        bool fullscreenHidden;
        int winW = 224, winH = 120;
        double topMostIn = 0.5;

        public bool IsVisible = true;
        public Func<List<CatNeedSnapshot>> SnapshotsProvider;
        public Func<string> FooterProvider;

        public NeedsMonitor()
        {
            LoadState();
            timer.Tick += (s, e) => RefreshNow();
        }

        public void Start()
        {
            if (disposed) return;
            ApplyVisibility();
        }

        public void Dismiss()
        {
            if (disposed) return;
            disposed = true;
            timer.Stop();
            timer.Dispose();
            window.Hide();
            window.Dispose();
            if (paint != null) { paint.Dispose(); paint = null; }
            if (surface != null) { surface.Dispose(); surface = null; }
        }

        public void SetVisible(bool visible)
        {
            IsVisible = visible;
            SaveState();
            ApplyVisibility();
        }

        public void SetFullscreenHidden(bool hidden)
        {
            if (fullscreenHidden == hidden) return;
            fullscreenHidden = hidden;
            ApplyVisibility();
        }

        void ApplyVisibility()
        {
            if (disposed) return;
            if (IsVisible && !fullscreenHidden)
            {
                window.Show();
                Layered.EnsureTopMost(window);
                RefreshNow();
                timer.Start();
            }
            else
            {
                timer.Stop();
                window.Hide();
            }
        }

        public void RefreshNow()
        {
            if (disposed || !IsVisible || fullscreenHidden || !window.IsHandleCreated) return;
            List<CatNeedSnapshot> snaps = SnapshotsProvider != null ? SnapshotsProvider() : new List<CatNeedSnapshot>();
            string footer = FooterProvider != null ? FooterProvider() : "";

            int count = Math.Max(1, snaps.Count);
            int perCatH = 18 + 5 * 15;
            int sepH = count > 1 ? (count - 1) * 9 : 0;
            int totalH = 10 + count * perCatH + sepH + 24 + 6;
            int totalW = 224;

            if (surface == null || winW != totalW || winH != totalH)
            {
                winW = totalW;
                winH = totalH;
                if (paint != null) paint.Dispose();
                if (surface != null) surface.Dispose();
                surface = new Bitmap(winW, winH, PixelFormat.Format32bppArgb);
                paint = Graphics.FromImage(surface);
                paint.SmoothingMode = SmoothingMode.AntiAlias;
                paint.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            }

            paint.Clear(Color.Transparent);
            using (GraphicsPath card = RoundedRect(0.5f, 0.5f, winW - 1f, winH - 1f, 10f))
            using (var bg = new SolidBrush(Color.FromArgb(218, 25, 28, 38)))
            using (var border = new Pen(Color.FromArgb(36, 255, 255, 255), 1f))
            {
                paint.FillPath(bg, card);
                paint.DrawPath(border, card);
            }

            float padX = 11f;
            float y = 10f;
            using (var titleFont = new Font("Segoe UI", 11f, FontStyle.Bold, GraphicsUnit.Pixel))
            using (var stateFont = new Font("Segoe UI", 10f, FontStyle.Regular, GraphicsUnit.Pixel))
            using (var labelFont = new Font("Segoe UI", 10f, FontStyle.Regular, GraphicsUnit.Pixel))
            using (var pctFont = new Font("Consolas", 9.5f, FontStyle.Regular, GraphicsUnit.Pixel))
            using (var whiteBrush = new SolidBrush(Color.White))
            using (var stateBrush = new SolidBrush(Color.FromArgb(255, 184, 199, 224)))
            using (var labelBrush = new SolidBrush(Color.FromArgb(255, 209, 217, 230)))
            using (var footerBrush = new SolidBrush(Color.FromArgb(255, 173, 186, 204)))
            using (var trackBrush = new SolidBrush(Color.FromArgb(30, 255, 255, 255)))
            using (var sepBrush = new SolidBrush(Color.FromArgb(26, 255, 255, 255)))
            using (var tickBrush = new SolidBrush(Color.FromArgb(140, 255, 255, 255)))
            {
                for (int i = 0; i < snaps.Count; i++)
                {
                    CatNeedSnapshot snap = snaps[i];
                    if (i > 0)
                    {
                        paint.FillRectangle(sepBrush, padX, y + 2f, winW - padX * 2f, 1f);
                        y += 9f;
                    }
                    paint.DrawString(snap.Name, titleFont, whiteBrush, padX, y);
                    SizeF stSz = paint.MeasureString(snap.State, stateFont);
                    paint.DrawString(snap.State, stateFont, stateBrush, winW - padX - stSz.Width, y + 1f);
                    y += 18f;

                    Color energyCol = snap.Energy < 22
                        ? Color.FromArgb(255, 250, 107, 107)
                        : (snap.Energy < 40 ? Color.FromArgb(255, 250, 199, 87) : Color.FromArgb(255, 92, 224, 138));
                    Color hungerCol = snap.Hunger >= 68
                        ? Color.FromArgb(255, 255, 112, 87)
                        : Color.FromArgb(255, 255, 166, 87);
                    Color thirstCol = snap.Thirst >= 68
                        ? Color.FromArgb(255, 61, 194, 255)
                        : Color.FromArgb(255, 102, 204, 255);
                    Color litterCol = snap.Bladder >= 68
                        ? Color.FromArgb(255, 82, 235, 178)
                        : Color.FromArgb(255, 115, 219, 184);
                    Color moodCol = Color.FromArgb(255, 250, 128, 173);

                    DrawBar("Energy",   snap.Energy,  energyCol, null, padX, ref y, labelFont, pctFont, labelBrush, trackBrush, tickBrush);
                    DrawBar("Hunger",   snap.Hunger,  hungerCol, 68.0, padX, ref y, labelFont, pctFont, labelBrush, trackBrush, tickBrush);
                    DrawBar("Thirst",   snap.Thirst,  thirstCol, 68.0, padX, ref y, labelFont, pctFont, labelBrush, trackBrush, tickBrush);
                    DrawBar("Bathroom", snap.Bladder, litterCol, 68.0, padX, ref y, labelFont, pctFont, labelBrush, trackBrush, tickBrush);
                    DrawBar("Mood",     snap.Mood,    moodCol,   null, padX, ref y, labelFont, pctFont, labelBrush, trackBrush, tickBrush);
                }

                if (!string.IsNullOrEmpty(footer))
                {
                    paint.FillRectangle(sepBrush, padX, y + 1f, winW - padX * 2f, 1f);
                    y += 6f;
                    paint.DrawString(footer, pctFont, footerBrush, padX, y);
                }
            }

            Premultiply(surface, ref pixels);
            Rectangle wa = Screen.PrimaryScreen != null ? Screen.PrimaryScreen.WorkingArea : SystemInformation.WorkingArea;
            int wx = wa.Right - winW - 14;
            int wy = wa.Top + 12;
            Layered.Present(window, surface, wx, wy);

            topMostIn -= 0.25;
            if (topMostIn <= 0)
            {
                topMostIn = 1.0;
                Layered.EnsureTopMost(window);
            }
        }

        void DrawBar(string label, double value, Color color, double? threshold, float padX, ref float y,
            Font labelFont, Font pctFont, Brush labelBrush, Brush trackBrush, Brush tickBrush)
        {
            double clamped = Math.Min(100, Math.Max(0, value));
            paint.DrawString(label, labelFont, labelBrush, padX, y - 1f);

            float barX = padX + 56f;
            float barW = winW - padX * 2f - 56f - 34f;
            float barH = 6f;
            float barY = y + 3f;

            using (GraphicsPath track = RoundedRect(barX, barY, barW, barH, 3f))
            {
                paint.FillPath(trackBrush, track);
            }
            float fillW = clamped > 0.5 ? Math.Max(3f, (float)(barW * (clamped / 100.0))) : 0f;
            if (fillW > 0f)
            {
                using (var fillBrush = new SolidBrush(color))
                using (GraphicsPath fill = RoundedRect(barX, barY, fillW, barH, 3f))
                {
                    paint.FillPath(fillBrush, fill);
                }
            }
            if (threshold.HasValue)
            {
                float tx = barX + (float)(barW * (threshold.Value / 100.0));
                paint.FillRectangle(tickBrush, tx, barY - 1f, 1f, barH + 2f);
            }
            string pct = ((int)Math.Round(clamped)) + "%";
            SizeF pctSz = paint.MeasureString(pct, pctFont);
            paint.DrawString(pct, pctFont, labelBrush, winW - padX - pctSz.Width, y - 1f);
            y += 15f;
        }

        static GraphicsPath RoundedRect(float x, float y, float w, float h, float r)
        {
            float d = Math.Min(r * 2f, Math.Min(w, h));
            var path = new GraphicsPath();
            path.AddArc(x, y, d, d, 180, 90);
            path.AddArc(x + w - d, y, d, d, 270, 90);
            path.AddArc(x + w - d, y + h - d, d, d, 0, 90);
            path.AddArc(x, y + h - d, d, d, 90, 90);
            path.CloseFigure();
            return path;
        }

        static string StateFile { get { return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "monitor.txt"); } }

        void LoadState()
        {
            try
            {
                if (!File.Exists(StateFile)) return;
                IsVisible = File.ReadAllText(StateFile).Trim() != "0";
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        void SaveState()
        {
            try { File.WriteAllText(StateFile, IsVisible ? "1" : "0"); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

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
            finally { bitmap.UnlockBits(data); }
        }
    }

    // MARK: startup cat house intro

    /// Cozy pixel-art cat house that pops up on launch, lets the cat(s) step out
    /// of its doorway with a greeting, and gently fades away.
    sealed class CatHouse
    {
        readonly PetWindow window = new PetWindow();
        readonly Timer timer = new Timer { Interval = 16 };
        Bitmap surface;
        Graphics paint;
        byte[] pixels = new byte[0];
        readonly double holdDuration;
        double age;
        int baseX, baseTop, w, h, px;
        bool disposed;

        public CatHouse(double centerX, int floorBottom, double scale, double holdDuration)
        {
            this.holdDuration = holdDuration;
            px = Math.Max(2, (int)Math.Round(4.0 * scale));
            w = px * 34;
            h = px * 28;
            baseX = (int)Math.Round(centerX - w / 2.0);
            baseTop = floorBottom - 2 - h;

            surface = new Bitmap(w, h, PixelFormat.Format32bppArgb);
            paint = Graphics.FromImage(surface);
            DrawHouse();
            Premultiply(surface, ref pixels);

            timer.Tick += OnTick;
        }

        public void Play()
        {
            if (disposed) return;
            window.Show();
            Layered.EnsureTopMost(window);
            Layered.Present(window, surface, baseX, baseTop + 10, 0);
            timer.Start();
        }

        public void Dismiss()
        {
            if (disposed) return;
            disposed = true;
            timer.Stop();
            timer.Dispose();
            if (!window.IsDisposed) window.Close();
            window.Dispose();
            if (paint != null) { paint.Dispose(); paint = null; }
            if (surface != null) { surface.Dispose(); surface = null; }
        }

        void OnTick(object sender, EventArgs e)
        {
            if (disposed) return;
            age += 1.0 / 60.0;
            const double fadeIn = 0.42;
            double fadeOutStart = fadeIn + holdDuration;
            const double fadeOut = 0.65;

            if (age < fadeIn)
            {
                double u = age / fadeIn;
                double ease = 1.0 - Math.Pow(1.0 - u, 3);
                byte alpha = (byte)Math.Min(255, Math.Max(0, (int)Math.Round(ease * 255)));
                Layered.Present(window, surface, baseX, baseTop + (int)Math.Round((1.0 - ease) * 10), alpha);
            }
            else if (age < fadeOutStart)
            {
                Layered.Present(window, surface, baseX, baseTop, 255);
            }
            else if (age < fadeOutStart + fadeOut)
            {
                double u = (age - fadeOutStart) / fadeOut;
                byte alpha = (byte)Math.Min(255, Math.Max(0, (int)Math.Round((1.0 - u) * 255)));
                Layered.Present(window, surface, baseX, baseTop + (int)Math.Round(u * 6), alpha);
            }
            else
            {
                Dismiss();
            }
        }

        void Rect(int gx, int gyFromBottom, int gw, int gh, Color color)
        {
            int yTop = h - (gyFromBottom + gh) * px;
            using (var b = new SolidBrush(color))
            {
                paint.FillRectangle(b, gx * px, yTop, gw * px, gh * px);
            }
        }

        void DrawHouse()
        {
            paint.Clear(Color.Transparent);
            Color outline  = Color.FromArgb(255, 36, 28, 28);
            Color wall     = Color.FromArgb(255, 242, 222, 196);
            Color wallDark = Color.FromArgb(255, 214, 189, 156);
            Color wallHi   = Color.FromArgb(255, 252, 242, 224);
            Color roof     = Color.FromArgb(255, 214, 92, 61);
            Color roofDark = Color.FromArgb(255, 168, 61, 36);
            Color roofHi   = Color.FromArgb(255, 240, 128, 94);
            Color wood     = Color.FromArgb(255, 140, 89, 59);
            Color interior = Color.FromArgb(255, 28, 20, 26);
            Color innerHi  = Color.FromArgb(255, 48, 36, 43);
            Color emblem   = Color.FromArgb(255, 245, 115, 133);
            Color mat      = Color.FromArgb(255, 199, 143, 89);
            Color grass    = Color.FromArgb(255, 107, 173, 97);

            Rect(3, 0, 28, 18, outline);
            Rect(4, 1, 26, 16, wall);
            Rect(4, 1, 26, 1, wallDark);
            Rect(4, 5, 26, 1, wallDark);
            Rect(4, 9, 26, 1, wallDark);
            Rect(4, 13, 26, 1, wallDark);
            Rect(4, 15, 26, 2, wallDark);
            Rect(5, 2, 2, 12, wallHi);

            for (int step = 0; step < 10; step++)
            {
                int gy = 16 + step;
                int inset = step;
                int gw = 34 - inset * 2;
                if (gw < 6) break;
                Rect(inset, gy, gw, 1, outline);
                if (gw > 2)
                {
                    Color fillCol = step == 0 ? roofDark : (step % 3 == 1 ? roofHi : roof);
                    Rect(inset + 1, gy, gw - 2, 1, fillCol);
                }
            }
            Rect(10, 25, 14, 1, outline);

            // Cat-ear peaks on roof
            Rect(8, 23, 5, 1, outline); Rect(9, 24, 4, 1, outline); Rect(10, 25, 3, 1, outline); Rect(11, 26, 2, 1, outline);
            Rect(9, 23, 3, 1, roof); Rect(10, 24, 2, 1, roofHi); Rect(11, 25, 1, 1, emblem);
            Rect(21, 23, 5, 1, outline); Rect(21, 24, 4, 1, outline); Rect(21, 25, 3, 1, outline); Rect(21, 26, 2, 1, outline);
            Rect(22, 23, 3, 1, roof); Rect(22, 24, 2, 1, roofHi); Rect(22, 25, 1, 1, emblem);

            // Cozy arched doorway
            Rect(10, 0, 14, 12, wood);
            Rect(11, 12, 12, 1, wood);
            Rect(12, 13, 10, 1, wood);
            Rect(11, 0, 12, 11, interior);
            Rect(12, 11, 10, 1, interior);
            Rect(13, 12, 8, 1, interior);
            Rect(12, 1, 2, 9, innerHi);

            // Heart crest above doorway
            Rect(16, 15, 2, 1, emblem);
            Rect(15, 16, 4, 1, emblem);
            Rect(15, 17, 1, 1, emblem);
            Rect(18, 17, 1, 1, emblem);

            // Welcome mat & grass
            Rect(11, 0, 12, 1, mat);
            Rect(2, 0, 2, 2, grass);
            Rect(30, 0, 2, 2, grass);
        }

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
            finally { bitmap.UnlockBits(data); }
        }
    }

    // MARK: persistent cozy cat house (primary display, left-mid)

    /// Persistent cozy pixel-art cat house sitting on the primary display.
    /// Cats probabilistically choose to curl up inside for naps; click to gently wake them.
    sealed class CatHouseStation
    {
        const int VK_LBUTTON = 0x01;
        readonly PetWindow window = new PetWindow();
        readonly Timer pollTimer = new Timer { Interval = 33 };
        Bitmap surface;
        Graphics paint;
        byte[] pixels = new byte[0];
        bool lastLeft;
        bool disposed;

        public bool IsVisible = true;
        public bool IsOccupied;
        bool fullscreenHidden;
        double scale = 1.0;
        double zzzPhase;
        double topMostIn = 0.5;
        int px = 3, totalW = 1, totalH = 1, winX, winTop;

        public Rectangle HouseRect;
        public System.Action OnWakeOccupant;
        public System.Action OnChange;

        public double DoorwayX { get { return HouseRect.Left + HouseRect.Width / 2.0; } }

        public CatHouseStation()
        {
            LoadState();
            pollTimer.Tick += OnTick;
        }

        public void Start()
        {
            if (disposed) return;
            Place();
            if (IsVisible && !fullscreenHidden)
            {
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
            pollTimer.Start();
        }

        public void Dismiss()
        {
            if (disposed) return;
            disposed = true;
            pollTimer.Stop();
            pollTimer.Dispose();
            window.Hide();
            window.Dispose();
            if (paint != null) { paint.Dispose(); paint = null; }
            if (surface != null) { surface.Dispose(); surface = null; }
        }

        public void SetScale(double value)
        {
            scale = value;
            Place();
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
        }

        public void SetVisible(bool visible)
        {
            IsVisible = visible;
            SaveState();
            if (visible && !fullscreenHidden)
            {
                Place();
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
            else
            {
                window.Hide();
            }
            if (OnChange != null) OnChange();
        }

        public void SetFullscreenHidden(bool hidden)
        {
            if (fullscreenHidden == hidden) return;
            fullscreenHidden = hidden;
            if (hidden || !IsVisible)
            {
                window.Hide();
            }
            else
            {
                Place();
                window.Show();
                Layered.EnsureTopMost(window);
                Redraw();
            }
        }

        public void SetOccupied(bool occupied)
        {
            if (IsOccupied == occupied) return;
            IsOccupied = occupied;
            if (IsVisible && !fullscreenHidden && window.IsHandleCreated) Redraw();
            if (OnChange != null) OnChange();
        }

        void OnTick(object sender, EventArgs e)
        {
            if (disposed || !IsVisible || fullscreenHidden) return;
            bool left = (GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0;
            if (left && !lastLeft)
            {
                Point p = Cursor.Position;
                Rectangle hit = HouseRect;
                hit.Inflate(6, 6);
                if (hit.Contains(p) && IsOccupied)
                {
                    if (OnWakeOccupant != null) OnWakeOccupant();
                }
            }
            lastLeft = left;

            if (IsOccupied)
            {
                zzzPhase += 0.033;
                Redraw();
            }

            topMostIn -= 0.033;
            if (topMostIn <= 0)
            {
                topMostIn = 0.5;
                Layered.EnsureTopMost(window);
            }
        }

        void Place()
        {
            px = Math.Max(2, (int)Math.Round(3.5 * scale));
            totalW = px * 34;
            totalH = px * 32;

            if (paint != null) paint.Dispose();
            if (surface != null) surface.Dispose();
            surface = new Bitmap(totalW, totalH, PixelFormat.Format32bppArgb);
            paint = Graphics.FromImage(surface);
            paint.SmoothingMode = SmoothingMode.AntiAlias;
            paint.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;

            Rectangle screen = Screen.PrimaryScreen != null
                ? Screen.PrimaryScreen.Bounds
                : SystemInformation.VirtualScreen;
            winX = screen.Left + Math.Max(130, (int)Math.Round(150.0 * scale));
            winTop = screen.Bottom - 2 - totalH;

            HouseRect = new Rectangle(winX + px * 3, screen.Bottom - 2 - px * 26, px * 28, px * 26);
        }

        void Redraw()
        {
            if (paint == null || surface == null || !window.IsHandleCreated) return;
            paint.Clear(Color.Transparent);

            Color outline  = Color.FromArgb(255, 36, 28, 28);
            Color wall     = Color.FromArgb(255, 242, 222, 196);
            Color wallDark = Color.FromArgb(255, 214, 189, 156);
            Color wallHi   = Color.FromArgb(255, 252, 242, 224);
            Color roof     = Color.FromArgb(255, 214, 92, 61);
            Color roofDark = Color.FromArgb(255, 168, 61, 36);
            Color roofHi   = Color.FromArgb(255, 240, 128, 94);
            Color wood     = Color.FromArgb(255, 140, 89, 59);
            Color interior = IsOccupied ? Color.FromArgb(255, 79, 51, 36) : Color.FromArgb(255, 28, 20, 26);
            Color innerHi  = IsOccupied ? Color.FromArgb(255, 194, 138, 66) : Color.FromArgb(255, 48, 36, 43);
            Color emblem   = Color.FromArgb(255, 245, 115, 133);
            Color mat      = Color.FromArgb(255, 199, 143, 89);
            Color grass    = Color.FromArgb(255, 107, 173, 97);

            Rect(3, 0, 28, 18, outline);
            Rect(4, 1, 26, 16, wall);
            Rect(4, 1, 26, 1, wallDark);
            Rect(4, 5, 26, 1, wallDark);
            Rect(4, 9, 26, 1, wallDark);
            Rect(4, 13, 26, 1, wallDark);
            Rect(4, 15, 26, 2, wallDark);
            Rect(5, 2, 2, 12, wallHi);

            for (int step = 0; step < 10; step++)
            {
                int gy = 16 + step;
                int inset = step;
                int gw = 34 - inset * 2;
                if (gw < 6) break;
                Rect(inset, gy, gw, 1, outline);
                if (gw > 2)
                {
                    Color fillCol = step == 0 ? roofDark : (step % 3 == 1 ? roofHi : roof);
                    Rect(inset + 1, gy, gw - 2, 1, fillCol);
                }
            }
            Rect(10, 25, 14, 1, outline);

            // Cat-ear peaks on roof
            Rect(8, 23, 5, 1, outline); Rect(9, 24, 4, 1, outline); Rect(10, 25, 3, 1, outline); Rect(11, 26, 2, 1, outline);
            Rect(9, 23, 3, 1, roof); Rect(10, 24, 2, 1, roofHi); Rect(11, 25, 1, 1, emblem);
            Rect(21, 23, 5, 1, outline); Rect(21, 24, 4, 1, outline); Rect(21, 25, 3, 1, outline); Rect(21, 26, 2, 1, outline);
            Rect(22, 23, 3, 1, roof); Rect(22, 24, 2, 1, roofHi); Rect(22, 25, 1, 1, emblem);

            // Cozy arched doorway
            Rect(10, 0, 14, 12, wood);
            Rect(11, 12, 12, 1, wood);
            Rect(12, 13, 10, 1, wood);
            Rect(11, 0, 12, 11, interior);
            Rect(12, 11, 10, 1, interior);
            Rect(13, 12, 8, 1, interior);
            if (IsOccupied)
            {
                Rect(12, 1, 10, 8, Color.FromArgb(145, 255, 199, 107));
                Rect(14, 2, 6, 4, innerHi);
            }
            else
            {
                Rect(12, 1, 2, 9, innerHi);
            }

            // Heart crest above doorway
            Rect(16, 15, 2, 1, emblem);
            Rect(15, 16, 4, 1, emblem);
            Rect(15, 17, 1, 1, emblem);
            Rect(18, 17, 1, 1, emblem);

            // Welcome mat & grass
            Rect(11, 0, 12, 1, mat);
            Rect(2, 0, 2, 2, grass);
            Rect(30, 0, 2, 2, grass);

            // Floating Zzz above roof while a cat is napping inside
            if (IsOccupied)
            {
                double t = (zzzPhase % 2.0) / 2.0;
                double alpha = t < 0.2 ? (t / 0.2) : (t > 0.7 ? ((1.0 - t) / 0.3) : 1.0);
                int a = (int)Math.Round(alpha * 255);
                if (a > 4)
                {
                    float fontSize = Math.Max(9f, (float)(11.5 * scale));
                    float zx = totalW * 0.56f + (float)(Math.Sin(zzzPhase * 3.0) * 3.0);
                    float zy = (float)(totalH - px * 27.5 - t * px * 4.5);
                    using (var font = new Font("Segoe UI", fontSize, FontStyle.Bold, GraphicsUnit.Pixel))
                    using (var outlineB = new SolidBrush(Color.FromArgb((int)(a * 0.85), 36, 46, 82)))
                    using (var fillB = new SolidBrush(Color.FromArgb(a, 199, 219, 255)))
                    {
                        paint.DrawString("Z", font, outlineB, zx + 1, zy + 1);
                        paint.DrawString("Z", font, fillB, zx, zy);
                    }
                }
            }

            Premultiply(surface, ref pixels);
            Layered.Present(window, surface, winX, winTop);
        }

        void Rect(int gx, int gyFromBottom, int gw, int gh, Color color)
        {
            int yTop = totalH - (gyFromBottom + gh) * px;
            using (var b = new SolidBrush(color))
            {
                paint.FillRectangle(b, gx * px, yTop, gw * px, gh * px);
            }
        }

        static string StateFile { get { return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "house.txt"); } }

        void LoadState()
        {
            try
            {
                if (!File.Exists(StateFile)) return;
                IsVisible = File.ReadAllText(StateFile).Trim() != "0";
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        void SaveState()
        {
            try { File.WriteAllText(StateFile, IsVisible ? "1" : "0"); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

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
            finally { bitmap.UnlockBits(data); }
        }

        [DllImport("user32.dll")]
        static extern short GetAsyncKeyState(int vKey);
    }

    // MARK: the pet


    // MARK the toy ball

    /// The ball the user throws and the cats chase, catch, and bat back and forth.
    sealed class BallToy
    {
        public enum Phase { Resting, Flying, Dragging, Held }

        /// How big the ball is.
        public enum Size { Small = 0, Medium = 1, Big = 2 }

        const int VK_LBUTTON = 0x01;
        /// Downward acceleration, in points per second squared.
        const double Gravity = 1500;
        /// How much of the vertical speed survives a bounce.
        const double Restitution = 0.46;
        /// How much of the sideways speed survives a bounce.
        const double Friction = 0.72;
        /// Air resistance, per second.
        const double Drag = 0.10;
        /// The fastest the ball may travel.
        const double MaxSpeed = 2400;
        /// Below this the ball has stopped rolling.
        const double RestSpeed = 16;

        readonly PetWindow window = new PetWindow();
        readonly Timer timer = new Timer { Interval = 16 };
        Bitmap surface;
        Graphics paint;
        byte[] pixels = new byte[0];

        public Phase CurrentPhase = Phase.Resting;
        /// Where the ball is, in screen pixels.
        public double PosX, PosY;
        double velX, velY;
        double spin;
        double scale = 1.0;
        double lastTick = Now;
        bool disposed;
        bool lastLeft;
        bool fullscreenHidden;

        readonly List<Point> trail = new List<Point>();
        readonly List<double> trailTimes = new List<double>();
        double dragOffsetX, dragOffsetY;

        /// The cat that has the ball in its mouth, if any.
        public CatPet Holder;
        /// Called when the ball goes flying. True when a cat threw it.
        public Action<bool> OnThrow;

        /// How big the ball is on screen, in pixels.
        public double Radius { get { return 14 * SizeFactor(BallSize) * scale; } }

        /// The size the user picked.
        public Size BallSize = Size.Medium;
        /// Whether the ball is on the desk at all.
        public bool IsVisible = true;
        static readonly string StateFile = "ball.txt";

        static double SizeFactor(Size size)
        {
            switch (size)
            {
                case Size.Small: return 0.65;
                case Size.Medium: return 1.0;
                default: return 1.45;
            }
        }

        [DllImport("user32.dll")]
        static extern short GetAsyncKeyState(int vKey);

        static double Now
        {
            get { return Stopwatch.GetTimestamp() / (double)Stopwatch.Frequency; }
        }

        public BallToy()
        {
            timer.Tick += OnTick;
        }

        public void Start()
        {
            if (disposed) return;
            LoadState();
            SetScale(scale);
            Place();
            if (IsVisible)
            {
                window.Show();
                Layered.EnsureTopMost(window);
            }
            timer.Start();
        }

        public void Dismiss()
        {
            if (disposed) return;
            disposed = true;
            timer.Stop();
            timer.Dispose();
            window.Hide();
            window.Dispose();
            if (paint != null) { paint.Dispose(); paint = null; }
            if (surface != null) { surface.Dispose(); surface = null; }
        }

        public void SetScale(double value)
        {
            scale = value;
            EnsureSurface();
            PosY = CatPet.FloorAt(PosX) - Radius;
        }

        void EnsureSurface()
        {
            int size = (int)Math.Round((Radius + 2) * 2);
            if (surface != null && surface.Width == size) return;
            if (paint != null) { paint.Dispose(); paint = null; }
            if (surface != null) { surface.Dispose(); surface = null; }
            surface = new Bitmap(size, size, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
            paint = Graphics.FromImage(surface);
            paint.SmoothingMode = SmoothingMode.AntiAlias;
        }

        /// Make the ball bigger or smaller.
        public void SetSize(Size newSize)
        {
            if (BallSize == newSize) return;
            BallSize = newSize;
            SaveState();
            EnsureSurface();
            PosY = CatPet.FloorAt(PosX) - Radius;
            Present();
        }

        /// Put the ball on the desk, or take it off again.
        public void SetVisible(bool visible)
        {
            if (IsVisible == visible) return;
            IsVisible = visible;
            SaveState();
            if (visible)
            {
                CurrentPhase = Phase.Resting;
                Place();
                if (!fullscreenHidden) { window.Show(); Layered.EnsureTopMost(window); }
            }
            else
            {
                window.Hide();
            }
        }

        void LoadState()
        {
            try
            {
                if (!File.Exists(StateFile)) return;
                string[] parts = File.ReadAllText(StateFile).Split(',');
                int v;
                if (parts.Length >= 1 && int.TryParse(parts[0].Trim(), out v) && v >= 0 && v <= 2)
                    BallSize = (Size)v;
                if (parts.Length >= 2) IsVisible = parts[1].Trim() != "0";
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        void SaveState()
        {
            try
            {
                File.WriteAllText(StateFile, ((int)BallSize).ToString(CultureInfo.InvariantCulture)
                    + "," + (IsVisible ? "1" : "0"));
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        /// Get out of the way of a fullscreen app.
        public void SetFullscreenHidden(bool hidden)
        {
            if (fullscreenHidden == hidden) return;
            fullscreenHidden = hidden;
            if (hidden)
            {
                window.Hide();
            }
            else if (IsVisible)
            {
                window.Show();
                Layered.EnsureTopMost(window);
            }
        }

        /// Park the ball on the floor by the bowls.
        public void Place()
        {
            Rectangle bounds = Screen.PrimaryScreen.Bounds;
            PosX = bounds.Right - 165;
            PosY = CatPet.FloorAt(PosX) - Radius;
            velX = 0;
            velY = 0;
            spin = 0;
            if (CurrentPhase != Phase.Dragging) CurrentPhase = Phase.Resting;
            Present();
        }

        // MARK the throw

        /// The area the user has to hit to grab the ball.
        Rectangle GrabRect()
        {
            int r = (int)Math.Round(Radius + 10);
            return new Rectangle((int)Math.Round(PosX) - r, (int)Math.Round(PosY) - r, r * 2, r * 2);
        }

        void Grab(Point p)
        {
            // The cat lets go of the ball when the user takes it.
            if (Holder != null)
            {
                Holder.LetBallGo();
                Holder = null;
            }
            CurrentPhase = Phase.Dragging;
            dragOffsetX = PosX - p.X;
            dragOffsetY = PosY - p.Y;
            trail.Clear();
            trailTimes.Clear();
        }

        void Release()
        {
            if (CurrentPhase != Phase.Dragging) return;
            CurrentPhase = Phase.Flying;
            PointF v = ThrowVelocity();
            velX = v.X;
            velY = v.Y;
            trail.Clear();
            trailTimes.Clear();
            if (OnThrow != null) OnThrow(false);
        }

        /// How fast the ball was moving when it was let go.
        PointF ThrowVelocity()
        {
            if (trail.Count < 2) return PointF.Empty;
            int count = Math.Min(4, trail.Count);
            int first = trail.Count - count;
            int last = trail.Count - 1;
            double dt = trailTimes[last] - trailTimes[first];
            if (dt <= 0.008 || dt >= 0.4) return PointF.Empty;
            double vx = (trail[last].X - trail[first].X) / dt;
            double vy = (trail[last].Y - trail[first].Y) / dt;
            double speed = Math.Sqrt(vx * vx + vy * vy);
            if (speed > MaxSpeed)
            {
                vx = vx / speed * MaxSpeed;
                vy = vy / speed * MaxSpeed;
            }
            return new PointF((float)vx, (float)vy);
        }

        // MARK catching

        /// A cat gets the ball. Returns false if somebody else already has it.
        public bool CatchBall(CatPet cat)
        {
            if (Holder != null || CurrentPhase == Phase.Dragging || !IsVisible) return false;
            Holder = cat;
            CurrentPhase = Phase.Held;
            velX = 0;
            velY = 0;
            return true;
        }

        /// The ball leaves the cat's mouth with a shove.
        public void ReleaseBall(double vx, double vy)
        {
            Holder = null;
            CurrentPhase = Phase.Flying;
            velX = vx;
            velY = vy;
            if (OnThrow != null) OnThrow(true);
        }

        // MARK physics

        void OnTick(object sender, EventArgs e)
        {
            if (disposed || !IsVisible) return;
            double now = Now;
            double dt = now - lastTick;
            lastTick = now;
            if (dt < 0.001) dt = 0.001;
            if (dt > 0.05) dt = 0.05;

            bool left = (GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0;
            if (left && !lastLeft)
            {
                Point p = Cursor.Position;
                if (GrabRect().Contains(p)) Grab(p);
            }
            else if (!left && lastLeft && CurrentPhase == Phase.Dragging)
            {
                Release();
            }
            lastLeft = left;

            if (CurrentPhase == Phase.Dragging)
            {
                // The ball follows the pointer. This is done from the timer
                // rather than from the drag events, so it stays smooth.
                Point p = Cursor.Position;
                PosX = p.X + dragOffsetX;
                PosY = p.Y + dragOffsetY;
                trail.Add(p);
                trailTimes.Add(now);
                if (trail.Count > 24) { trail.RemoveAt(0); trailTimes.RemoveAt(0); }
            }
            else if (CurrentPhase == Phase.Flying)
            {
                Fly(dt);
            }
            else if (CurrentPhase == Phase.Held && Holder == null)
            {
                // The cat that had it is gone: drop it.
                CurrentPhase = Phase.Flying;
                velX = 0;
                velY = 60;
            }
            Present();
        }

        void Fly(double dt)
        {
            velY += Gravity * dt;              // down is +y on Windows
            velX -= velX * Drag * dt;
            PosX += velX * dt;
            PosY += velY * dt;

            // The walls of the desktop.
            Rectangle world = SystemInformation.VirtualScreen;
            if (PosX < world.Left + Radius)
            {
                PosX = world.Left + Radius;
                velX = -velX * Restitution;
            }
            else if (PosX > world.Right - Radius)
            {
                PosX = world.Right - Radius;
                velX = -velX * Restitution;
            }

            // The floor of whichever display the ball is over.
            double floorY = CatPet.FloorAt(PosX) - Radius;
            if (PosY > floorY)
            {
                PosY = floorY;
                if (Math.Abs(velY) < 70)
                {
                    velY = 0;
                    velX *= 0.82;
                    if (Math.Abs(velX) < RestSpeed)
                    {
                        velX = 0;
                        CurrentPhase = Phase.Resting;
                    }
                }
                else
                {
                    velY = -velY * Restitution;
                    velX *= Friction;
                }
            }
            spin += (velX / Math.Max(1, Radius)) * dt;
        }

        /// Keep the little window sitting on the ball.
        void Present()
        {
            if (surface == null || paint == null) return;
            paint.Clear(Color.Transparent);
            float r = (float)Radius;
            float cx = surface.Width / 2f;
            float cy = surface.Height / 2f;
            using (SolidBrush body = new SolidBrush(Color.FromArgb(255, 240, 117, 133)))
            using (SolidBrush shine = new SolidBrush(Color.FromArgb(255, 255, 184, 194)))
            using (Pen edge = new Pen(Color.FromArgb(255, 184, 69, 86), Math.Max(1f, r * 0.16f)))
            {
                paint.FillEllipse(body, cx - r, cy - r, r * 2, r * 2);
                // A seam that turns with the spin.
                GraphicsState state = paint.Save();
                paint.TranslateTransform(cx, cy);
                paint.RotateTransform((float)(spin * 180.0 / Math.PI));
                using (Pen seam = new Pen(Color.FromArgb(255, 184, 69, 86), Math.Max(1f, r * 0.2f)))
                {
                    paint.DrawEllipse(seam, -r * 0.5f, -r * 1.7f, r, r * 3.4f);
                }
                paint.Restore(state);
                paint.FillEllipse(shine, cx - r * 0.62f, cy + r * 0.12f, r * 0.72f, r * 0.56f);
                paint.DrawEllipse(edge, cx - r, cy - r, r * 2, r * 2);
            }
            Premultiply(surface, ref pixels);
            if (!window.IsHandleCreated) return;
            Layered.Present(window, surface,
                (int)Math.Round(PosX - surface.Width / 2.0),
                (int)Math.Round(PosY - surface.Height / 2.0));
        }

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
    }

    // MARK: the wild bird

    /// A bird that flies across the desktop. The cats spot it, watch it, and
    /// leap for it — usually missing.
    ///
    /// It lives in its own little window, one level above the cats, so it can
    /// fly over the whole desktop at any height.
    sealed class BirdToy
    {
        public enum Phase { Away, Flying, Held, Leaving }

        /// How fast the bird cruises, in pixels per second.
        const double Cruise = 165;
        /// How quickly it turns towards the next place it wants to go.
        const double Turn = 3.2;
        /// How long it stays on screen, in seconds.
        const double StayMin = 8, StayMax = 14;
        /// How long before the next bird turns up, in seconds.
        const double GapMin = 45, GapMax = 100;
        /// The size of the little window, in pixels.
        const int SurfaceWidth = 56, SurfaceHeight = 40;

        readonly PetWindow window = new PetWindow();
        readonly Timer timer = new Timer { Interval = 16 };
        Bitmap surface;
        Graphics paint;
        byte[] pixels = new byte[0];

        public Phase CurrentPhase = Phase.Away;
        /// Where the bird is, in screen pixels (y grows downwards).
        public double PosX, PosY;
        double velX, velY;
        /// Where it is heading.
        double targetX, targetY;
        /// The cat that has the bird in its paws, if any.
        public CatPet Holder;
        /// When it picks the next place to go.
        double nextTurn;
        /// The display it is flying on.
        Rectangle screen;
        double clock;
        double nextSpawn = 18;
        double leaveAt;
        double lastTick = Now;
        double flap;
        bool fastFlap;
        /// Whether the bird is hanging on the spot rather than travelling.
        bool hovering;
        bool disposed;
        bool fullscreenHidden;

        /// Whether the bird is on screen at all.
        public bool IsOnScreen { get { return CurrentPhase != Phase.Away; } }
        /// The display the bird turns up on: the cats' one, so that they can see it.
        public Screen SpawnScreen;
        /// Whether the user wants birds.
        public bool IsEnabled { get { return isEnabled; } }
        bool isEnabled = true;
        /// Whether the bird is written down next to the exe.
        static readonly string StateFile = "bird.txt";
        /// Whether there is a cat around to watch the bird.
        public bool HasAudience = true;

        static double Now
        {
            get { return Stopwatch.GetTimestamp() / (double)Stopwatch.Frequency; }
        }

        public BirdToy()
        {
            timer.Tick += OnTick;
        }

        public void Start()
        {
            if (disposed) return;
            LoadState();
            EnsureSurface();
            timer.Start();
        }

        /// Turn the birds off, or on again.
        public void SetEnabled(bool value)
        {
            if (isEnabled == value) return;
            isEnabled = value;
            SaveState();
            if (isEnabled) nextSpawn = Math.Min(nextSpawn, clock + 6);
            else Hide();
        }

        void LoadState()
        {
            try
            {
                if (!File.Exists(StateFile)) return;
                isEnabled = File.ReadAllText(StateFile).Trim() != "0";
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        void SaveState()
        {
            try
            {
                File.WriteAllText(StateFile, isEnabled ? "1" : "0");
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        public void Dismiss()
        {
            if (disposed) return;
            disposed = true;
            timer.Stop();
            timer.Dispose();
            window.Hide();
            window.Dispose();
            if (paint != null) { paint.Dispose(); paint = null; }
            if (surface != null) { surface.Dispose(); surface = null; }
        }

        /// Get out of the way of a fullscreen app.
        public void SetFullscreenHidden(bool hidden)
        {
            if (fullscreenHidden == hidden) return;
            fullscreenHidden = hidden;
            if (hidden)
            {
                window.Hide();
            }
            else if (IsOnScreen)
            {
                window.Show();
                Layered.EnsureTopMost(window);
            }
        }

        /// Put a bird on screen right now, wherever the cursor is.
        public void Summon()
        {
            if (IsOnScreen) return;
            Spawn();
        }

        void EnsureSurface()
        {
            if (surface != null) return;
            surface = new Bitmap(SurfaceWidth, SurfaceHeight, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
            paint = Graphics.FromImage(surface);
            paint.SmoothingMode = SmoothingMode.AntiAlias;
        }

        // MARK the flight

        void OnTick(object sender, EventArgs e)
        {
            if (disposed) return;
            double now = Now;
            double dt = now - lastTick;
            lastTick = now;
            if (dt < 0.001) dt = 0.001;
            if (dt > 0.05) dt = 0.05;
            clock += dt;
            if (fullscreenHidden) return;

            switch (CurrentPhase)
            {
                case Phase.Away:
                    if (IsEnabled && HasAudience && clock >= nextSpawn) Spawn();
                    break;
                case Phase.Flying:
                    Fly(dt);
                    if (clock >= leaveAt) StartLeaving();
                    break;
                case Phase.Held:
                    break;
                case Phase.Leaving:
                    Fly(dt);
                    if (PosY < screen.Top - 70) Hide();
                    break;
            }

            // Nothing on screen: no drawing, no window moves.
            if (CurrentPhase == Phase.Away) return;

            // The wings beat: hard when it is held or hanging in the air, and
            // harder still when it is climbing.
            double effort = Math.Max(hovering ? 1 : 0, Math.Min(1, Math.Abs(velY) / Cruise));
            flap += dt * (fastFlap ? 26 : 12 + 10 * effort);
            Present();
        }

        /// Drop a bird in at any point of the display under the cursor.
        void Spawn()
        {
            if (fullscreenHidden) return;
            Point cursor = Cursor.Position;
            // The bird turns up where the cats are, so that they can see it.
            Screen target = SpawnScreen
                ?? Screen.AllScreens.FirstOrDefault(s => s.Bounds.Contains(cursor))
                ?? Screen.PrimaryScreen;
            screen = target == null ? new Rectangle(0, 0, 1440, 900) : target.Bounds;
            PosX = screen.Left + 50 + Rand() * Math.Max(1, screen.Width - 100);
            PosY = screen.Top + 40 + Rand() * Math.Max(1, screen.Height - 80);
            velX = Cruise;
            velY = 0;
            leaveAt = clock + StayMin + Rand() * (StayMax - StayMin);
            nextTurn = 0;
            CurrentPhase = Phase.Flying;
            fastFlap = false;
            if (!window.IsHandleCreated) window.Show();
            Layered.EnsureTopMost(window);
            Present();
        }

        readonly Random random = new Random();

        double Rand()
        {
            return random.NextDouble();
        }

        /// Choose the next place to fly to. The bird mostly keeps to the band
        /// the cats can jump for, but it does climb out of reach, and swoop low.
        void PickTarget()
        {
            double x = screen.Left + 40 + Rand() * Math.Max(1, screen.Width - 80);
            double floorY = CatPet.FloorAt(x);
            double nearFloor = floorY - 40;     // just above the floor
            double reachFloor = floorY - 120;   // the bottom of the band a cat can jump for
            double reachTop = floorY - 380;     // the top of that band
            double tooHigh = screen.Top + 40;   // out of reach
            double roll = Rand();
            double y;
            if (roll < 0.5) y = reachTop + Rand() * Math.Max(1, reachFloor - reachTop);
            else if (roll < 0.75) y = tooHigh + Rand() * Math.Max(1, reachTop - tooHigh);
            else y = reachFloor + Rand() * Math.Max(1, nearFloor - reachFloor);
            targetX = x;
            targetY = y;
            nextTurn = clock + 1.2 + Rand() * 1.4;
        }

        void Fly(double dt)
        {
            if (CurrentPhase == Phase.Flying && clock >= nextTurn) PickTarget();
            double dx = targetX - PosX;
            double dy = targetY - PosY;
            double d = Math.Sqrt(dx * dx + dy * dy);
            // Near the spot it picked, the bird slows down and hovers on the spot.
            hovering = d < 34;
            double speed = hovering ? Cruise * 0.22 : Cruise;
            if (d > 6)
            {
                double wantX = dx / d * speed;
                double wantY = dy / d * speed;
                double k = Math.Min(1, dt * Turn);
                velX += (wantX - velX) * k;
                velY += (wantY - velY) * k;
            }
            PosX += velX * dt;
            PosY += velY * dt;
            if (hovering)
            {
                // It bobs up and down while it hangs in the air.
                PosY -= Math.Sin(clock * 5.5) * 26 * dt;
            }
            KeepOnScreen();
        }

        /// Turn the bird back if it wanders off the display.
        void KeepOnScreen()
        {
            const double margin = 10;
            if (PosX < screen.Left + margin) { PosX = screen.Left + margin; velX = Math.Abs(velX); }
            else if (PosX > screen.Right - margin) { PosX = screen.Right - margin; velX = -Math.Abs(velX); }
            double floorY = CatPet.FloorAt(PosX) - margin;
            if (PosY > floorY) { PosY = floorY; velY = -Math.Abs(velY); }
            if (CurrentPhase == Phase.Flying && PosY < screen.Top + margin) { PosY = screen.Top + margin; velY = Math.Abs(velY); }
        }

        /// The bird's time is up: it flies off the top of the display.
        void StartLeaving()
        {
            CurrentPhase = Phase.Leaving;
            targetX = PosX;
            targetY = screen.Top - 150;
        }

        void Hide()
        {
            CurrentPhase = Phase.Away;
            // The bird is gone, so nobody is holding it: a stale holder would
            // stop any cat from ever catching a bird again.
            Holder = null;
            window.Hide();
            nextSpawn = clock + GapMin + Rand() * (GapMax - GapMin);
        }

        // MARK the cats

        /// A cat is coming: the bird shoots up and away, and is gone.
        public void Startle()
        {
            if (CurrentPhase != Phase.Flying) return;
            velY = Math.Min(velY, -260);
            StartLeaving();
        }

        /// A cat has caught it: it flutters in the cat's paws.
        public void Hold(CatPet cat, double x, double y)
        {
            Holder = cat;
            PosX = x;
            PosY = y;
            CurrentPhase = Phase.Held;
            fastFlap = true;
        }

        /// The cat lets it go: it flies off and is gone.
        public void Escape()
        {
            if (CurrentPhase != Phase.Held) return;
            Holder = null;
            fastFlap = false;
            velX = Rand() * 320 - 160;
            velY = -260;
            StartLeaving();
        }

        /// The cat has eaten it: it is gone for good.
        public void Devour()
        {
            Holder = null;
            Hide();
        }

        // MARK the window

        void Present()
        {
            if (surface == null || paint == null) return;
            paint.Clear(Color.Transparent);
            // The bird is drawn 44 points wide, and turned to face the way it flies.
            float beat = (float)Math.Sin(flap * Math.PI * 2);
            float s = Math.Min(surface.Width / 44f, surface.Height / 26f);
            GraphicsState state = paint.Save();
            paint.TranslateTransform(surface.Width / 2f, surface.Height / 2f);
            if (velX < 0) paint.ScaleTransform(-1, 1);
            // The bird tilts into its climb. GDI+ turns clockwise for a positive
            // angle and CoreGraphics counter-clockwise, so the sign is the other
            // way round from the Swift version (the same as the barrel roll).
            float bank = (float)Math.Max(-0.35, Math.Min(0.35, velY / Cruise * 0.3));
            if (bank != 0) paint.RotateTransform((float)(bank * 180.0 / Math.PI));
            // Windows draws downwards and CoreGraphics upwards, so the bird has
            // to be flipped over: otherwise it is drawn upside down.
            paint.ScaleTransform(1, -1);
            paint.ScaleTransform(s, s);

            using (SolidBrush body = new SolidBrush(Color.FromArgb(255, 79, 135, 181)))
            using (SolidBrush wing = new SolidBrush(Color.FromArgb(255, 46, 94, 138)))
            using (SolidBrush belly = new SolidBrush(Color.FromArgb(255, 207, 230, 242)))
            using (SolidBrush beak = new SolidBrush(Color.FromArgb(255, 232, 163, 61)))
            using (SolidBrush eye = new SolidBrush(Color.Black))
            {
                // The far wing, behind the body.
                DrawWing(wing, beat * 0.7f, -1, 3);
                // Body and belly.
                paint.FillEllipse(body, -14, -6, 22, 14);
                paint.FillEllipse(belly, -8, -6, 18, 7);
                // Tail.
                PointF[] tail = { new PointF(-12, 2), new PointF(-22, 7), new PointF(-12, -4) };
                paint.FillPolygon(wing, tail);
                // Head, beak and eye.
                paint.FillEllipse(body, 1, 0, 13, 13);
                PointF[] bill = { new PointF(13, 8), new PointF(21, 6), new PointF(13, 4) };
                paint.FillPolygon(beak, bill);
                paint.FillEllipse(eye, 9, 8, 2.2f, 2.2f);
                // The near wing, over the body.
                DrawWing(wing, beat, -1, 3);
            }
            paint.Restore(state);

            Premultiply(surface, ref pixels);
            if (!window.IsHandleCreated) return;
            Layered.Present(window, surface,
                (int)Math.Round(PosX - surface.Width / 2.0),
                (int)Math.Round(PosY - surface.Height / 2.0));
        }

        /// One wing, hinged at the shoulder.
        void DrawWing(Brush brush, float angle, float x, float y)
        {
            GraphicsState state = paint.Save();
            paint.TranslateTransform(x, y);
            paint.RotateTransform((float)(angle * 180.0 / Math.PI));
            paint.FillEllipse(brush, -11, -2.5f, 20, 5);
            paint.Restore(state);
        }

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
            finally { bitmap.UnlockBits(data); }
        }
    }

    sealed class CatPet
    {
        // MARK tuning
        const double WalkSpeed = 56;
        const double TrotSpeed = 125;
        const double RunSpeed = 310;
        const double StalkSpeed = 28;
        const double JumpHeight = 120;
        const double JumpDuration = 0.55;
        const double RollHeight = 90;
        const double RollDuration = 0.75;
        const double FadeDuration = 0.11;
        const double ChaseCooldown = 5;
        const double PounceSpeed = 360;
        /// Further apart than this the cats can't see each other, so they only follow.
        const double GreetRange = 520;
        // The ball game.
        /// How close the cat has to be before it dives for the ball.
        const double BallCatchRange = 58;
        /// How high above the floor the ball can be and still be caught.
        const double BallCatchHeight = 54;
        /// How long the dive lasts.
        const double DiveDuration = 0.68;
        /// When the ball reaches the cat's nose during the dive.
        const double DiveContact = 0.18;
        /// How long the cat takes to lift the ball up into its mouth.
        const double CarryLift = 0.35;
        /// How long the cat holds the ball before knocking it away.
        const double CarryHold = 0.95;
        /// How long the paw swipe takes.
        const double BatTime = 0.40;
        // The wild bird. The leaps are in screen pixels, not scaled with the
        // cat: a small cat jumps the same height as a big one, it just has
        // less to reach with.
        /// How close the bird has to be, sideways, before the cat leaps for it.
        const double BirdLeapRange = 200;
        /// The highest the cat can leap and still hope to reach the bird.
        const double BirdMaxLeap = 300;
        /// How near the bird has to come to the cat's paws to be caught.
        const double BirdCatchRadius = 46;
        /// How near the bird has to come before it shoots away from the cat.
        const double BirdStartleRange = 100;
        /// How long the cat takes to eat the bird.
        const double BirdEatTime = 1.9;
        /// How long the cat chases the bird before it gives up.
        const double BirdHuntTime = 6;
        const double BiteNeck = 0.55;
        const double BiteHead = 0.85;
        const double BiteRide = 0.3;
        const double BiteCrouch = 0.3;
        const double BiteMount = 0.56;
        const double BiteChomp = 1.45;
        const double BiteLeave = 0.6;
        const double BiteHop = 2;
        const int VK_LBUTTON = 0x01;
        const int VK_RBUTTON = 0x02;

        static readonly Random Rng = new Random();

        // MARK state
        readonly CatSheet sheet;
        readonly CatPersonality personality;
        /// Where this cat aims relative to the cursor (unscaled), so two cats don't stack.
        readonly double baseTargetOffset;
        double TargetOffset { get { return baseTargetOffset * scale; } }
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
        Bitmap lastDrawnCurrent;
        Bitmap lastDrawnPrevious;
        double lastDrawnFade = -1;
        bool lastDrawnFacingLeft;
        double lastDrawnRotation;
        double lastDrawnScale = -1;
        int lastWinX = int.MinValue;
        int lastWinTop = int.MinValue;
        int w = 1, h = 1;       // the scaled size of the biggest frame
        int surfaceH = 1;       // h + headroom for floating particles
        int baseW = 1, baseH = 1;   // its size as drawn on the sheet
        double scale = 1;
        bool disposed;

        // User-rhythm & desktop awareness settings
        public BowlStation Bowls;
        public LitterBoxStation LitterBox;
        public ScratchingPostStation ScratchingPost;
        public CatHouseStation CatHouse;
        public NeedsMonitor NeedsMonitor;
        /// The ball the user throws and the cats play with.
        public BallToy Ball;
        bool autoHideFullscreen;
        bool walkOnWindows = true;
        int breakMinutes = 25;
        public bool IsBreakGuide = true;

        // Utility AI internal needs (0..100)
        public double Energy = 80;
        public double Hunger = 25;
        public double Thirst = 20;
        public double Bladder = 18;
        public double Boredom = 35;
        public double Mood = 70;

        CatGoal goal = CatGoal.None;
        double goalUntil;
        double goalParticleIn;
        int litterStage;
        bool inHouse;
        double begCooldown;
        double litterBegCooldown;
        double scratchCooldown;
        double scratchPulseIn;
        double needBubbleCooldown = 8;
        double needsSaveIn = 30;
        double wakeEnergyTarget = 90;
        bool postWakeCheck;

        // Startup house emergence intro
        bool introActive;
        double introDelay;
        double introWalkTime;
        const double IntroWalkDuration = 1.05;
        double introDir = 1;
        byte windowOpacity = 255;
        byte lastWindowOpacity = 255;

        public bool AutoHideFullscreen
        {
            get { return autoHideFullscreen; }
            set
            {
                autoHideFullscreen = value;
                if (!value && isFullscreenHidden) SetFullscreenHidden(false);
            }
        }

        public bool WalkOnWindows
        {
            get { return walkOnWindows; }
            set
            {
                walkOnWindows = value;
                if (!value && IsPerched) HopDown();
            }
        }

        public int BreakMinutes
        {
            get { return breakMinutes; }
            set
            {
                breakMinutes = value;
                if (value == 0) activeWorkFor = 0;
            }
        }

        bool isFullscreenHidden;
        double desktopCheckIn;
        List<WindowLedge> visibleLedges = new List<WindowLedge>();
        WindowLedge perchLedge;
        double perchUntil;
        double perchCooldown = 12;
        bool hoppingSurface;
        double hopFromX;
        double hopToX;
        double hopFromY;
        double hopToY;
        double sleepTargetX;
        double activeWorkFor;
        bool breakNudgePlay;

        readonly List<Particle> particles = new List<Particle>();
        double zzzCooldown = 0.8;
        double heartCooldown = 0.2;
        bool hadParticles;

        // MARK the ball
        BallPlay ballPlay = BallPlay.None;
        /// Time spent in the current stage of the ball game.
        double ballT;
        /// Where the ball was, and where the cat was, when the dive started.
        double ballCatchFromX, ballCatchFromY;
        double ballCatchFromCatX;
        double ballCatchToX;
        /// Where the ball was picked up from, so it can be lifted into the mouth.
        double ballCarryFromX, ballCarryFromY;
        /// The cat will not go after the ball again until this time.
        double ballChaseAt;
        /// How many times this cat has fetched the ball since the user threw it.
        int ballCatches;
        // MARK the bird
        /// The wild bird, when there is one on screen.
        public BirdToy Bird;
        /// What the cat is doing with the bird.
        BirdPlay birdPlay = BirdPlay.None;
        /// Time spent in the current stage of the bird game.
        double birdT;
        /// When the cat stops watching the bird.
        double birdHuntUntil;
        /// The cat will not go after the bird again until this time.
        double birdCooldown;
        /// Told when the cat goes into (or out of) a fullscreen app.
        public Action<bool> OnFullscreenChange;

        bool IsPerched { get { return perchLedge != null; } }
        double SpeedScale { get { return 0.55 + 0.45 * scale; } }
        double MoodPlayBias
        {
            get
            {
                if (Mood < 45) return 0.35 + Math.Max(0, Mood - 25.0) / 20.0 * 0.45;
                if (Mood > 80) return 1.15 + Math.Min(20.0, Mood - 80.0) / 20.0 * 0.45;
                return 0.80 + (Mood - 45.0) / 35.0 * 0.35;
            }
        }
        double EffectiveAttentionChance { get { return Math.Min(0.92, Math.Max(0.10, (0.18 + 0.36 * personality.Affection) * MoodPlayBias)); } }
        double EffectivePettingSleep { get { return (7.5 - 3.5 * personality.Affection) * (1.12 - 0.22 * (Mood / 100.0)); } }

        public string StatusSummary
        {
            get
            {
                string name = sheet == CatSheet.Cocoa ? "Cocoa" : "Mango";
                return name + ": " + CurrentStateLabel + " - Energy " + ((int)Math.Round(Energy)) + "%";
            }
        }

        public string CurrentStateLabel
        {
            get
            {
                if (IsAway) return "Out roaming";
                switch (goal)
                {
                    case CatGoal.GoEat: return "Going to eat";
                    case CatGoal.Eating: return "Eating";
                    case CatGoal.BegFood: return "Wants food";
                    case CatGoal.GoDrink: return "Going to drink";
                    case CatGoal.Drinking: return "Drinking";
                    case CatGoal.BegWater: return "Wants water";
                    case CatGoal.GoLitter: return "Going to litter";
                    case CatGoal.UsingLitter: return "Using litter";
                    case CatGoal.BegLitter: return "Needs clean litter";
                    case CatGoal.GoScratch: return "Going to scratch";
                    case CatGoal.Scratching: return "Scratching";
                    case CatGoal.GoSleepInHouse: return "Going to house";
                    case CatGoal.SleepingInHouse: return "Napping in house";
                }
                if (action == Action.Sleep) return "Napping";
                if (petting) return "Purring";
                if (IsPerched) return "On window";
                if (ballPlay != BallPlay.None) return "Chasing the ball";
                if (social != Social.None) return "Playing together";
                if (action == Action.Play || action == Action.Zoom || action == Action.Chase) return "Playful";
                if (action == Action.Walk) return "Walking";
                if (action == Action.Trot) return "Trotting";
                if (action == Action.Run) return "Running";
                if (action == Action.Lounge) return "Lounging";
                if (action == Action.Sit) return Mood < 45 ? "Grumpy" : "Sitting";
                if (Mood >= 82) return "Happy";
                if (Mood < 45) return "Grumpy";
                return "Chilling";
            }
        }

        public CatNeedSnapshot NeedSnapshot
        {
            get
            {
                string name = sheet == CatSheet.Cocoa ? "Cocoa" : "Mango";
                return new CatNeedSnapshot(name, CurrentStateLabel, Energy, Hunger, Thirst, Bladder, Mood);
            }
        }

        Action action = Action.Idle;
        Clip clip = Clips.For(Action.Idle, CatSheet.Cocoa);
        double clipTime;
        int framePos;
        double fade = 1;
        bool facingLeft;
        enum MonitorCrossPhase { None, FadingOut, FadingIn }
        MonitorCrossPhase crossPhase = MonitorCrossPhase.None;
        double crossTime;
        double crossCooldown;
        double crossTargetX;
        double crossScreenMinX;
        double crossScreenMaxX;
        double? smoothedFloorY;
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
        double topMostIn = 0.5;
        double cooldown;
        double glanceCooldown;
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
        int lastMirrorStep = -1;
        /// In a game of chase, whether this cat is the one doing the chasing.
        bool isChaser;
        /// In a game of chase, when the next pounce is allowed.
        double pounceReadyAt;
        BiteStage biteStage = BiteStage.Off;
        double biteStart;
        double biteFromX;
        double biteToX;
        int biteFrame = -1;
        double biteKickAt;
        double biteKickEnd;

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
            this.personality = CatPersonality.For(sheet);
            this.baseTargetOffset = targetOffset;
            this.clip = Clips.For(Action.Idle, sheet);

            LoadNeeds();
            LoadFrames();

            tickTimer.Tick += Tick;
            reactTimer.Tick += (s, e) =>
            {
                reactTimer.Stop();
                // Still held: a stroke, which Stroke picks up from here.
                if (!disposed && !IsAway && !isFullscreenHidden && !pressing) React(reactAt);
            };
            wakeTimer.Tick += (s, e) => { wakeTimer.Stop(); ComeBack(); };
        }

        // MARK setup

        string NeedsFile
        {
            get { return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "needs_" + (sheet == CatSheet.Cocoa ? "a" : "b") + ".txt"); }
        }

        void LoadNeeds()
        {
            Energy = sheet == CatSheet.Cocoa ? 82 : 68;
            Hunger = 28;
            Thirst = 24;
            Bladder = 18;
            Boredom = 35;
            Mood = 70;
            try
            {
                if (!File.Exists(NeedsFile)) return;
                string[] parts = File.ReadAllText(NeedsFile).Split(',');
                double v;
                if (parts.Length >= 1 && double.TryParse(parts[0], NumberStyles.Float, CultureInfo.InvariantCulture, out v)) Energy = Math.Min(100, Math.Max(5, v));
                if (parts.Length >= 2 && double.TryParse(parts[1], NumberStyles.Float, CultureInfo.InvariantCulture, out v)) Hunger = Math.Min(100, Math.Max(0, v));
                if (parts.Length >= 3 && double.TryParse(parts[2], NumberStyles.Float, CultureInfo.InvariantCulture, out v)) Thirst = Math.Min(100, Math.Max(0, v));
                if (parts.Length >= 4 && double.TryParse(parts[3], NumberStyles.Float, CultureInfo.InvariantCulture, out v)) Boredom = Math.Min(100, Math.Max(0, v));
                if (parts.Length >= 5 && double.TryParse(parts[4], NumberStyles.Float, CultureInfo.InvariantCulture, out v)) Mood = Math.Min(100, Math.Max(25, v));
                if (parts.Length >= 6 && double.TryParse(parts[5], NumberStyles.Float, CultureInfo.InvariantCulture, out v)) Bladder = Math.Min(100, Math.Max(0, v));
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        public void SaveNeeds()
        {
            try
            {
                string data = string.Join(",", new[]
                {
                    Energy.ToString("0.##", CultureInfo.InvariantCulture),
                    Hunger.ToString("0.##", CultureInfo.InvariantCulture),
                    Thirst.ToString("0.##", CultureInfo.InvariantCulture),
                    Boredom.ToString("0.##", CultureInfo.InvariantCulture),
                    Mood.ToString("0.##", CultureInfo.InvariantCulture),
                    Bladder.ToString("0.##", CultureInfo.InvariantCulture)
                });
                File.WriteAllText(NeedsFile, data);
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        public void NotifyScratchPostClicked()
        {
            if (IsAway || isFullscreenHidden || disposed || action == Action.Sleep || petting || goal != CatGoal.None) return;
            if (Energy <= 28 || (Boredom <= 20 && Rng.NextDouble() >= 0.55)) return;
            pendingSleep = false;
            EndSocial();
            EndBallPlay();
            EndBirdPlay();
            scratchCooldown = 0;
            if (IsPerched) HopDown();
            goal = CatGoal.GoScratch;
            decisionIn = 0.5;
        }

        public void NotifyLitterCleaned()
        {
            if (IsAway || isFullscreenHidden || disposed) return;
            Mood = Math.Min(100, Mood + 4);
            litterBegCooldown = 0;
            if (Bladder > 42)
            {
                pendingSleep = false;
                EndSocial();
                EndBallPlay();
                EndBirdPlay();
                SpawnParticle(ParticleKind.Heart, "");
                if (IsPerched) HopDown();
                goal = CatGoal.GoLitter;
                decisionIn = 0.5;
            }
        }

        public void NotifyBowlRefilled(bool food, bool water)
        {
            if (IsAway || isFullscreenHidden || disposed) return;
            if (food && Hunger > 40)
            {
                Mood = Math.Min(100, Mood + 6);
                begCooldown = 0;
                pendingSleep = false;
                EndSocial();
                EndBallPlay();
                EndBirdPlay();
                SpawnParticle(ParticleKind.Heart, "");
                if (IsPerched) HopDown();
                goal = CatGoal.GoEat;
                decisionIn = 0.5;
            }
            else if (water && Thirst > 40)
            {
                Mood = Math.Min(100, Mood + 4);
                begCooldown = 0;
                pendingSleep = false;
                EndSocial();
                EndBallPlay();
                EndBirdPlay();
                SpawnParticle(ParticleKind.Heart, "");
                if (IsPerched) HopDown();
                goal = CatGoal.GoDrink;
                decisionIn = 0.5;
            }
        }

        void LoadFrames()
        {
            string dir = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Frames");
            string prefix = sheet == CatSheet.Cocoa ? "a_" : "b_";
            if (Directory.Exists(dir))
            {
                foreach (string path in Directory.GetFiles(dir, prefix + "*.png"))
                {
                    // "a_r3c2.png" -> "r3c2"
                    string name = Path.GetFileNameWithoutExtension(path);
                    frames[name.Substring(prefix.Length)] = new Bitmap(path);
                }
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

        /// Resize the cat (1 = as drawn on the sheet).
        public void SetScale(double value)
        {
            if (disposed) return;
            scale = value;
            w = Math.Max(1, (int)Math.Round(baseW * scale));
            h = Math.Max(1, (int)Math.Round(baseH * scale));
            int headroom = Math.Max(32, (int)Math.Round(52 * scale));
            surfaceH = h + headroom;

            if (paint != null) paint.Dispose();
            if (surface != null) surface.Dispose();
            surface = new Bitmap(w, surfaceH, PixelFormat.Format32bppArgb);
            paint = Graphics.FromImage(surface);
            // Pixel art stays crisp at full size; shrinking it needs smoothing.
            paint.InterpolationMode = scale < 1
                ? InterpolationMode.HighQualityBicubic
                : InterpolationMode.NearestNeighbor;

            lastDrawnScale = -1;
            UpdateSpan();
            if (hi >= lo) x = Math.Min(Math.Max(x, lo), hi);
            if (window.IsHandleCreated && window.Visible && !IsAway && !isFullscreenHidden) Place(true);
        }

        public Icon TrayIcon
        {
            get
            {
                Bitmap first;
                if (!frames.TryGetValue("r0c0", out first)) first = frames.Values.FirstOrDefault();
                if (first == null) return null;
                using (var icon = new Bitmap(32, 32, PixelFormat.Format32bppArgb))
                using (Graphics g = Graphics.FromImage(icon))
                {
                    g.Clear(Color.Transparent);
                    double s = Math.Min(32.0 / first.Width, 32.0 / first.Height);
                    int iw = (int)(first.Width * s), ih = (int)(first.Height * s);
                    g.DrawImage(first, (32 - iw) / 2, (32 - ih) / 2, iw, ih);
                    IntPtr hIcon = icon.GetHicon();
                    try
                    {
                        using (Icon temp = Icon.FromHandle(hIcon))
                        {
                            return (Icon)temp.Clone();
                        }
                    }
                    finally
                    {
                        DestroyIcon(hIcon);
                    }
                }
            }
        }

        public void Start()
        {
            Start(null, 0, 1);
        }

        public void Start(double? houseX, double delay, double walkDirection)
        {
            if (disposed) return;
            Point mouse = Cursor.Position;
            UpdateSpan();
            if (houseX.HasValue)
            {
                x = houseX.Value;
                introActive = true;
                introDelay = delay;
                introWalkTime = 0;
                introDir = walkDirection >= 0 ? 1 : -1;
                direction = introDir;
                facingLeft = introDir < 0;
                windowOpacity = 0;
            }
            else
            {
                Rectangle b = Screen.FromPoint(mouse).Bounds;
                x = (b.Left + b.Right) / 2.0 + TargetOffset * 2;
                windowOpacity = 255;
            }
            if (hi >= lo) x = Math.Min(Math.Max(x, lo), hi);
            crossPhase = MonitorCrossPhase.None;
            crossCooldown = 0;
            smoothedFloorY = FloorAt(x) - 2;
            lastMouse = mouse;

            window.Show();
            Layered.EnsureTopMost(window);
            lastTick = Now;
            Place(true);
            tickTimer.Start();
        }

        /// Take the cat off the screen for good (used when switching cats).
        public void Dismiss()
        {
            if (disposed) return;
            if (inHouse)
            {
                inHouse = false;
                if (CatHouse != null && (Partner == null || !Partner.inHouse)) CatHouse.SetOccupied(false);
            }
            SaveNeeds();
            EndBallPlay();
            EndBirdPlay();
            disposed = true;
            Partner = null;
            OnAwayChange = null;
            tickTimer.Stop();
            reactTimer.Stop();
            wakeTimer.Stop();
            tickTimer.Dispose();
            reactTimer.Dispose();
            wakeTimer.Dispose();
            if (!window.IsDisposed) window.Close();
            window.Dispose();
            if (paint != null) { paint.Dispose(); paint = null; }
            if (surface != null) { surface.Dispose(); surface = null; }
            foreach (Bitmap bmp in frames.Values)
            {
                if (bmp != null) bmp.Dispose();
            }
            frames.Clear();
            previous = null;
            lastDrawnCurrent = null;
            lastDrawnPrevious = null;
        }

        // MARK going away

        /// Double click: the cat slips off for 15 to 45 minutes.
        public void Vanish()
        {
            if (IsAway || disposed) return;
            if (inHouse)
            {
                inHouse = false;
                if (CatHouse != null && (Partner == null || !Partner.inHouse)) CatHouse.SetOccupied(false);
            }
            IsAway = true;
            isFullscreenHidden = false;
            social = Social.None;
            biteStage = BiteStage.Off;
            biteKickAt = 0;
            goal = CatGoal.None;
            EndBallPlay();
            EndBirdPlay();
            pendingSleep = false;
            SaveNeeds();
            perchLedge = null;
            hoppingSurface = false;
            pressing = false;
            petting = false;
            pettedFor = 0;
            lastLeft = false;
            lastRight = false;
            particles.Clear();
            CatRect = Rectangle.Empty;
            double away = 15 * 60 + Rng.NextDouble() * 30 * 60;
            AwayUntil = DateTime.Now.AddSeconds(away);
            reactTimer.Stop();
            tickTimer.Stop();
            window.Hide();
            if (OnAwayChange != null) OnAwayChange();

            wakeTimer.Interval = Math.Max(1000, (int)(away * 1000));
            wakeTimer.Start();
        }

        /// Bring the cat back early.
        public void CallBack()
        {
            if (!IsAway || disposed) return;
            wakeTimer.Stop();
            ComeBack();
        }

        void ComeBack()
        {
            if (!IsAway || disposed) return;
            IsAway = false;
            isFullscreenHidden = false;
            introActive = false;
            crossPhase = MonitorCrossPhase.None;
            crossCooldown = 0;
            smoothedFloorY = FloorAt(x) - 2;
            windowOpacity = 255;
            AwayUntil = null;
            pendingSleep = false;
            perchLedge = null;
            hoppingSurface = false;
            pressing = false;
            petting = false;
            pettedFor = 0;
            mouseStillFor = 0;
            desktopCheckIn = 0;
            lastMouse = Cursor.Position;
            lastLeft = Down(VK_LBUTTON);
            lastRight = Down(VK_RBUTTON);
            SetAction(Action.Stretch);
            UpdateSpan();
            if (window.IsHandleCreated) Place(true);
            window.Show();
            Layered.EnsureTopMost(window);
            lastTick = Now;
            tickTimer.Start();
            if (OnAwayChange != null) OnAwayChange();
        }

        void SetFullscreenHidden(bool hidden)
        {
            if (isFullscreenHidden == hidden) return;
            isFullscreenHidden = hidden;
            if (OnFullscreenChange != null) OnFullscreenChange(hidden);
            if (hidden)
            {
                pressing = false;
                petting = false;
                pettedFor = 0;
                perchLedge = null;
                hoppingSurface = false;
                crossPhase = MonitorCrossPhase.None;
                particles.Clear();
                CatRect = Rectangle.Empty;
                window.Hide();
            }
            else if (!IsAway && !disposed)
            {
                UpdateSpan();
                if (!inHouse)
                {
                    if (window.IsHandleCreated) Place(true);
                    window.Show();
                    Layered.EnsureTopMost(window);
                }
            }
        }

        void PollDesktopState()
        {
            bool detectedFullscreen;
            List<WindowLedge> detectedLedges;
            DesktopProbe.Inspect(w, h, out detectedFullscreen, out detectedLedges);

            if (autoHideFullscreen)
            {
                SetFullscreenHidden(detectedFullscreen);
                if (IsBreakGuide && Bowls != null) Bowls.SetFullscreenHidden(detectedFullscreen);
                if (IsBreakGuide && LitterBox != null) LitterBox.SetFullscreenHidden(detectedFullscreen);
                if (IsBreakGuide && ScratchingPost != null) ScratchingPost.SetFullscreenHidden(detectedFullscreen);
                if (IsBreakGuide && CatHouse != null) CatHouse.SetFullscreenHidden(detectedFullscreen);
                if (IsBreakGuide && NeedsMonitor != null) NeedsMonitor.SetFullscreenHidden(detectedFullscreen);
            }
            else if (isFullscreenHidden)
            {
                SetFullscreenHidden(false);
                if (IsBreakGuide && Bowls != null) Bowls.SetFullscreenHidden(false);
                if (IsBreakGuide && LitterBox != null) LitterBox.SetFullscreenHidden(false);
                if (IsBreakGuide && ScratchingPost != null) ScratchingPost.SetFullscreenHidden(false);
                if (IsBreakGuide && CatHouse != null) CatHouse.SetFullscreenHidden(false);
                if (IsBreakGuide && NeedsMonitor != null) NeedsMonitor.SetFullscreenHidden(false);
            }

            visibleLedges = detectedFullscreen ? new List<WindowLedge>() : detectedLedges;

            if (perchLedge != null)
            {
                if (!walkOnWindows || detectedFullscreen)
                {
                    HopDown();
                }
                else
                {
                    WindowLedge updated = visibleLedges.FirstOrDefault(l => l.Handle == perchLedge.Handle);
                    if (updated != null)
                    {
                        perchLedge = updated;
                        UpdateSpan();
                        if (hi >= lo) x = Math.Min(Math.Max(x, lo), hi);
                    }
                    else
                    {
                        HopDown();
                    }
                }
            }
        }

        public void WakeFromHouse()
        {
            if (inHouse && !disposed && !IsAway)
            {
                ExitHouse(false);
            }
        }

        void ExitHouse(bool withWakeCheck)
        {
            if (!inHouse) return;
            inHouse = false;
            goal = CatGoal.None;
            if (CatHouse != null && (Partner == null || !Partner.inHouse)) CatHouse.SetOccupied(false);
            if (CatHouse != null) x = CatHouse.DoorwayX;
            double sLo, sHi;
            CurrentScreenSpan(x, out sLo, out sHi);
            x = Math.Min(Math.Max(x, sLo), sHi);
            direction = Rng.Next(2) == 0 ? 1 : -1;
            facingLeft = direction < 0;
            smoothedFloorY = FloorAt(x) - 2;
            windowOpacity = 255;
            postWakeCheck = withWakeCheck;
            SetAction(Action.Stretch);
            decisionIn = 2.0;
            UpdateSpan();
            if (!IsAway && !isFullscreenHidden && !disposed)
            {
                window.Show();
                Layered.EnsureTopMost(window);
                Place(true);
            }
        }

        double PickSleepSpot()
        {
            double sLo, sHi;
            CurrentScreenSpan(x, out sLo, out sHi);
            double candidate = sHi - 16;
            CatPet other = Partner;
            if (other != null && !other.IsAway && !other.inHouse && !other.IsPerched
                && (other.action == Action.Sleep || other.pendingSleep))
            {
                double otherSpot = other.pendingSleep ? other.sleepTargetX : other.x;
                double minGap = Math.Max(135.0 * scale, w * 0.75);
                if (Math.Abs(candidate - otherSpot) < minGap)
                {
                    double leftSpot = otherSpot - minGap;
                    double rightSpot = otherSpot + minGap;
                    if (leftSpot >= sLo + 16) candidate = leftSpot;
                    else if (rightSpot <= sHi - 16) candidate = rightSpot;
                    else candidate = sLo + 16;
                }
            }
            return Math.Min(Math.Max(candidate, sLo), sHi);
        }

        double CurrentSurfaceY
        {
            get { return perchLedge != null ? perchLedge.TopY : (smoothedFloorY.HasValue ? smoothedFloorY.Value : FloorAt(x) - 2); }
        }

        void HopUp(WindowLedge ledge)
        {
            double startY = CurrentSurfaceY;
            perchLedge = ledge;
            perchUntil = clock + 16 + Rng.NextDouble() * 18;
            UpdateSpan();
            double targetX = Math.Min(Math.Max(x, lo), hi);
            hopFromX = x;
            hopToX = targetX;
            hopFromY = startY;
            hopToY = ledge.TopY;
            hoppingSurface = true;
            pendingSleep = false;
            EndSocial();
            SetAction(Action.Jump);
            jumpHeight = 70;
            jumpDuration = 0.55;
            facingLeft = targetX < x;
        }

        void HopDown()
        {
            if (perchLedge == null) return;
            double startY = perchLedge.TopY;
            perchLedge = null;
            perchCooldown = clock + 14 + Rng.NextDouble() * 14;
            UpdateSpan();
            hopFromX = x;
            hopToX = x;
            hopFromY = startY;
            hopToY = FloorAt(x) - 2;
            hoppingSurface = true;
            SetAction(Action.Jump);
            jumpHeight = 55;
            jumpDuration = 0.5;
        }

        static Screen ScreenAt(double x)
        {
            Screen[] screens = Screen.AllScreens;
            Screen match = screens.FirstOrDefault(s => x >= s.Bounds.Left && x <= s.Bounds.Right);
            if (match != null) return match;
            return screens.OrderBy(s => Math.Abs((s.Bounds.Left + s.Bounds.Right) / 2.0 - x)).FirstOrDefault();
        }

        void CurrentScreenSpan(double posX, out double sLo, out double sHi)
        {
            double half = w / 2.0;
            Screen s = ScreenAt(posX);
            Rectangle r = s != null ? s.Bounds : SystemInformation.VirtualScreen;
            sLo = Math.Min(r.Left + half, r.Right - half);
            sHi = Math.Max(r.Left + half, r.Right - half);
        }

        void TriggerBreakReminder(Point mouse)
        {
            EndSocial();
            EndBallPlay();
            EndBirdPlay();
            pendingSleep = false;
            facingLeft = mouse.X < x;
            breakNudgePlay = true;
            SetAction(Action.Stretch);
            SpawnParticle(ParticleKind.BreakHint, "\u00bfpausa?");
            SpawnParticle(ParticleKind.Heart, "");
        }

        void SpawnParticle(ParticleKind kind, string label)
        {
            double headOffsetX = (facingLeft ? -1 : 1) * Math.Min(w * 0.16, 18 * scale);
            double startX = w / 2.0 + headOffsetX + (Rng.NextDouble() * 12 - 6);
            double startY;
            double vx = 0;
            double vy = 0;
            double lifetime;
            float pSize;
            string text;

            if (kind == ParticleKind.Zzz)
            {
                startY = surfaceH - h * 0.62;
                lifetime = 2.0;
                pSize = (float)Math.Max(10, 14 * scale);
                text = Rng.Next(2) == 0 ? "z" : "Z";
            }
            else if (kind == ParticleKind.Heart)
            {
                startY = surfaceH - h * 0.78;
                lifetime = 1.5;
                pSize = (float)Math.Max(9, 13 * scale);
                text = "";
            }
            else if (kind == ParticleKind.Crumb)
            {
                double dir = facingLeft ? -1 : 1;
                startX = w / 2.0 + dir * w * 0.24 + (Rng.NextDouble() * 8 - 4);
                startY = surfaceH - h * 0.22;
                vx = dir * (14 + Rng.NextDouble() * 24) + (Rng.NextDouble() * 16 - 8);
                vy = -(38 + Rng.NextDouble() * 30);
                lifetime = 0.55;
                pSize = (float)Math.Max(3.5, 4.5 * scale);
                text = "";
            }
            else if (kind == ParticleKind.Splash)
            {
                double dir = facingLeft ? -1 : 1;
                startX = w / 2.0 + dir * w * 0.24 + (Rng.NextDouble() * 8 - 4);
                startY = surfaceH - h * 0.20;
                vx = dir * (10 + Rng.NextDouble() * 20) + (Rng.NextDouble() * 20 - 10);
                vy = -(48 + Rng.NextDouble() * 34);
                lifetime = 0.50;
                pSize = (float)Math.Max(3.5, 4.5 * scale);
                text = "";
            }
            else if (kind == ParticleKind.Sand)
            {
                double dir = facingLeft ? -1 : 1;
                startX = w / 2.0 + dir * w * 0.18 + (Rng.NextDouble() * 14 - 7);
                startY = surfaceH - h * 0.16;
                vx = -dir * (20 + Rng.NextDouble() * 34) + (Rng.NextDouble() * 18 - 9);
                vy = -(52 + Rng.NextDouble() * 38);
                lifetime = 0.60;
                pSize = (float)Math.Max(3.0, 4.0 * scale);
                text = "";
            }
            else if (kind == ParticleKind.Feather)
            {
                startY = surfaceH - h * 0.72 + (Rng.NextDouble() * 16 - 8);
                lifetime = 1.8;
                pSize = (float)Math.Max(4, 8 * scale);
                text = "";
            }
            else if (kind == ParticleKind.BreakHint)
            {
                startY = surfaceH - h * 0.92;
                lifetime = 3.8;
                pSize = (float)Math.Max(10, 11 * scale);
                text = string.IsNullOrEmpty(label) ? "\u00bfpausa?" : label;
            }
            else
            {
                startY = surfaceH - h * 0.92;
                lifetime = 3.2;
                pSize = (float)Math.Max(10, 11 * scale);
                text = label;
            }

            particles.Add(new Particle(kind, startX, startY, vx, vy, Rng.NextDouble() * Math.PI * 2, lifetime, pSize, text));
            if (particles.Count > 14) particles.RemoveRange(0, particles.Count - 14);
        }

        void UpdateParticles(double dt)
        {
            if (action == Action.Sleep && !inHouse)
            {
                zzzCooldown -= dt;
                if (zzzCooldown <= 0)
                {
                    zzzCooldown = 1.2 + Rng.NextDouble() * 0.6;
                    SpawnParticle(ParticleKind.Zzz, "");
                }
            }
            else
            {
                zzzCooldown = 0.6;
            }

            if (petting)
            {
                heartCooldown -= dt;
                if (heartCooldown <= 0)
                {
                    heartCooldown = Math.Max(0.35, 0.75 - 0.35 * personality.Affection);
                    SpawnParticle(ParticleKind.Heart, "");
                }
            }
            else
            {
                heartCooldown = 0.25;
            }

            for (int i = particles.Count - 1; i >= 0; i--)
            {
                Particle p = particles[i];
                p.Age += dt;
                if (p.Age >= p.Lifetime)
                {
                    particles.RemoveAt(i);
                    continue;
                }
                if (p.Kind == ParticleKind.Feather)
                {
                    // A feather falls slowly, turning over as it goes.
                    double u = p.Age / p.Lifetime;
                    p.Y += 34 * dt * (1 - 0.5 * u);
                    p.X += Math.Sin(p.Age * 4.0 + p.DriftPhase) * 22 * dt;
                }
                else if (p.Kind == ParticleKind.Crumb || p.Kind == ParticleKind.Splash || p.Kind == ParticleKind.Sand)
                {
                    p.X += p.Vx * dt;
                    p.Y += p.Vy * dt;
                    p.Vy += 190 * dt;
                }
                else
                {
                    bool isPill = p.Kind != ParticleKind.Heart && p.Kind != ParticleKind.Zzz;
                    double rise = isPill ? 11 : 22;
                    p.Y -= rise * dt;
                    if (!isPill)
                    {
                        p.X += Math.Sin(p.Age * 3.5 + p.DriftPhase) * 14 * dt;
                    }
                }
            }
        }

        /// The bottom edge of the screen the cat is standing on. Displays can
        /// sit at different heights, so the floor is looked up per position
        /// rather than taken from the union.
        public static int FloorAt(double x)
        {
            Screen[] screens = Screen.AllScreens;
            Screen lowest = screens
                .Where(s => x >= s.Bounds.Left && x <= s.Bounds.Right)
                .OrderByDescending(s => s.Bounds.Bottom)
                .FirstOrDefault();
            if (lowest != null) return lowest.Bounds.Bottom;
            Screen nearest = screens
                .OrderBy(s => Math.Abs((s.Bounds.Left + s.Bounds.Right) / 2.0 - x))
                .FirstOrDefault();
            return nearest == null ? 0 : nearest.Bounds.Bottom;
        }

        /// The stretch the cat can walk on: either the active window's top edge
        /// when perched, or the whole desktop minus half a cat at each end.
        void UpdateSpan()
        {
            double half = w / 2.0;
            if (perchLedge != null)
            {
                lo = Math.Min(perchLedge.MinX + half, perchLedge.MaxX - half);
                hi = Math.Max(perchLedge.MinX + half, perchLedge.MaxX - half);
                return;
            }
            Rectangle v = SystemInformation.VirtualScreen;
            lo = Math.Min(v.Left + half, v.Right - half);
            hi = Math.Max(v.Left + half, v.Right - half);
        }

        double lo, hi;

        // MARK frame

        void Tick(object sender, EventArgs e)
        {
            if (disposed) return;
            double dt = Now - lastTick;
            lastTick = Now;
            if (dt < 0.001) return;   // two timer ticks back to back
            if (dt > 0.1) dt = 0.1;   // the machine was busy: don't teleport

            clock += dt;
            desktopCheckIn -= dt;
            if (desktopCheckIn <= 0)
            {
                desktopCheckIn = 0.4;
                PollDesktopState();
            }
            if (isFullscreenHidden) return;

            Point mouse = Cursor.Position;
            double moved = Dist(mouse, lastMouse);
            lastMouse = mouse;
            mouseStillFor = moved > 1.5 ? 0 : mouseStillFor + dt;
            cooldown = Math.Max(0, cooldown - dt);
            glanceCooldown = Math.Max(0, glanceCooldown - dt);
            crossCooldown = Math.Max(0, crossCooldown - dt);

            // Pomodoro / gentle break nudge after continuous active work.
            if (IsBreakGuide && breakMinutes > 0)
            {
                if (mouseStillFor < 45)
                {
                    activeWorkFor += dt;
                    if (activeWorkFor >= breakMinutes * 60.0)
                    {
                        activeWorkFor = 0;
                        TriggerBreakReminder(mouse);
                    }
                }
                else if (mouseStillFor >= 180)
                {
                    activeWorkFor = 0;
                }
            }

            // Handle startup emergence from the cozy cat house.
            if (introActive)
            {
                if (introDelay > 0)
                {
                    introDelay -= dt;
                    windowOpacity = 0;
                    return;
                }
                introWalkTime += dt;
                double fadeIn = Math.Min(1.0, introWalkTime / 0.35);
                windowOpacity = (byte)Math.Min(255, Math.Max(0, (int)Math.Round(fadeIn * 255)));
                direction = introDir;
                facingLeft = introDir < 0;
                SetAction(Action.Walk);
                UpdateSpan();
                AdvanceClip(dt);
                Move(dt, mouse);
                UpdateParticles(dt);
                Place(false);
                if (introWalkTime >= IntroWalkDuration)
                {
                    introActive = false;
                    windowOpacity = 255;
                    SpawnParticle(ParticleKind.Heart, "");
                    SetAction(Action.Stretch);
                    decisionIn = 2.5;
                }
                return;
            }

            // Evolve internal needs (dynamic pace) for Utility AI.
            UpdateNeeds(dt);
            if (inHouse)
            {
                if (goal != CatGoal.None) GoalStep(dt, mouse);
                return;
            }
            UpdateNeedBubbles(dt);

            // A darting cursor nearby occasionally catches an awake, bored cat's eye.
            if (moved / dt > 450) dartUntil = clock + 1.2;

            UpdateSpan();
            ReadClicks(mouse);
            if (IsAway) return;

            Stroke(mouse, dt);
            AdvanceClip(dt);
            Move(dt, mouse);
            if (goal != CatGoal.None) GoalStep(dt, mouse);

            // Only react to the cursor occasionally when awake, nearby, energetic, and bored.
            // Never wake a sleeping cat just for moving the mouse, don't break a bite
            // mid-mount, and don't pull the cat off the ball or the bird it is after.
            if (cooldown == 0 && goal == CatGoal.None && social != Social.Bite && !pendingSleep && !petting && !hoppingSurface
                && action != Action.Sleep && ballPlay == BallPlay.None && birdPlay == BirdPlay.None && clock < dartUntil)
            {
                double distToCursor = Math.Abs(mouse.X - x);
                if (distToCursor < 420 && Math.Abs(AimX(mouse) - x) > 95 && Energy > 30 && Boredom > 20)
                {
                    switch (action)
                    {
                        case Action.Idle:
                        case Action.Walk:
                        case Action.Run:
                        case Action.Trot:
                        case Action.Sit:
                        case Action.Play:
                        case Action.Stalk:
                        case Action.Zoom:
                            cooldown = 10 + Rng.NextDouble() * 8;
                            double chance = (0.08 + 0.24 * personality.Curiosity * (Boredom / 100.0)) * MoodPlayBias;
                            if (Rng.NextDouble() < chance)
                            {
                                if (IsPerched) HopDown();
                                else SetAction(Action.Chase);
                            }
                            break;
                    }
                }
            }
            Decide(dt, mouse);
            SocialStep(dt);
            BallStep(dt);
            BirdStep(dt);
            StepMonitorCross(dt);
            UpdateParticles(dt);
            topMostIn -= dt;
            if (topMostIn <= 0)
            {
                topMostIn = 0.5;
                Layered.EnsureTopMost(window);
            }
            Place(false);
        }

        double CircadianEnergyBias
        {
            get
            {
                int hour = DateTime.Now.Hour;
                if ((hour >= 7 && hour <= 10) || (hour >= 17 && hour <= 22)) return 0.20;
                if ((hour >= 13 && hour <= 16) || hour >= 23 || hour < 6) return -0.25;
                return 0.0;
            }
        }

        void UpdateNeeds(double dt)
        {
            switch (action)
            {
                case Action.Sleep:
                    Energy = Math.Min(100, Energy + (inHouse ? 0.83 : 0.65) * dt);
                    Hunger = Math.Min(100, Hunger + 0.015 * dt);
                    Thirst = Math.Min(100, Thirst + 0.018 * dt);
                    Boredom = Math.Max(0, Boredom - 0.30 * dt);
                    break;
                case Action.Lounge:
                    Energy = Math.Min(100, Energy + 0.16 * dt);
                    Hunger = Math.Min(100, Hunger + 0.028 * dt);
                    Thirst = Math.Min(100, Thirst + 0.034 * dt);
                    Boredom = Math.Min(100, Boredom + (petting ? -2.5 : 0.22) * dt);
                    break;
                case Action.Run:
                case Action.Chase:
                case Action.Zoom:
                case Action.Jump:
                case Action.Roll:
                case Action.Pounce:
                    Energy = Math.Max(0, Energy - 1.10 * dt);
                    Hunger = Math.Min(100, Hunger + 0.068 * dt);
                    Thirst = Math.Min(100, Thirst + 0.082 * dt);
                    Boredom = Math.Max(0, Boredom - 3.0 * dt);
                    break;
                case Action.Walk:
                case Action.Trot:
                case Action.Stalk:
                    Energy = Math.Max(0, Energy - 0.45 * dt);
                    Hunger = Math.Min(100, Hunger + 0.050 * dt);
                    Thirst = Math.Min(100, Thirst + 0.060 * dt);
                    Boredom = Math.Min(100, Boredom + 0.12 * dt);
                    break;
                case Action.Play:
                    Energy = Math.Max(0, Energy - 0.65 * dt);
                    Hunger = Math.Min(100, Hunger + 0.055 * dt);
                    Thirst = Math.Min(100, Thirst + 0.065 * dt);
                    Boredom = Math.Max(0, Boredom - 2.6 * dt);
                    break;
                default:
                    Energy = Math.Max(0, Energy - 0.08 * dt);
                    Hunger = Math.Min(100, Hunger + 0.042 * dt);
                    Thirst = Math.Min(100, Thirst + 0.050 * dt);
                    Boredom = Math.Min(100, Boredom + (petting ? -2.5 : 0.55) * dt);
                    break;
            }
            if (petting || IsPerched || social != Social.None || ballPlay != BallPlay.None || birdPlay != BirdPlay.None) Boredom = Math.Max(0, Boredom - 2.2 * dt);
            if (petting)
            {
                Mood = Math.Min(100, Mood + 1.6 * dt);
            }
            else if (social != Social.None && Mood < 92)
            {
                Mood = Math.Min(92, Mood + 0.18 * dt);
            }
            else
            {
                bool dirtyLitter = LitterBox != null && LitterBox.IsVisible && LitterBox.Uses >= 3 && Bladder >= 60;
                bool neglected = Hunger >= 78 || Thirst >= 78 || dirtyLitter || Boredom >= 85;
                if (neglected) Mood = Math.Max(25, Mood - 0.035 * dt);
                else if (Mood > 72 && action != Action.Sleep) Mood = Math.Max(72, Mood - 0.008 * dt);
            }
            Bladder = Math.Min(100, Bladder + (action == Action.Sleep ? 0.012 : 0.028) * dt);

            needsSaveIn -= dt;
            if (needsSaveIn <= 0)
            {
                needsSaveIn = 30;
                SaveNeeds();
            }
        }

        void UpdateNeedBubbles(double dt)
        {
            needBubbleCooldown = Math.Max(0, needBubbleCooldown - dt);
            if (needBubbleCooldown > 0) return;
            if (IsAway || isFullscreenHidden || introActive || inHouse || petting || action == Action.Sleep) return;
            if (goal != CatGoal.None && goal != CatGoal.BegFood && goal != CatGoal.BegWater && goal != CatGoal.BegLitter) return;
            for (int i = 0; i < particles.Count; i++)
            {
                if (particles[i].Kind != ParticleKind.Heart && particles[i].Kind != ParticleKind.Zzz) return;
            }

            bool dirtyLitter = LitterBox != null && LitterBox.IsVisible && LitterBox.Uses >= 3;
            bool foodEmpty = Bowls != null && Bowls.IsVisible && Bowls.FoodLevel <= 0.04;
            bool waterEmpty = Bowls != null && Bowls.IsVisible && Bowls.WaterLevel <= 0.04;

            ParticleKind? chosenKind = null;
            string chosenLabel = null;
            double bestScore = -1;

            if (dirtyLitter && Bladder >= 48 && Bladder + 18 > bestScore)
            {
                bestScore = Bladder + 18; chosenKind = ParticleKind.NeedLitter; chosenLabel = "\u00bflimpias?";
            }
            if (Hunger >= 60 && Hunger + (foodEmpty ? 12 : 0) > bestScore)
            {
                bestScore = Hunger + (foodEmpty ? 12 : 0); chosenKind = ParticleKind.NeedFood; chosenLabel = foodEmpty ? "\u00a1comida!" : "hambre";
            }
            if (Thirst >= 60 && Thirst + (waterEmpty ? 12 : 0) > bestScore)
            {
                bestScore = Thirst + (waterEmpty ? 12 : 0); chosenKind = ParticleKind.NeedWater; chosenLabel = waterEmpty ? "\u00a1agua!" : "sed";
            }
            if (!dirtyLitter && LitterBox != null && LitterBox.IsVisible && Bladder >= 68 && Bladder > bestScore)
            {
                bestScore = Bladder; chosenKind = ParticleKind.NeedLitter; chosenLabel = "arenero";
            }

            if (chosenKind.HasValue)
            {
                SpawnParticle(chosenKind.Value, chosenLabel);
                needBubbleCooldown = 14.0 + Rng.NextDouble() * 8.0;
            }
            else
            {
                needBubbleCooldown = 4.0;
            }
        }

        void GoalStep(double dt, Point mouse)
        {
            if (hoppingSurface) return;

            if (goal == CatGoal.GoSleepInHouse || goal == CatGoal.SleepingInHouse)
            {
                if (CatHouse == null || !CatHouse.IsVisible)
                {
                    if (inHouse) ExitHouse(false);
                    else goal = CatGoal.None;
                    return;
                }
                if (goal == CatGoal.GoSleepInHouse)
                {
                    double hLo, hHi;
                    CurrentScreenSpan(CatHouse.DoorwayX, out hLo, out hHi);
                    double targetX = Math.Min(Math.Max(CatHouse.DoorwayX, hLo), hHi);
                    double dx = targetX - x;
                    if (Math.Abs(dx) > 18)
                    {
                        direction = dx < 0 ? -1 : 1;
                        facingLeft = direction < 0;
                        bool fast = Math.Abs(dx) > 280 && Energy > 20;
                        SetAction(fast ? Action.Trot : Action.Walk);
                        Step(direction * (fast ? TrotSpeed : WalkSpeed) * SpeedScale * dt);
                    }
                    else
                    {
                        inHouse = true;
                        goal = CatGoal.SleepingInHouse;
                        pendingSleep = false;
                        wakeEnergyTarget = Math.Min(98, 88.0 + 10.0 * personality.Laziness + (Rng.NextDouble() * 8 - 3));
                        SetAction(Action.Sleep);
                        particles.Clear();
                        CatRect = Rectangle.Empty;
                        window.Hide();
                        CatHouse.SetOccupied(true);
                    }
                }
                else
                {
                    if (Energy >= wakeEnergyTarget)
                    {
                        ExitHouse(true);
                    }
                }
                return;
            }

            if (goal == CatGoal.GoScratch || goal == CatGoal.Scratching)
            {
                if (ScratchingPost == null || !ScratchingPost.IsVisible)
                {
                    goal = CatGoal.None;
                    return;
                }
                if (goal == CatGoal.GoScratch)
                {
                    double pLo, pHi;
                    CurrentScreenSpan(ScratchingPost.PostRect.Left + ScratchingPost.PostRect.Width / 2.0, out pLo, out pHi);
                    double targetX = Math.Min(Math.Max(ScratchingPost.ScratchX, pLo), pHi);
                    double dx = targetX - x;
                    if (Math.Abs(dx) > 18)
                    {
                        direction = dx < 0 ? -1 : 1;
                        facingLeft = direction < 0;
                        bool fast = Math.Abs(dx) > 260 && Energy > 35;
                        SetAction(fast ? Action.Trot : Action.Walk);
                        Step(direction * (fast ? TrotSpeed : WalkSpeed) * SpeedScale * dt);
                    }
                    else
                    {
                        facingLeft = false;
                        goal = CatGoal.Scratching;
                        goalUntil = clock + 4.5;
                        scratchPulseIn = 0;
                        SetAction(Action.Play);
                        ScratchingPost.Jiggle(true);
                        SpawnParticle(ParticleKind.BreakHint, "\u00a1shhhk!");
                    }
                }
                else
                {
                    facingLeft = false;
                    scratchPulseIn -= dt;
                    if (scratchPulseIn <= 0)
                    {
                        scratchPulseIn = 0.65;
                        ScratchingPost.Jiggle(true);
                    }
                    if (clock >= goalUntil)
                    {
                        Boredom = Math.Max(0, Boredom - 55);
                        Mood = Math.Min(100, Mood + 8);
                        scratchCooldown = clock + 45;
                        SpawnParticle(ParticleKind.Heart, "");
                        SaveNeeds();
                        goal = CatGoal.None;
                        SetAction(Action.Stretch);
                        decisionIn = 3.0;
                    }
                }
                return;
            }

            if (goal == CatGoal.GoLitter || goal == CatGoal.UsingLitter || goal == CatGoal.BegLitter)
            {
                if (LitterBox == null || !LitterBox.IsVisible)
                {
                    goal = CatGoal.None;
                    return;
                }
                switch (goal)
                {
                    case CatGoal.GoLitter:
                    {
                        double bLo, bHi;
                        CurrentScreenSpan(LitterBox.BoxRect.Left + LitterBox.BoxRect.Width / 2.0, out bLo, out bHi);
                        double targetX = Math.Min(Math.Max(LitterBox.UseX, bLo), bHi);
                        double dx = targetX - x;
                        if (Math.Abs(dx) > 18)
                        {
                            direction = dx < 0 ? -1 : 1;
                            facingLeft = direction < 0;
                            bool fast = Math.Abs(dx) > 260 && Energy > 35;
                            SetAction(fast ? Action.Trot : Action.Walk);
                            Step(direction * (fast ? TrotSpeed : WalkSpeed) * SpeedScale * dt);
                        }
                        else if (LitterBox.Uses < 3)
                        {
                            facingLeft = false;
                            goal = CatGoal.UsingLitter;
                            goalUntil = clock + 4.8;
                            litterStage = 0;
                            goalParticleIn = 0.05;
                            SetAction(Action.Dig);
                            SpawnParticle(ParticleKind.BreakHint, "rasca...");
                        }
                        else
                        {
                            facingLeft = mouse.X < x;
                            goal = CatGoal.BegLitter;
                            goalUntil = clock + 5.0;
                            SetAction(Action.Sit);
                            SpawnParticle(ParticleKind.NeedLitter, "\u00bflimpias?");
                        }
                        break;
                    }
                    case CatGoal.UsingLitter:
                    {
                        facingLeft = false;
                        double remaining = goalUntil - clock;
                        if (remaining > 3.3)
                        {
                            // Stage 1: digging a spot
                            SetAction(Action.Dig);
                            goalParticleIn -= dt;
                            if (goalParticleIn <= 0)
                            {
                                goalParticleIn = 0.16 + Rng.NextDouble() * 0.12;
                                SpawnParticle(ParticleKind.Sand, "");
                            }
                        }
                        else if (remaining > 1.6)
                        {
                            // Stage 2: quiet squat
                            if (litterStage < 1)
                            {
                                litterStage = 1;
                                SetAction(Action.Lounge);
                            }
                        }
                        else if (remaining > 0)
                        {
                            // Stage 3: burying the spot
                            if (litterStage < 2)
                            {
                                litterStage = 2;
                                SetAction(Action.Dig);
                                SpawnParticle(ParticleKind.BreakHint, "tapando...");
                                goalParticleIn = 0.05;
                            }
                            goalParticleIn -= dt;
                            if (goalParticleIn <= 0)
                            {
                                goalParticleIn = 0.15 + Rng.NextDouble() * 0.12;
                                SpawnParticle(ParticleKind.Sand, "");
                            }
                        }
                        else
                        {
                            if (LitterBox.RecordUse())
                            {
                                Bladder = 0;
                                Mood = Math.Min(100, Mood + 6);
                                SpawnParticle(ParticleKind.Heart, "");
                                SaveNeeds();
                            }
                            goal = CatGoal.None;
                            SetAction(Action.Stretch);
                            decisionIn = 3.0;
                        }
                        break;
                    }
                    case CatGoal.BegLitter:
                        if (LitterBox.Uses < 3) goal = CatGoal.GoLitter;
                        else if (clock >= goalUntil)
                        {
                            Mood = Math.Max(25, Mood - 3);
                            litterBegCooldown = clock + 45;
                            goal = CatGoal.None;
                            SetAction(Action.Idle);
                            decisionIn = 4.0;
                        }
                        break;
                }
                return;
            }

            if (Bowls == null || !Bowls.IsVisible)
            {
                goal = CatGoal.None;
                return;
            }

            switch (goal)
            {
                case CatGoal.GoEat:
                {
                    double bLo, bHi;
                    CurrentScreenSpan(Bowls.FoodRect.Left + Bowls.FoodRect.Width / 2.0, out bLo, out bHi);
                    double targetX = Math.Min(Math.Max(Bowls.FoodEatX, bLo), bHi);
                    double dx = targetX - x;
                    if (Math.Abs(dx) > 18)
                    {
                        direction = dx < 0 ? -1 : 1;
                        facingLeft = direction < 0;
                        bool fast = Math.Abs(dx) > 260 && Energy > 35;
                        SetAction(fast ? Action.Trot : Action.Walk);
                        Step(direction * (fast ? TrotSpeed : WalkSpeed) * SpeedScale * dt);
                    }
                    else if (Bowls.FoodLevel > 0.04)
                    {
                        facingLeft = false;
                        goal = CatGoal.Eating;
                        goalUntil = clock + 4.5;
                        goalParticleIn = 0.25;
                        SetAction(Action.Eat);
                        SpawnParticle(ParticleKind.BreakHint, "\u00f1am");
                    }
                    else
                    {
                        facingLeft = mouse.X < x;
                        goal = CatGoal.BegFood;
                        goalUntil = clock + 5.0;
                        SetAction(Action.Play);
                        SpawnParticle(ParticleKind.NeedFood, "\u00a1comida!");
                    }
                    break;
                }
                case CatGoal.Eating:
                    facingLeft = false;
                    goalParticleIn -= dt;
                    if (goalParticleIn <= 0)
                    {
                        goalParticleIn = 0.28 + Rng.NextDouble() * 0.20;
                        SpawnParticle(ParticleKind.Crumb, "");
                    }
                    if (clock >= goalUntil)
                    {
                        if (Bowls.ConsumeFood(0.25))
                        {
                            Hunger = Math.Max(0, Hunger - 75);
                            Bladder = Math.Min(100, Bladder + 30);
                            Energy = Math.Min(100, Energy + 8);
                            Mood = Math.Min(100, Mood + 10);
                            SpawnParticle(ParticleKind.Heart, "");
                            SaveNeeds();
                        }
                        goal = CatGoal.None;
                        SetAction(Action.Stretch);
                        decisionIn = 3.0;
                    }
                    break;
                case CatGoal.BegFood:
                    if (Bowls.FoodLevel > 0.04) goal = CatGoal.GoEat;
                    else if (clock >= goalUntil)
                    {
                        Mood = Math.Max(25, Mood - 3);
                        begCooldown = clock + 50;
                        goal = CatGoal.None;
                        SetAction(Action.Sit);
                        decisionIn = 4.0;
                    }
                    break;
                case CatGoal.GoDrink:
                {
                    double bLo, bHi;
                    CurrentScreenSpan(Bowls.WaterRect.Left + Bowls.WaterRect.Width / 2.0, out bLo, out bHi);
                    double targetX = Math.Min(Math.Max(Bowls.WaterDrinkX, bLo), bHi);
                    double dx = targetX - x;
                    if (Math.Abs(dx) > 18)
                    {
                        direction = dx < 0 ? -1 : 1;
                        facingLeft = direction < 0;
                        bool fast = Math.Abs(dx) > 260 && Energy > 35;
                        SetAction(fast ? Action.Trot : Action.Walk);
                        Step(direction * (fast ? TrotSpeed : WalkSpeed) * SpeedScale * dt);
                    }
                    else if (Bowls.WaterLevel > 0.04)
                    {
                        facingLeft = false;
                        goal = CatGoal.Drinking;
                        goalUntil = clock + 3.6;
                        goalParticleIn = 0.25;
                        SetAction(Action.Drink);
                        SpawnParticle(ParticleKind.BreakHint, "glup");
                    }
                    else
                    {
                        facingLeft = mouse.X < x;
                        goal = CatGoal.BegWater;
                        goalUntil = clock + 5.0;
                        SetAction(Action.Play);
                        SpawnParticle(ParticleKind.NeedWater, "\u00a1agua!");
                    }
                    break;
                }
                case CatGoal.Drinking:
                    facingLeft = false;
                    goalParticleIn -= dt;
                    if (goalParticleIn <= 0)
                    {
                        goalParticleIn = 0.24 + Rng.NextDouble() * 0.18;
                        SpawnParticle(ParticleKind.Splash, "");
                    }
                    if (clock >= goalUntil)
                    {
                        if (Bowls.ConsumeWater(0.20))
                        {
                            Thirst = Math.Max(0, Thirst - 80);
                            Bladder = Math.Min(100, Bladder + 36);
                            Mood = Math.Min(100, Mood + 6);
                            SpawnParticle(ParticleKind.Heart, "");
                            SaveNeeds();
                        }
                        goal = CatGoal.None;
                        SetAction(Action.Idle);
                        decisionIn = 2.5;
                    }
                    break;
                case CatGoal.BegWater:
                    if (Bowls.WaterLevel > 0.04) goal = CatGoal.GoDrink;
                    else if (clock >= goalUntil)
                    {
                        Mood = Math.Max(25, Mood - 3);
                        begCooldown = clock + 50;
                        goal = CatGoal.None;
                        SetAction(Action.Sit);
                        decisionIn = 4.0;
                    }
                    break;
            }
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
            return mouse.X + TargetOffset;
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
                    goal = CatGoal.None;
                    EndSocial();            // a stroke comes before the other cat
                    EndBallPlay();          // ...and before the ball
                    EndBirdPlay();          // ...and before the bird
                    SetAction(Action.Sit);
                }
            }
            if (petting)
            {
                pettedFor += dt;
                if (pettedFor > EffectivePettingSleep && action == Action.Sit) SetAction(Action.Sleep);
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
            if (fade < 1)
            {
                fade = Math.Min(1, fade + dt / FadeDuration);
                if (fade >= 1) previous = null;
            }
        }

        double FrameDuration(int pos)
        {
            if (pos < clip.Holds.Length) return clip.Holds[pos];
            return 1.0 / clip.Fps;
        }

        Bitmap CurrentImage
        {
            get
            {
                int col = framePos < clip.Intro.Length
                    ? clip.Intro[framePos]
                    : clip.Cols[Math.Min(framePos - clip.Intro.Length, clip.Cols.Length - 1)];
                Bitmap image;
                return frames.TryGetValue("r" + clip.Row + "c" + col, out image) ? image : null;
            }
        }

        void EndOfClip()
        {
            switch (action)
            {
                // Jump ends in Move once the arc lands, so longer jumps (leapfrog) aren't cut short mid-air.
                case Action.Stretch:
                    if (breakNudgePlay)
                    {
                        breakNudgePlay = false;
                        SetAction(Action.Play);
                        decisionIn = 2.4;
                    }
                    else if (postWakeCheck)
                    {
                        postWakeCheck = false;
                        if (ScratchingPost != null && ScratchingPost.IsVisible && clock >= scratchCooldown && Rng.NextDouble() < 0.55)
                        {
                            if (IsPerched) HopDown();
                            goal = CatGoal.GoScratch;
                            decisionIn = 1.0;
                        }
                        else
                        {
                            SetAction(Action.Idle);
                            decisionIn = 0.6;
                        }
                    }
                    else
                    {
                        SetAction(Action.Idle);
                    }
                    break;
                case Action.Pounce:
                    SetAction(Action.Idle);
                    break;
            }
        }

        // MARK movement

        void Move(double dt, Point mouse)
        {
            jumpOffset = 0;              // set again by the actions that leave the ground
            double spd = SpeedScale;
            switch (action)
            {
                case Action.Walk:
                    facingLeft = direction < 0;
                    jumpOffset = Math.Abs(Math.Sin((framePos + clipTime * clip.Fps) * Math.PI / 2.5)) * 2.5 * scale;
                    if (goal == CatGoal.None && social == Social.None && ballPlay == BallPlay.None && birdPlay == BirdPlay.None)
                        Step(direction * WalkSpeed * spd * dt);
                    break;
                case Action.Trot:
                    facingLeft = direction < 0;
                    jumpOffset = Math.Abs(Math.Sin((framePos + clipTime * clip.Fps) * Math.PI / 2.5)) * 4.0 * scale;
                    if (goal == CatGoal.None && social == Social.None && ballPlay == BallPlay.None && birdPlay == BirdPlay.None)
                        Step(direction * TrotSpeed * spd * dt);
                    break;
                case Action.Stalk:
                    if (goal == CatGoal.Eating || goal == CatGoal.Drinking) break;
                    // Creep along low, then spring.
                    facingLeft = direction < 0;
                    Step(direction * StalkSpeed * spd * dt);
                    if (clock >= stalkUntil) StartPounce(PounceSpeed * spd);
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
                    jumpOffset = Math.Abs(Math.Sin(clock * 13)) * 16 * scale;
                    Step(direction * RunSpeed * 1.35 * spd * dt);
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
                    if (goal == CatGoal.None && social == Social.None && ballPlay == BallPlay.None && birdPlay == BirdPlay.None)
                        Step(direction * RunSpeed * spd * dt);
                    break;
                case Action.Chase:
                    // The cursor can sit past the end of the cat's stretch of screen:
                    // chase the closest point on it, so the cat never runs in circles or against a seam.
                    double cLo = lo, cHi = hi;
                    Screen mouseScr = ScreenAt(mouse.X);
                    Screen catScr = ScreenAt(x);
                    if (mouseScr != null && catScr != null && mouseScr.Equals(catScr))
                    {
                        CurrentScreenSpan(x, out cLo, out cHi);
                    }
                    double dx = Math.Min(Math.Max(AimX(mouse), cLo), cHi) - x;
                    if (Math.Abs(dx) > 26)
                    {
                        direction = dx < 0 ? -1 : 1;
                        facingLeft = direction < 0;
                        Step(direction * RunSpeed * spd * dt);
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
                    if (hoppingSurface) x = hopFromX + (hopToX - hopFromX) * t;
                    else if (jumpVX != 0) Step(jumpVX * dt);
                    if (t >= 1)
                    {
                        hoppingSurface = false;
                        SetAction(Action.Idle);
                    }
                    break;
            }

            // Occasional, unhurried glance only when the cursor actually moves right next to the cat
            // (both horizontally and vertically), with a cooldown so it never flips like a weathervane.
            if (goal == CatGoal.None && !petting && social == Social.None && glanceCooldown == 0
                && (action == Action.Idle || action == Action.Sit || action == Action.Lounge) && mouseStillFor < 0.25)
            {
                double catCenterY = CurrentSurfaceY - h * 0.5;
                double dx = mouse.X - x;
                double dy = mouse.Y - catCenterY;
                bool wantLeft = dx < 0;
                if (Math.Sqrt(dx * dx + dy * dy) < 150 && Math.Abs(dx) > 36 && wantLeft != facingLeft)
                {
                    glanceCooldown = 5.0 + Rng.NextDouble() * 3.5;
                    double glanceChance = Math.Min(0.85, (0.25 + 0.35 * personality.Curiosity) * MoodPlayBias);
                    if (Rng.NextDouble() < glanceChance)
                    {
                        facingLeft = wantLeft;
                    }
                }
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

        void StepMonitorCross(double dt)
        {
            const double dur = 0.16;
            if (crossPhase == MonitorCrossPhase.FadingOut)
            {
                crossTime += dt;
                double a = Math.Max(0, 1.0 - crossTime / dur);
                windowOpacity = (byte)Math.Min(255, Math.Max(0, (int)Math.Round(a * 255)));
                if (crossTime >= dur)
                {
                    windowOpacity = 0;
                    x = crossTargetX;
                    smoothedFloorY = FloorAt(x) - 2;
                    // The bird turns up where the cats are, so it follows them over.
                    if (Bird != null) Bird.SpawnScreen = ScreenAt(x);
                    Place(true);
                    crossPhase = MonitorCrossPhase.FadingIn;
                    crossTime = 0;
                }
            }
            else if (crossPhase == MonitorCrossPhase.FadingIn)
            {
                crossTime += dt;
                double a = Math.Min(1.0, crossTime / dur);
                windowOpacity = (byte)Math.Min(255, Math.Max(0, (int)Math.Round(a * 255)));
                if (crossTime >= dur)
                {
                    windowOpacity = 255;
                    crossPhase = MonitorCrossPhase.None;
                    crossCooldown = 2.2;
                }
            }
            else
            {
                double targetFloor = FloorAt(x) - 2;
                if (smoothedFloorY.HasValue)
                {
                    double diff = targetFloor - smoothedFloorY.Value;
                    smoothedFloorY = Math.Abs(diff) < 0.5 ? targetFloor : smoothedFloorY.Value + diff * Math.Min(1, dt * 14.0);
                }
                else
                {
                    smoothedFloorY = targetFloor;
                }
                if (!introActive && !inHouse && windowOpacity < 255) windowOpacity = 255;
            }
        }

        void Step(double delta)
        {
            if (crossPhase == MonitorCrossPhase.FadingOut) return;
            double span = hi - lo;
            if (span <= 1) return;
            double oldX = x;
            x += delta;

            if (crossPhase == MonitorCrossPhase.FadingIn)
            {
                double halfIn = w / 2.0;
                double loS = Math.Min(crossScreenMinX + halfIn, crossScreenMaxX - halfIn);
                double hiS = Math.Max(crossScreenMinX + halfIn, crossScreenMaxX - halfIn);
                x = Math.Min(Math.Max(x, loS), hiS);
                return;
            }

            if (pendingSleep)
            {
                // Trotting off to bed: stop at the corner of the current display (or window).
                if ((direction >= 0 && x >= sleepTargetX) || (direction < 0 && x <= sleepTargetX))
                {
                    x = Math.Min(Math.Max(sleepTargetX, lo), hi);
                    StartSleeping();
                    return;
                }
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

            // Clean edge-to-edge transition across internal seams between monitors.
            if (!IsPerched && !hoppingSurface && action != Action.Jump && action != Action.Roll)
            {
                Screen cur = ScreenAt(oldX);
                if (cur != null)
                {
                    double half = w / 2.0;
                    Screen[] screens = Screen.AllScreens;
                    bool goingRightSeam = delta > 0 && x > cur.Bounds.Right - half;
                    bool goingLeftSeam = delta < 0 && x < cur.Bounds.Left + half;
                    if (goingRightSeam || goingLeftSeam)
                    {
                        Screen next = goingRightSeam
                            ? screens.FirstOrDefault(s => !s.Equals(cur) && Math.Abs(s.Bounds.Left - cur.Bounds.Right) <= 6)
                            : screens.FirstOrDefault(s => !s.Equals(cur) && Math.Abs(s.Bounds.Right - cur.Bounds.Left) <= 6);
                        if (next != null)
                        {
                            bool targetOnCurrentScreen = false;
                            if ((goal == CatGoal.GoEat || goal == CatGoal.GoDrink) && Bowls != null)
                            {
                                double gx = goal == CatGoal.GoEat
                                    ? (Bowls.FoodRect.Left + Bowls.FoodRect.Width / 2.0)
                                    : (Bowls.WaterRect.Left + Bowls.WaterRect.Width / 2.0);
                                Screen bScr = ScreenAt(gx);
                                if (bScr != null && bScr.Equals(cur)) targetOnCurrentScreen = true;
                            }
                            else if (goal == CatGoal.GoLitter && LitterBox != null)
                            {
                                Screen lScr = ScreenAt(LitterBox.BoxRect.Left + LitterBox.BoxRect.Width / 2.0);
                                if (lScr != null && lScr.Equals(cur)) targetOnCurrentScreen = true;
                            }
                            else if (goal == CatGoal.GoScratch && ScratchingPost != null)
                            {
                                Screen sScr = ScreenAt(ScratchingPost.PostRect.Left + ScratchingPost.PostRect.Width / 2.0);
                                if (sScr != null && sScr.Equals(cur)) targetOnCurrentScreen = true;
                            }
                            else if (goal == CatGoal.GoSleepInHouse && CatHouse != null)
                            {
                                Screen hScr = ScreenAt(CatHouse.DoorwayX);
                                if (hScr != null && hScr.Equals(cur)) targetOnCurrentScreen = true;
                            }
                            else if (action == Action.Chase)
                            {
                                Screen mScr = ScreenAt(lastMouse.X);
                                if (mScr != null && mScr.Equals(cur)) targetOnCurrentScreen = true;
                            }
                            else if (ballPlay == BallPlay.Chase && Ball != null)
                            {
                                // Don't walk off to another display while the ball is right here.
                                Screen bScr = ScreenAt(Ball.PosX);
                                if (bScr != null && bScr.Equals(cur)) targetOnCurrentScreen = true;
                            }
                            else if (birdPlay == BirdPlay.Hunt && Bird != null)
                            {
                                // Nor while the bird is.
                                Screen birdScr = ScreenAt(Bird.PosX);
                                if (birdScr != null && birdScr.Equals(cur)) targetOnCurrentScreen = true;
                            }

                            double edgeX = goingRightSeam ? (cur.Bounds.Right - half) : (cur.Bounds.Left + half);
                            if (targetOnCurrentScreen)
                            {
                                x = edgeX;
                                return;
                            }
                            if (crossCooldown > 0)
                            {
                                x = edgeX;
                                if (goal == CatGoal.None && social == Social.None && action != Action.Chase)
                                    direction = goingRightSeam ? -1 : 1;
                                return;
                            }
                            double nextLo = Math.Min(next.Bounds.Left + half, next.Bounds.Right - half);
                            double nextHi = Math.Max(next.Bounds.Left + half, next.Bounds.Right - half);
                            x = edgeX;
                            crossPhase = MonitorCrossPhase.FadingOut;
                            crossTime = 0;
                            crossTargetX = goingRightSeam
                                ? Math.Min(nextHi, nextLo + 14)
                                : Math.Max(nextLo, nextHi - 14);
                            crossScreenMinX = next.Bounds.Left;
                            crossScreenMaxX = next.Bounds.Right;
                            return;
                        }
                    }
                }
            }

            // Solid outer walls: turn around at the edges of the desktop (or window)
            // instead of teleporting from the far right monitor to the far left one.
            if (x > hi) { x = hi; direction = -1; lunge = 0; jumpVX = 0; }
            else if (x < lo) { x = lo; direction = 1; lunge = 0; jumpVX = 0; }
        }

        // MARK decisions

        void Decide(double dt, Point mouse)
        {
            decisionIn -= dt;
            if (decisionIn > 0) return;
            double loWait = Math.Max(2.2, 3.8 - personality.Energy * 1.1);
            double hiWait = Math.Max(5.0, 8.0 - personality.Energy * 1.6);
            decisionIn = loWait + Rng.NextDouble() * (hiWait - loWait);

            if (social != Social.None || petting || hoppingSurface || goal != CatGoal.None || crossPhase != MonitorCrossPhase.None
                || ballPlay != BallPlay.None || birdPlay != BirdPlay.None) return;

            // Real autonomous naps: moving the mouse does NOT wake the cat!
            if (action == Action.Sleep)
            {
                if (Energy >= wakeEnergyTarget)
                {
                    pendingSleep = false;
                    postWakeCheck = true;
                    SetAction(Action.Stretch);
                }
                return;
            }
            // Don't interrupt a chase, a one-shot animation, or trotting off to bed.
            if (action == Action.Chase || action == Action.Pounce
                || action == Action.Jump || action == Action.Stretch
                || action == Action.Roll || pendingSleep) return;

            // Finished hanging out on top of a window: hop back down to the floor.
            if (IsPerched && clock >= perchUntil)
            {
                HopDown();
                return;
            }

            // Utility AI: check real internal needs first!
            double circadian = CircadianEnergyBias;

            // 1. Litter Box, Hunger & Thirst -> walk to the litter box (left) or bowls (right) on its own.
            if (LitterBox != null && LitterBox.IsVisible)
            {
                bool canBegLitter = clock >= litterBegCooldown;
                if (Bladder >= 68 && (LitterBox.Uses < 3 || canBegLitter))
                {
                    if (IsPerched) HopDown();
                    goal = CatGoal.GoLitter;
                    return;
                }
            }
            if (Bowls != null && Bowls.IsVisible)
            {
                bool canBeg = clock >= begCooldown;
                bool wantsFood = Hunger >= 68 && (Bowls.FoodLevel > 0.04 || canBeg);
                bool wantsWater = Thirst >= 68 && (Bowls.WaterLevel > 0.04 || canBeg);
                if (wantsFood || wantsWater)
                {
                    bool pickFood = wantsFood && (!wantsWater || Hunger >= Thirst);
                    if (IsPerched) HopDown();
                    goal = pickFood ? CatGoal.GoEat : CatGoal.GoDrink;
                    return;
                }
            }

            // 2. Tiredness -> probabilistically nap inside the cat house, or trot to a non-overlapping cozy corner.
            double sleepTrigger = 26.0 + 18.0 * personality.Laziness - circadian * 14.0;
            if (Energy < sleepTrigger)
            {
                wakeEnergyTarget = Math.Min(98, 86.0 + 10.0 * personality.Laziness + (Rng.NextDouble() * 10 - 4));
                if (IsPerched)
                {
                    StartSleeping();
                }
                else if (CatHouse != null && CatHouse.IsVisible
                    && Rng.NextDouble() < 0.45 + 0.25 * personality.Laziness)
                {
                    goal = CatGoal.GoSleepInHouse;
                }
                else
                {
                    sleepTargetX = PickSleepSpot();
                    pendingSleep = true;
                    direction = sleepTargetX < x ? -1 : 1;
                    bool far = Math.Abs(sleepTargetX - x) > 320 && Energy > 15;
                    SetAction(far ? Action.Trot : Action.Walk);
                }
                return;
            }

            // 2.5. Bored cat heads over to the scratching post on its own!
            if (ScratchingPost != null && ScratchingPost.IsVisible
                && Boredom >= 58 && Energy > 32 && clock >= scratchCooldown)
            {
                if (IsPerched) HopDown();
                goal = CatGoal.GoScratch;
                return;
            }

            // 3. Curious cats hop up onto a visible window, or leap directly between nearby windows!
            if (walkOnWindows && Energy > 38 && visibleLedges.Count > 0)
            {
                Screen catScr = ScreenAt(x);
                if (IsPerched && perchLedge != null && clock < perchUntil - 3.0)
                {
                    WindowLedge otherLedge = null;
                    double bestDist = double.MaxValue;
                    for (int i = 0; i < visibleLedges.Count; i++)
                    {
                        WindowLedge cand = visibleLedges[i];
                        if (cand.Handle == perchLedge.Handle) continue;
                        double mid = (cand.MinX + cand.MaxX) / 2.0;
                        if (!ReferenceEquals(catScr, ScreenAt(mid))) continue;
                        double horizGap = x < cand.MinX ? (cand.MinX - x) : (x > cand.MaxX ? (x - cand.MaxX) : 0);
                        double vertGap = Math.Abs(cand.TopY - perchLedge.TopY);
                        if (horizGap <= 340 && vertGap <= 260 && horizGap + vertGap < bestDist)
                        {
                            bestDist = horizGap + vertGap;
                            otherLedge = cand;
                        }
                    }
                    if (otherLedge != null && Rng.NextDouble() < 0.16 + 0.20 * personality.Curiosity)
                    {
                        HopUp(otherLedge);
                        return;
                    }
                }
                else if (!IsPerched && clock >= perchCooldown)
                {
                    WindowLedge bestLedge = null;
                    double bestGap = double.MaxValue;
                    for (int i = 0; i < visibleLedges.Count; i++)
                    {
                        WindowLedge cand = visibleLedges[i];
                        double mid = (cand.MinX + cand.MaxX) / 2.0;
                        if (!ReferenceEquals(catScr, ScreenAt(mid))) continue;
                        double horizGap = x < cand.MinX ? (cand.MinX - x) : (x > cand.MaxX ? (x - cand.MaxX) : 0);
                        if (horizGap <= 280 && horizGap < bestGap)
                        {
                            bestGap = horizGap;
                            bestLedge = cand;
                        }
                    }
                    double perchChance = 0.10 + 0.22 * personality.Curiosity + 0.10 * (Boredom / 100.0);
                    if (bestLedge != null && Rng.NextDouble() < perchChance)
                    {
                        HopUp(bestLedge);
                        return;
                    }
                }
            }

            // 4. Two cats on screen: say hello, play, or curl up together.
            CatPet other = Partner;
            if (other != null && cooldown == 0 && clock >= socialCooldown && IsFree)
            {
                if (other.action == Action.Sleep && !other.IsAway && !other.IsPerched && Energy < 65
                    && Rng.NextDouble() < 0.25 + 0.30 * personality.Affection)
                {
                    Join(Social.Cuddle, true, 20 + Rng.NextDouble() * 20);
                    return;
                }
                double effectiveSocial = Math.Min(0.92, (0.35 + 0.35 * ((personality.Energy + personality.Affection) / 2.0)) * Math.Max(0.45, MoodPlayBias));
                if (other.IsFree && Energy > 35 && Rng.NextDouble() < effectiveSocial)
                {
                    StartSocial(other);
                    return;
                }
            }

            // 5. Autonomous utility-weighted free roam.
            double energyFactor = Energy / 100.0;
            double boreFactor = Boredom / 100.0;
            double activeBoost = Math.Max(0.3, energyFactor + circadian);
            double playMood = MoodPlayBias;
            double sulkBoost = Mood < 45 ? (1.0 + (45.0 - Mood) / 20.0 * 0.65) : 1.0;
            double wIdle    = (0.22 + 0.24 * personality.Laziness + 0.18 * (1 - energyFactor)) * sulkBoost;
            double wWalk    = (0.18 + 0.14 * personality.Energy) * activeBoost;
            double wTrot    = (0.04 + 0.10 * personality.Energy) * activeBoost * playMood;
            double wRun     = (IsPerched || Energy < 55) ? 0.0 : (0.03 + 0.08 * personality.Energy) * activeBoost * playMood;
            double wSit     = (0.12 + 0.16 * personality.Laziness + 0.12 * (1 - energyFactor)) * sulkBoost;
            double wLounge  = (0.12 + 0.22 * personality.Laziness + 0.18 * (1 - energyFactor)) * sulkBoost;
            double wPlay    = (0.04 + 0.10 * personality.Energy + 0.12 * boreFactor) * energyFactor * playMood;
            double wStretch = 0.06 + 0.05 * personality.Laziness;
            double wZoom    = (IsPerched || Energy < 55) ? 0.0 : (0.01 + 0.09 * personality.Energy * boreFactor) * playMood;
            double wStalk   = (0.02 + 0.08 * personality.Curiosity * boreFactor) * energyFactor * Math.Max(0.6, playMood);
            double total = wIdle + wWalk + wTrot + wRun + wSit + wLounge + wPlay + wStretch + wZoom + wStalk;
            double r = Rng.NextDouble() * total;

            if (r < wIdle)
            {
                if (Rng.NextDouble() < 0.25) { facingLeft = !facingLeft; glanceCooldown = 3.5 + Rng.NextDouble() * 2.5; }
                SetAction(Action.Idle);
                return;
            }
            r -= wIdle;
            if (r < wWalk) { SetAction(Action.Walk); direction = Rng.Next(2) == 0 ? 1 : -1; return; } r -= wWalk;
            if (r < wTrot) { SetAction(Action.Trot); direction = Rng.Next(2) == 0 ? 1 : -1; return; } r -= wTrot;
            if (r < wRun)
            {
                SetAction(Action.Run);
                direction = Rng.Next(2) == 0 ? 1 : -1;
                decisionIn = 1.8 + Rng.NextDouble() * 1.6;
                return;
            }
            r -= wRun;
            if (r < wSit)
            {
                if (Rng.NextDouble() < 0.25) { facingLeft = !facingLeft; glanceCooldown = 3.5 + Rng.NextDouble() * 2.5; }
                SetAction(Action.Sit);
                return;
            }
            r -= wSit;
            if (r < wLounge)
            {
                if (Rng.NextDouble() < 0.25) { facingLeft = !facingLeft; glanceCooldown = 3.5 + Rng.NextDouble() * 2.5; }
                SetAction(Action.Lounge);
                decisionIn = 6.5 + Rng.NextDouble() * 7.5;
                return;
            }
            r -= wLounge;
            if (r < wPlay)
            {
                if (Mood >= 82 && Rng.NextDouble() < 0.35) SpawnParticle(ParticleKind.Heart, "");
                SetAction(Action.Play);
                return;
            }
            r -= wPlay;
            if (r < wStretch) { SetAction(Action.Stretch); return; } r -= wStretch;
            if (r < wZoom)
            {
                if (Mood >= 82 && Rng.NextDouble() < 0.35) SpawnParticle(ParticleKind.Heart, "");
                zoomFlipIn = 0.4 + Rng.NextDouble() * 0.6;
                SetAction(Action.Zoom);
                return;
            }
            direction = Math.Abs(mouse.X - x) < 360 ? (mouse.X < x ? -1 : 1) : (Rng.Next(2) == 0 ? 1 : -1);
            stalkUntil = clock + 1.5 + Rng.NextDouble() * 1.5;
            SetAction(Action.Stalk);
        }

        void StartSleeping()
        {
            pendingSleep = false;
            wakeEnergyTarget = Math.Min(98, 86.0 + 10.0 * personality.Laziness + (Rng.NextDouble() * 10 - 4));
            SetAction(Action.Sleep);
        }

        void React(Point point)
        {
            if (action == Action.Sleep)
            {
                pendingSleep = false;
                goal = CatGoal.None;
                cooldown = 2.0;
                facingLeft = point.X < x;
                SetAction(Action.Stretch);
                return;
            }
            if (Rng.NextDouble() >= EffectiveAttentionChance)
            {
                facingLeft = Mood < 45 ? (point.X >= x) : (point.X < x);
                return;
            }
            EndSocial();                       // the user always comes first
            EndBallPlay();
            EndBirdPlay();
            goal = CatGoal.None;
            pendingSleep = false;
            cooldown = 2.0;
            Mood = Math.Min(100, Mood + 3);
            if (Mood >= 80) SpawnParticle(ParticleKind.Heart, "");
            facingLeft = point.X < x;
            switch (Rng.Next(5))
            {
                case 0: SetAction(Action.Jump); break;
                case 1: StartPounce(0); break;
                case 2: SetAction(Action.Play); break;
                case 3: direction = point.X < x ? -1 : 1; SetAction(Action.Roll); break;
                default: zoomFlipIn = 0.4 + Rng.NextDouble() * 0.6; SetAction(Action.Zoom); break;
            }
        }

        // MARK cat-to-cat

        /// True while this cat can be socialised with: on screen, on the floor, awake,
        /// not already busy with the other cat, and not mid one-shot animation.
        public bool IsFree
        {
            get
            {
                return !IsAway && !isFullscreenHidden && !introActive && !inHouse && !IsPerched && !hoppingSurface && !pendingSleep && !petting
                    && goal == CatGoal.None && social == Social.None && ballPlay == BallPlay.None && birdPlay == BirdPlay.None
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
            lastMirrorStep = -1;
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
                || action == Action.Trot || action == Action.Zoom || action == Action.Stalk
                || action == Action.Crouch || action == Action.Mount || action == Action.Bite
                || action == Action.Pinned || action == Action.Kicked)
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
                    else if (clock >= socialUntil)
                    {
                        EndSocial();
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
                        Step(direction * RunSpeed * SpeedScale * dt);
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
                    // Curl up side-by-side for a nap without overlapping.
                    if (near > w * 0.95)
                    {
                        Approach(dx, near, dt, 0);
                    }
                    else if (near < w * 0.72)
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
                        Step(direction * speed * SpeedScale * dt);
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
                        int stepIdx = Math.Max(0, (int)((lead.clock - lead.socialStart) / 1.4));
                        Action next = moves[stepIdx % moves.Length];
                        // Trigger each step once so one-shot moves don't repeat inside a single slot.
                        if (stepIdx != lastMirrorStep && action != Action.Jump
                            && action != Action.Pounce && action != Action.Stretch)
                        {
                            lastMirrorStep = stepIdx;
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

        double PinnedWidth
        {
            get
            {
                Bitmap b;
                return frames.TryGetValue("r4c0", out b) ? b.Width : baseW;
            }
        }

        double BiteHeadWidth
        {
            get
            {
                Bitmap b;
                return frames.TryGetValue("r6c4", out b) ? b.Width : baseW;
            }
        }

        double RideHeight { get { return BiteRide * PinnedWidth * scale; } }

        double MountSpot(CatPet other)
        {
            double neck = (BiteNeck - 0.5) * PinnedWidth * scale;
            double head = (BiteHead - 0.5) * BiteHeadWidth * scale;
            return other.x + (WrappedDx(other.x) < 0 ? head - neck : neck - head);
        }

        static double Smooth(double t)
        {
            return t * t * (3 - 2 * t);
        }

        void BiteStep(double dt, CatPet other)
        {
            double dx = WrappedDx(other.x);
            double near = Math.Abs(dx);
            bool mirrored = dx < 0;

            if (biteStage == BiteStage.Stalk)
            {
                if (clock >= socialUntil)
                {
                    EndSocial();
                }
                else if (near > w * 0.45)
                {
                    direction = dx < 0 ? -1 : 1;
                    facingLeft = direction < 0;
                    SetAction(Action.Trot);
                    Step(direction * TrotSpeed * SpeedScale * dt);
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
                SetAction(Action.Crouch);
                if (clock >= biteStart + BiteCrouch)
                {
                    biteStage = BiteStage.Mount;
                    biteStart = clock;
                    biteFromX = x;
                    biteToX = MountSpot(other);
                    facingLeft = mirrored;
                    SetAction(Action.Mount);
                    Layered.EnsureTopMost(window);
                }
            }
            else if (biteStage == BiteStage.Mount)
            {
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
                x = biteToX;
                jumpOffset = RideHeight;
                if (framePos != biteFrame)
                {
                    biteFrame = framePos;
                    if (framePos == 0)
                    {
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

        void BittenStep(CatPet other)
        {
            facingLeft = WrappedDx(other.x) > 0;
            if (other.biteStage == BiteStage.Stalk || other.biteStage == BiteStage.Crouch)
            {
                SetAction(Action.Sit);
            }
            else if (other.biteStage == BiteStage.Mount)
            {
                SetAction(Action.Pinned);
            }
            else if (other.biteStage == BiteStage.Chomp)
            {
                if (biteKickAt > 0 && clock >= biteKickAt)
                {
                    biteKickAt = 0;
                    biteKickEnd = clock + 0.2;
                    SetAction(Action.Kicked);
                }
                if (action == Action.Kicked && clock >= biteKickEnd) SetAction(Action.Pinned);
            }
            else if (other.biteStage == BiteStage.Leave)
            {
                SetAction(Action.Sit);
            }
        }

        /// Trot (or run, if it is a long way off) towards the other cat.
        void Approach(double dx, double distance, double dt, double speed)
        {
            direction = dx < 0 ? -1 : 1;
            facingLeft = direction < 0;
            bool fast = speed > 0 || distance > 320;
            SetAction(fast ? Action.Run : Action.Walk);
            Step(direction * (speed > 0 ? speed : fast ? RunSpeed : WalkSpeed) * SpeedScale * dt);
        }

        /// Too close together: step back, still looking at the other cat.
        void BackOff(double dx, double dt)
        {
            direction = dx < 0 ? 1 : -1;
            facingLeft = dx < 0;
            SetAction(Action.Walk);
            Step(direction * WalkSpeed * SpeedScale * dt);
        }

        void Face(double dx)
        {
            if (Math.Abs(dx) > 4) facingLeft = dx < 0;
        }

        /// Horizontal distance to the other cat across the desktop (no edge wrap).
        double WrappedDx(double otherX)
        {
            return otherX - x;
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
            if (next != Action.Jump) hoppingSurface = false;
            // Whatever the last leap or lunge left behind, the new action starts clean.
            rotation = 0;
            lunge = 0;
            jumpVX = 0;
            jumpHeight = JumpHeight;
            jumpDuration = JumpDuration;
            if (next == Action.Jump || next == Action.Roll) jumpT = 0;
            if (next == Action.Idle || next == Action.Sit) glanceCooldown = Math.Max(glanceCooldown, 2.5);
            previous = CurrentImage;
            action = next;
            clip = Clips.For(next, sheet);
            clipTime = 0;
            framePos = 0;
            fade = 0;
        }

        // MARK the ball

        /// The ball went flying: go and get it. A ball the user threw always
        /// gets picked up again, even if the cat had lost interest in it.
        public void NotifyBallThrown(bool byCat)
        {
            if (IsAway || isFullscreenHidden || disposed || inHouse || petting || pendingSleep) return;
            if (action == Action.Sleep || ballPlay != BallPlay.None) return;
            if (byCat && clock < ballChaseAt) return;
            goal = CatGoal.None;
            EndSocial();
            EndBirdPlay();
            ballPlay = BallPlay.Chase;
            ballT = 0;
            ballCatches = 0;
        }

        /// The user took the ball out of the cat's mouth.
        public void LetBallGo()
        {
            ballPlay = BallPlay.None;
            ballChaseAt = clock + 1.0;
            if (action == Action.Dive) SetAction(Action.Idle);
            decisionIn = 1.5;
        }

        /// The cat has lost interest in the ball.
        void EndBallPlay()
        {
            if (ballPlay == BallPlay.None) return;
            ballPlay = BallPlay.None;
            ballChaseAt = clock + 1.2;
            if (Ball != null && ReferenceEquals(Ball.Holder, this))
                Ball.ReleaseBall((facingLeft ? -1 : 1) * 90, -130);
            if (action == Action.Dive) SetAction(Action.Idle);
            decisionIn = 1.5;
        }

        /// How far in front of the cat's centre its face is, and how high off the
        /// floor the nose is, in points at full size. Measured from the nose in the
        /// contact frame of the paw row (row 6) of each sheet.
        PointF BallFaceOffset
        {
            get { return sheet == CatSheet.Cocoa ? new PointF(55, 40) : new PointF(63, 45); }
        }

        /// Where the nose sits in a sitting frame (row 3, column 4), as a fraction
        /// of the frame, so the ball keeps up with the head while the cat sits.
        PointF BallMouthFraction
        {
            get { return sheet == CatSheet.Cocoa ? new PointF(0.586f, 0.67f) : new PointF(0.56f, 0.70f); }
        }

        /// The size of the frame on screen right now, unscaled.
        SizeF CurrentFrameSize
        {
            get
            {
                Bitmap img = CurrentImage;
                return img == null ? new SizeF(baseW, baseH) : new SizeF(img.Width, img.Height);
            }
        }

        /// The cat's feet, in screen pixels.
        double FeetY()
        {
            return CurrentSurfaceY - jumpOffset;
        }

        /// Where the cat's face is, in screen pixels.
        PointF FacePoint()
        {
            PointF off = BallFaceOffset;
            double dx = off.X * scale + BallForward;
            return new PointF((float)(x + (facingLeft ? -dx : dx)), (float)(FeetY() - off.Y * scale));
        }

        /// Where the ball sits in the cat's mouth, in screen pixels.
        PointF MouthPoint()
        {
            SizeF size = CurrentFrameSize;
            PointF f = BallMouthFraction;
            double dx = size.Width * (f.X - 0.5) * scale + BallForward;
            double dy = size.Height * f.Y * scale;
            return new PointF((float)(x + (facingLeft ? -dx : dx)), (float)(FeetY() - dy));
        }

        /// A bigger ball sits further forward, so its near edge stays against the
        /// cat's nose instead of covering its face.
        double BallForward
        {
            get { return Math.Max(0, (Ball == null ? 14 * scale : Ball.Radius) - 14 * scale); }
        }

        /// Runs every frame while the cat is playing with the ball.
        void BallStep(double dt)
        {
            if (ballPlay == BallPlay.None || Ball == null) return;
            ballT += dt;
            switch (ballPlay)
            {
                case BallPlay.None:
                    break;
                case BallPlay.Chase:
                    if (ballT > 14) { EndBallPlay(); break; }   // the ball got away
                    ChaseBall(dt);
                    break;
                case BallPlay.Dive:
                    DiveBall();
                    break;
                case BallPlay.Carry:
                    CarryBall();
                    break;
                case BallPlay.Bat:
                    BatBall();
                    break;
            }
        }

        /// Run after the ball, and wait for it to come down.
        void ChaseBall(double dt)
        {
            if (!Ball.IsVisible) { EndBallPlay(); return; }
            if (clock < ballChaseAt)
            {
                // Still getting its breath back after batting the ball away.
                SetAction(Action.Sit);
                return;
            }
            // The other cat has it: go over and watch.
            if (Ball.Holder != null && !ReferenceEquals(Ball.Holder, this))
            {
                double odx = Ball.PosX - x;
                direction = odx < 0 ? -1 : 1;
                facingLeft = direction < 0;
                if (Math.Abs(odx) > w * 1.1)
                {
                    SetAction(Action.Trot);
                    Step(direction * TrotSpeed * SpeedScale * dt);
                }
                else
                {
                    SetAction(Action.Sit);
                }
                return;
            }

            double dx = Ball.PosX - x;
            direction = dx < 0 ? -1 : 1;
            facingLeft = direction < 0;
            double dist = Math.Abs(dx);
            double low = CatPet.FloorAt(Ball.PosX) - Ball.PosY;
            // The cat dives for the ball when it is a lunge away, or when the ball
            // is already under its feet (a ball in the corner is out of reach).
            double half = w / 2.0;
            if ((dist < BallCatchRange * scale || dist < half) && low < BallCatchHeight * scale)
            {
                StartBallDive();
                return;
            }
            if (dist > 240)
            {
                SetAction(Action.Run);
                Step(direction * RunSpeed * SpeedScale * dt);
            }
            else if (dist > 22)
            {
                SetAction(Action.Trot);
                Step(direction * TrotSpeed * SpeedScale * dt);
            }
            else
            {
                // Right underneath it: wait for it to come down.
                SetAction(Action.Sit);
            }
        }

        /// Dive for the ball and land on it.
        void StartBallDive()
        {
            if (!Ball.CatchBall(this)) return;
            ballCatches += 1;
            ballPlay = BallPlay.Dive;
            ballT = 0;
            ballCatchFromX = Ball.PosX;
            ballCatchFromY = Ball.PosY;
            ballCatchFromCatX = x;
            // Slide forward so that the cat's face lands exactly on the ball. The
            // cat never slides backwards: it dives onto a ball it is standing on.
            double target = Ball.PosX - (FacePoint().X - x);
            ballCatchToX = direction > 0 ? Math.Max(target, x) : Math.Min(target, x);
            SetAction(Action.Dive);
        }

        /// The dive itself: the cat slides onto the ball and the ball drops
        /// into its face.
        void DiveBall()
        {
            double t = Math.Min(1, ballT / DiveDuration);
            double e = Smooth(t);
            x = Math.Min(Math.Max(ballCatchFromCatX + (ballCatchToX - ballCatchFromCatX) * e, lo), hi);
            PointF face = FacePoint();
            double ce = Smooth(Math.Min(1, ballT / DiveContact));
            Ball.PosX = ballCatchFromX + (face.X - ballCatchFromX) * ce;
            Ball.PosY = ballCatchFromY + (face.Y - ballCatchFromY) * ce;
            if (t >= 1)
            {
                ballPlay = BallPlay.Carry;
                ballT = 0;
                ballCarryFromX = face.X;
                ballCarryFromY = face.Y;
                SetAction(Action.Sit);
            }
        }

        /// The cat holds the ball in its mouth.
        void CarryBall()
        {
            PointF mouth = MouthPoint();
            if (ballT < CarryLift)
            {
                // Picking the ball up off the floor and lifting it.
                double e = Smooth(ballT / CarryLift);
                Ball.PosX = ballCarryFromX + (mouth.X - ballCarryFromX) * e;
                Ball.PosY = ballCarryFromY + (mouth.Y - ballCarryFromY) * e;
            }
            else
            {
                Ball.PosX = mouth.X;
                Ball.PosY = mouth.Y;
            }
            if (ballT >= CarryHold)
            {
                ballPlay = BallPlay.Bat;
                ballT = 0;
                SetAction(Action.Play);
            }
        }

        /// The cat knocks the ball away again.
        void BatBall()
        {
            PointF mouth = MouthPoint();
            Ball.PosX = mouth.X;
            Ball.PosY = mouth.Y;
            if (ballT >= BatTime)
            {
                Ball.ReleaseBall((facingLeft ? -1 : 1) * 330 * scale, -290 * scale);
                ballChaseAt = clock + 1.4;
                decisionIn = 1.5;
                // The cat goes after it again, unless it has had enough.
                if (ballCatches >= 3)
                {
                    ballPlay = BallPlay.None;
                    ballChaseAt = clock + 45;
                }
                else
                {
                    ballPlay = BallPlay.Chase;
                    ballT = 0;
                }
            }
        }

        // MARK the bird

        /// Runs every frame, watching the bird (when there is one).
        void BirdStep(double dt)
        {
            if (Bird == null || !Bird.IsOnScreen)
            {
                EndBirdPlay();
                return;
            }
            birdT += dt;
            switch (birdPlay)
            {
                case BirdPlay.None:
                    if (clock >= birdCooldown && CanSpotBird()) StartBirdHunt();
                    break;
                case BirdPlay.Hunt:
                    HuntBird(dt);
                    break;
                case BirdPlay.Leap:
                    LeapBird(dt);
                    break;
                case BirdPlay.Caught:
                    EatBird();
                    break;
            }
        }

        /// Whether the cat is in a state where it would look up at a bird.
        bool CanSpotBird()
        {
            if (IsAway || isFullscreenHidden || disposed || inHouse || petting || pendingSleep) return false;
            if (action == Action.Sleep || action == Action.Lounge) return false;
            if (action == Action.Jump || action == Action.Pounce) return false;
            if (social != Social.None || ballPlay != BallPlay.None) return false;
            // A cat on its way somewhere will chase the bird, but a cat that is
            // eating, drinking or asleep is not going to be pulled off.
            bool onItsWay = goal == CatGoal.GoEat || goal == CatGoal.GoDrink || goal == CatGoal.GoLitter
                || goal == CatGoal.GoScratch || goal == CatGoal.GoSleepInHouse;
            if (goal != CatGoal.None && !onItsWay) return false;
            if (hoppingSurface || crossPhase != MonitorCrossPhase.None) return false;
            // A cat only notices a bird on its own display.
            if (ScreenAt(x) != ScreenAt(Bird.PosX)) return false;
            // A bird is too interesting to ignore.
            return Rng.NextDouble() < 0.75 + 0.25 * personality.Curiosity;
        }

        /// The cat spots the bird and goes for it.
        void StartBirdHunt()
        {
            // The bird is worth more than the errand the cat was on.
            goal = CatGoal.None;
            birdPlay = BirdPlay.Hunt;
            birdT = 0;
            birdHuntUntil = clock + BirdHuntTime;
        }

        /// The cat runs at the bird, and leaps for it when it is close enough.
        void HuntBird(double dt)
        {
            // The other cat has it: go over and watch it eat instead.
            if (Bird.Holder != null && !ReferenceEquals(Bird.Holder, this))
            {
                double hdx = Bird.Holder.x - x;
                direction = hdx < 0 ? -1 : 1;
                facingLeft = direction < 0;
                if (Math.Abs(hdx) > w * 1.1)
                {
                    SetAction(Action.Trot);
                    Step(direction * TrotSpeed * SpeedScale * dt);
                }
                else
                {
                    SetAction(Action.Sit);
                }
                return;
            }
            double dx = Bird.PosX - x;
            direction = dx < 0 ? -1 : 1;
            facingLeft = direction < 0;
            double dist = Math.Abs(dx);
            // It has spotted it: leap for the bird if it is overhead and in reach.
            PointF reach = ReachPoint();
            if (birdT > 0.3 && Bird.PosY < reach.Y - 10 && dist < BirdLeapRange)
            {
                StartBirdLeap();
                return;
            }
            // Run at it.
            if (dist > 260)
            {
                SetAction(Action.Run);
                Step(direction * RunSpeed * SpeedScale * dt);
            }
            else if (dist > 40)
            {
                SetAction(Action.Trot);
                Step(direction * TrotSpeed * SpeedScale * dt);
            }
            else if (Bird.PosY < reach.Y - 10)
            {
                // The bird is down among the cat's feet: swat at it.
                SetAction(Action.Play);
            }
            else
            {
                SetAction(Action.Sit);
            }
            // A bird that comes too close shoots away, up and out of reach.
            double sdx = Bird.PosX - reach.X, sdy = Bird.PosY - reach.Y;
            if (Math.Sqrt(sdx * sdx + sdy * sdy) < BirdStartleRange) Bird.Startle();
            if (clock >= birdHuntUntil) EndBirdPlay();
        }

        /// The cat leaps for the bird. It only reaches so far, so a bird that is
        /// too high is simply missed.
        void StartBirdLeap()
        {
            double dx = Bird.PosX - x;
            facingLeft = dx < 0;
            // Leap as high as the bird, but no higher than the cat can manage.
            double wanted = CurrentSurfaceY - ReachHeight - Bird.PosY;
            double height = Math.Min(Math.Max(wanted, 70), BirdMaxLeap);
            // Aim to arrive under the bird, where its paws will be.
            double under = Bird.PosX - (facingLeft ? -1 : 1) * ReachForward;
            const double duration = 0.55;
            birdPlay = BirdPlay.Leap;
            birdT = 0;
            SetAction(Action.Jump);
            jumpHeight = height;
            jumpDuration = duration;
            jumpVX = Math.Max(-700, Math.Min(700, (under - x) / (duration * 0.5)));
        }

        /// The cat is in the air, bending its leap towards the bird.
        void LeapBird(double dt)
        {
            // Track the bird, sideways and up: the cat reaches for where it is
            // going, not where it was. The paws are what have to arrive, so the
            // steering is done on the reach, not on the cat.
            PointF reach = ReachPoint();
            jumpVX = Math.Max(-700, Math.Min(700, jumpVX + (Bird.PosX - reach.X) * dt * 5));
            double wanted = CurrentSurfaceY - ReachHeight - Bird.PosY;
            jumpHeight = Math.Min(Math.Max(jumpHeight + (wanted - jumpHeight) * Math.Min(1, dt * 4), 40), BirdMaxLeap);
            double rx = reach.X - Bird.PosX, ry = reach.Y - Bird.PosY;
            // Only one cat gets the bird.
            if (Bird.Holder == null && Math.Sqrt(rx * rx + ry * ry) < BirdCatchRadius)
            {
                birdPlay = BirdPlay.Caught;
                birdT = 0;
                Bird.Hold(this, reach.X, reach.Y);
                SpawnParticle(ParticleKind.Heart, "");
                return;
            }
            if (action != Action.Jump)
            {
                // Landed, and missed it: the bird gets away.
                Bird.Startle();
                EndBirdPlay();
            }
        }

        /// The cat has the bird in its paws, and eats it. It is still in the
        /// air when it catches it, so it lands first.
        void EatBird()
        {
            PointF reach = ReachPoint();
            Bird.Hold(this, reach.X, reach.Y);
            if (action != Action.Jump) SetAction(Action.Eat);
            if (birdT > BirdEatTime)
            {
                Bird.Devour();
                Mood = Math.Min(100, Mood + 5);
                // A puff of feathers.
                for (int i = 0; i < 4; i++) SpawnParticle(ParticleKind.Feather, "");
                EndBirdPlay();
            }
        }

        /// How far in front of the cat it reaches, and how high off the floor the
        /// reach is: the cat catches the bird with its head, not its feet.
        double ReachForward { get { return baseW * scale * 0.30; } }
        double ReachHeight { get { return baseH * scale * 0.72; } }

        /// Where the cat's front paws reach, in screen pixels.
        PointF ReachPoint()
        {
            double dx = ReachForward;
            return new PointF((float)(x + (facingLeft ? -dx : dx)), (float)(FeetY() - ReachHeight));
        }

        /// The cat has lost interest in the bird.
        void EndBirdPlay()
        {
            if (birdPlay == BirdPlay.None) return;
            birdPlay = BirdPlay.None;
            birdCooldown = clock + 8 + Rng.NextDouble() * 10;
            // The bird goes free if this cat was holding it.
            if (Bird != null && ReferenceEquals(Bird.Holder, this)) Bird.Escape();
            if (action == Action.Play || action == Action.Eat) SetAction(Action.Idle);
            decisionIn = 1.5;
        }

        // MARK placement

        void Place(bool force)
        {
            if (disposed) return;
            if (inHouse)
            {
                CatRect = Rectangle.Empty;
                return;
            }
            Bitmap current = CurrentImage;

            // The frame is drawn bottom-aligned, so the window's bottom edge is
            // the cat's feet.
            double baseY;
            if (hoppingSurface && action == Action.Jump)
            {
                double ht = Math.Min(1, Math.Max(0, jumpT / jumpDuration));
                baseY = hopFromY + (hopToY - hopFromY) * ht;
            }
            else
            {
                baseY = CurrentSurfaceY;
            }
            int feetY = (int)Math.Round(baseY) - (int)jumpOffset;
            int winX = (int)(x - w / 2.0);
            int winTop = feetY - surfaceH;

            bool hasParticles = particles.Count > 0;
            bool visualChanged = force
                || hasParticles
                || hadParticles
                || !ReferenceEquals(current, lastDrawnCurrent)
                || !ReferenceEquals(previous, lastDrawnPrevious)
                || fade != lastDrawnFade
                || facingLeft != lastDrawnFacingLeft
                || rotation != lastDrawnRotation
                || scale != lastDrawnScale;
            bool movedWindow = force || winX != lastWinX || winTop != lastWinTop;

            if (visualChanged)
            {
                paint.Clear(Color.Transparent);
                if (fade < 1) DrawFrame(previous, Math.Min(1.0, (1.0 - fade) * 1.65));
                DrawFrame(current, fade);
                if (hasParticles) DrawParticles();
                Premultiply(surface, ref pixels);

                lastDrawnCurrent = current;
                lastDrawnPrevious = previous;
                lastDrawnFade = fade;
                lastDrawnFacingLeft = facingLeft;
                lastDrawnRotation = rotation;
                lastDrawnScale = scale;
                hadParticles = hasParticles;
            }

            if (visualChanged || movedWindow || windowOpacity != lastWindowOpacity)
            {
                Layered.Present(window, surface, winX, winTop, windowOpacity);
                lastWinX = winX;
                lastWinTop = winTop;
                lastWindowOpacity = windowOpacity;
            }

            // Where the cat actually is, for click tests (excluding particle headroom).
            if (current != null)
            {
                int cw = Scaled(current.Width), ch = Scaled(current.Height);
                CatRect = new Rectangle((int)(x - cw / 2.0), feetY - ch, cw, ch);
            }
        }

        /// Draws a frame (cross-faded) and mirrors it horizontally when the cat
        /// faces left.
        void DrawFrame(Bitmap image, double alpha)
        {
            if (image == null || alpha <= 0) return;

            if (rotation != 0)
            {
                float pivotY = surfaceH - h / 2f;
                paint.TranslateTransform(w / 2f, pivotY);
                paint.RotateTransform((float)rotation);
                paint.TranslateTransform(-w / 2f, -pivotY);
            }
            if (facingLeft)
            {
                paint.TranslateTransform(w, 0);
                paint.ScaleTransform(-1, 1);
            }
            // feet stay on the floor line; body centred horizontally
            int iw = Scaled(image.Width), ih = Scaled(image.Height);
            var dest = new Rectangle((w - iw) / 2, surfaceH - ih, iw, ih);
            if (alpha >= 1.0)
            {
                paint.DrawImage(image, dest, 0, 0, image.Width, image.Height, GraphicsUnit.Pixel);
            }
            else
            {
                using (var attributes = new ImageAttributes())
                {
                    var matrix = new ColorMatrix();
                    matrix.Matrix33 = (float)alpha;
                    attributes.SetColorMatrix(matrix);
                    paint.DrawImage(image, dest, 0, 0, image.Width, image.Height, GraphicsUnit.Pixel, attributes);
                }
            }
            paint.ResetTransform();
        }

        void DrawParticles()
        {
            SmoothingMode prevSmooth = paint.SmoothingMode;
            TextRenderingHint prevText = paint.TextRenderingHint;
            paint.SmoothingMode = SmoothingMode.AntiAlias;
            paint.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            try
            {
                for (int i = 0; i < particles.Count; i++)
                {
                    Particle p = particles[i];
                    double t = Math.Min(1, Math.Max(0, p.Age / p.Lifetime));
                    double alpha;
                    if (t < 0.15) alpha = t / 0.15;
                    else if (t > 0.65) alpha = (1 - t) / 0.35;
                    else alpha = 1;
                    int a = (int)Math.Round(alpha * 255);
                    if (a <= 2) continue;

                    if (p.Kind == ParticleKind.Heart)
                    {
                        float s = p.Size * (float)(0.8 + 0.35 * Math.Sin(t * Math.PI));
                        DrawHeart((float)p.X, (float)p.Y, s, a);
                    }
                    else if (p.Kind == ParticleKind.Crumb || p.Kind == ParticleKind.Splash || p.Kind == ParticleKind.Sand)
                    {
                        Color col = p.Kind == ParticleKind.Crumb
                            ? Color.FromArgb(a, 219, 150, 74)
                            : (p.Kind == ParticleKind.Splash
                                ? Color.FromArgb(a, 112, 212, 255)
                                : Color.FromArgb(a, 224, 201, 156));
                        float s = p.Size;
                        using (var br = new SolidBrush(col))
                        {
                            if (p.Kind == ParticleKind.Splash)
                                paint.FillEllipse(br, (float)p.X - s * 0.5f, (float)p.Y - s * 0.5f, s, s);
                            else
                                paint.FillRectangle(br, (float)p.X - s * 0.5f, (float)p.Y - s * 0.5f, s, s);
                        }
                    }
                    else if (p.Kind == ParticleKind.Feather)
                    {
                        // A little blue feather, turning as it drifts down.
                        float s = p.Size * (float)(1.0 - 0.3 * t);
                        float spin = (float)(p.Age * 3.0 + p.DriftPhase);
                        GraphicsState gs = paint.Save();
                        paint.TranslateTransform((float)p.X, (float)p.Y);
                        // GDI+ spins clockwise for a positive angle and the y axis
                        // points down, so the turn is the other way round from the
                        // Swift version.
                        paint.RotateTransform((float)(-spin * 180.0 / Math.PI));
                        using (var br = new SolidBrush(Color.FromArgb(a, 158, 201, 230)))
                            paint.FillEllipse(br, -s * 0.5f, -s * 0.16f, s, s * 0.32f);
                        paint.Restore(gs);
                    }
                    else if (p.Kind == ParticleKind.Zzz)
                    {
                        float fontSize = Math.Max(9f, p.Size * (float)(0.85 + 0.3 * t));
                        using (var font = new Font("Segoe UI", fontSize, FontStyle.Bold, GraphicsUnit.Pixel))
                        using (var outline = new SolidBrush(Color.FromArgb((int)(a * 0.9), 36, 46, 82)))
                        using (var fill = new SolidBrush(Color.FromArgb(a, 199, 219, 255)))
                        {
                            SizeF sz = paint.MeasureString(p.Label, font);
                            float dx = (float)p.X - sz.Width / 2f;
                            float dy = (float)p.Y - sz.Height / 2f;
                            paint.DrawString(p.Label, font, outline, dx + 1, dy + 1);
                            paint.DrawString(p.Label, font, outline, dx - 1, dy);
                            paint.DrawString(p.Label, font, fill, dx, dy);
                        }
                    }
                    else
                    {
                        float fontSize = Math.Max(10f, p.Size);
                        Color accent = Color.FromArgb((int)(a * 0.95), 255, 209, 122);
                        if (p.Kind == ParticleKind.NeedFood) accent = Color.FromArgb((int)(a * 0.95), 255, 158, 87);
                        else if (p.Kind == ParticleKind.NeedWater) accent = Color.FromArgb((int)(a * 0.95), 92, 199, 255);
                        else if (p.Kind == ParticleKind.NeedLitter) accent = Color.FromArgb((int)(a * 0.95), 115, 224, 184);

                        using (var font = new Font("Segoe UI", fontSize, FontStyle.Bold, GraphicsUnit.Pixel))
                        using (var bg = new SolidBrush(Color.FromArgb((int)(a * 0.90), 33, 36, 46)))
                        using (var border = new Pen(accent, 1.25f))
                        using (var accentBrush = new SolidBrush(accent))
                        using (var textBrush = new SolidBrush(Color.FromArgb(a, 255, 255, 255)))
                        {
                            SizeF sz = paint.MeasureString(p.Label, font);
                            float pillW = sz.Width + 22f;
                            float pillH = sz.Height + 6f;
                            float rx = Math.Min(Math.Max((float)p.X - pillW / 2f, 2f), Math.Max(2f, w - pillW - 2f));
                            float ry = Math.Min(Math.Max((float)p.Y - pillH / 2f, 2f), Math.Max(2f, surfaceH - pillH - 2f));
                            using (GraphicsPath pill = RoundedRect(rx, ry, pillW, pillH, pillH / 2f))
                            {
                                paint.FillPath(bg, pill);
                                paint.DrawPath(border, pill);
                            }
                            float icx = rx + 10f;
                            float icy = ry + pillH / 2f;
                            if (p.Kind == ParticleKind.NeedFood)
                            {
                                paint.FillRectangle(accentBrush, icx - 4f, icy, 8f, 3.5f);
                                using (var kib = new SolidBrush(Color.FromArgb(a, 245, 194, 112)))
                                    paint.FillEllipse(kib, icx - 3f, icy - 3f, 6f, 3.5f);
                            }
                            else if (p.Kind == ParticleKind.NeedWater)
                            {
                                using (var drop = new GraphicsPath())
                                {
                                    drop.AddPolygon(new[] { new PointF(icx, icy - 4.2f), new PointF(icx - 3f, icy + 0.8f), new PointF(icx + 3f, icy + 0.8f) });
                                    paint.FillPath(accentBrush, drop);
                                }
                                paint.FillEllipse(accentBrush, icx - 3f, icy - 1.5f, 6f, 5.5f);
                            }
                            else if (p.Kind == ParticleKind.NeedLitter)
                            {
                                paint.FillRectangle(accentBrush, icx - 4.2f, icy - 1.2f, 8.4f, 4.4f);
                                using (var snd = new SolidBrush(Color.FromArgb(a, 237, 219, 173)))
                                    paint.FillRectangle(snd, icx - 3.2f, icy - 2.6f, 6.4f, 2.2f);
                            }
                            else
                            {
                                paint.FillEllipse(accentBrush, icx - 3f, icy - 3f, 6f, 6f);
                            }
                            paint.DrawString(p.Label, font, textBrush, rx + 17f, ry + (pillH - sz.Height) / 2f);
                        }
                    }
                }
            }
            finally
            {
                paint.SmoothingMode = prevSmooth;
                paint.TextRenderingHint = prevText;
            }
        }

        void DrawHeart(float cx, float cy, float s, int alpha)
        {
            using (var path = new GraphicsPath())
            {
                var bottom = new PointF(cx, cy + s * 0.45f);
                var topMid = new PointF(cx, cy - s * 0.20f);
                path.AddBezier(bottom,
                    new PointF(cx - s * 0.50f, cy + s * 0.15f),
                    new PointF(cx - s * 0.58f, cy + s * 0.02f),
                    new PointF(cx - s * 0.55f, cy - s * 0.18f));
                path.AddBezier(new PointF(cx - s * 0.55f, cy - s * 0.18f),
                    new PointF(cx - s * 0.52f, cy - s * 0.52f),
                    new PointF(cx - s * 0.08f, cy - s * 0.52f),
                    topMid);
                path.AddBezier(topMid,
                    new PointF(cx + s * 0.08f, cy - s * 0.52f),
                    new PointF(cx + s * 0.52f, cy - s * 0.52f),
                    new PointF(cx + s * 0.55f, cy - s * 0.18f));
                path.AddBezier(new PointF(cx + s * 0.55f, cy - s * 0.18f),
                    new PointF(cx + s * 0.58f, cy + s * 0.02f),
                    new PointF(cx + s * 0.50f, cy + s * 0.15f),
                    bottom);
                path.CloseFigure();

                using (var fill = new SolidBrush(Color.FromArgb(alpha, 255, 92, 140)))
                using (var stroke = new Pen(Color.FromArgb((int)(alpha * 0.75), 140, 30, 64), 1f))
                {
                    paint.FillPath(fill, path);
                    paint.DrawPath(stroke, path);
                }
            }
        }

        static GraphicsPath RoundedRect(float x, float y, float width, float height, float radius)
        {
            float d = Math.Min(radius * 2f, Math.Min(width, height));
            var path = new GraphicsPath();
            path.AddArc(x, y, d, d, 180, 90);
            path.AddArc(x + width - d, y, d, d, 270, 90);
            path.AddArc(x + width - d, y + height - d, d, d, 0, 90);
            path.AddArc(x, y + height - d, d, d, 90, 90);
            path.CloseFigure();
            return path;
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

        [DllImport("user32.dll", SetLastError = true)]
        static extern bool DestroyIcon(IntPtr hIcon);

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
        readonly BowlStation bowls = new BowlStation();
        readonly LitterBoxStation litterBox = new LitterBoxStation();
        readonly ScratchingPostStation scratchingPost = new ScratchingPostStation();
        readonly CatHouseStation catHouse = new CatHouseStation();
        readonly NeedsMonitor needsMonitor = new NeedsMonitor();
        readonly BallToy ball = new BallToy();
        readonly BirdToy bird = new BirdToy();
        CatHouse introHouse;
        readonly ToolStripMenuItem petStatusItem;
        readonly ToolStripMenuItem bowlStatusItem;
        readonly ToolStripMenuItem showBowlsItem;
        readonly ToolStripMenuItem showLitterItem;
        readonly ToolStripMenuItem showScratchItem;
        readonly ToolStripMenuItem showHouseItem;
        readonly ToolStripMenuItem showMonitorItem;
        readonly ToolStripMenuItem callBack;
        readonly ToolStripMenuItem[] choiceItems = new ToolStripMenuItem[3];
        readonly ToolStripMenuItem[] sizeItems = new ToolStripMenuItem[3];
        readonly ToolStripMenuItem[] ballSizeItems = new ToolStripMenuItem[3];
        readonly ToolStripMenuItem hideBallItem;
        readonly ToolStripMenuItem showBirdsItem;
        readonly ToolStripMenuItem callBirdItem;
        readonly ToolStripMenuItem walkOnWindowsItem;
        readonly ToolStripMenuItem autoHideFullscreenItem;
        readonly ToolStripMenuItem[] breakItems = new ToolStripMenuItem[3];
        /// Large is the size the cats were drawn at; the others shrink from there.
        static readonly string[] SizeNames = { "Small", "Medium", "Large" };
        static readonly double[] SizeScales = { 0.45, 0.7, 1.0 };
        static readonly string[] BreakNames = { "Off", "25 min", "45 min" };
        static readonly int[] BreakValues = { 0, 25, 45 };
        List<CatPet> pets = new List<CatPet>();
        CatChoice choice = CatChoice.Cocoa;
        double scale = 1;
        bool walkOnWindows = true;
        bool autoHideFullscreen;
        int breakMinutes = 25;
        Icon currentIcon;

        public Tray()
        {
            petStatusItem = new ToolStripMenuItem("Cocoa: Chilling");
            petStatusItem.Enabled = false;
            bowlStatusItem = new ToolStripMenuItem("Food 100% - Water 100%");
            bowlStatusItem.Enabled = false;

            showBowlsItem = new ToolStripMenuItem("Show Bowls", null, (s, e) => bowls.SetVisible(!bowls.IsVisible));
            var bowlsMenu = new ToolStripMenuItem("Food & Water");
            bowlsMenu.DropDownItems.Add(new ToolStripMenuItem("Refill Food & Water", null, (s, e) => bowls.Refill(true, true)));
            bowlsMenu.DropDownItems.Add(new ToolStripMenuItem("Refill Food", null, (s, e) => bowls.Refill(true, false)));
            bowlsMenu.DropDownItems.Add(new ToolStripMenuItem("Refill Water", null, (s, e) => bowls.Refill(false, true)));
            bowlsMenu.DropDownItems.Add(new ToolStripSeparator());
            bowlsMenu.DropDownItems.Add(showBowlsItem);

            showLitterItem = new ToolStripMenuItem("Show Litter Box", null, (s, e) => litterBox.SetVisible(!litterBox.IsVisible));
            var litterMenu = new ToolStripMenuItem("Litter Box");
            litterMenu.DropDownItems.Add(new ToolStripMenuItem("Clean Litter Box", null, (s, e) => litterBox.Clean()));
            litterMenu.DropDownItems.Add(new ToolStripSeparator());
            litterMenu.DropDownItems.Add(showLitterItem);

            showScratchItem = new ToolStripMenuItem("Show Scratching Post", null, (s, e) => { scratchingPost.SetVisible(!scratchingPost.IsVisible); RefreshMenu(); });
            showHouseItem = new ToolStripMenuItem("Show Cat House", null, (s, e) =>
            {
                if (catHouse.IsVisible)
                {
                    foreach (CatPet p in pets) p.WakeFromHouse();
                }
                catHouse.SetVisible(!catHouse.IsVisible);
                RefreshMenu();
            });
            showMonitorItem = new ToolStripMenuItem("Show Needs Monitor", null, (s, e) => { needsMonitor.SetVisible(!needsMonitor.IsVisible); RefreshMenu(); });

            var cats = new ToolStripMenuItem("Cats");
            foreach (CatChoice c in new[] { CatChoice.Cocoa, CatChoice.Mango, CatChoice.Both })
            {
                CatChoice captured = c;
                var item = new ToolStripMenuItem(Title(captured), null, (s, e) => SelectCats(captured));
                choiceItems[(int)captured] = item;
                cats.DropDownItems.Add(item);
            }

            var size = new ToolStripMenuItem("Size");
            for (int i = 0; i < SizeNames.Length; i++)
            {
                int idx = i;
                var item = new ToolStripMenuItem(SizeNames[idx], null, (s, e) => SelectSize(idx));
                sizeItems[idx] = item;
                size.DropDownItems.Add(item);
            }

            // How big the ball is, and whether it is on the desk at all.
            var ballMenu = new ToolStripMenuItem("Ball");
            BallToy.Size[] ballSizes = { BallToy.Size.Big, BallToy.Size.Small, BallToy.Size.Medium };
            string[] ballSizeNames = { "Big", "Small", "Medium" };
            for (int i = 0; i < ballSizes.Length; i++)
            {
                int idx = i;
                var item = new ToolStripMenuItem(ballSizeNames[idx], null, (s, e) => SelectBallSize(idx));
                ballSizeItems[idx] = item;
                ballMenu.DropDownItems.Add(item);
            }
            ballMenu.DropDownItems.Add(new ToolStripSeparator());
            hideBallItem = new ToolStripMenuItem("Hide Ball", null, (s, e) => ToggleBall());
            ballMenu.DropDownItems.Add(hideBallItem);

            // The wild bird that flies past.
            var birdMenu = new ToolStripMenuItem("Bird");
            showBirdsItem = new ToolStripMenuItem("Show Birds", null, (s, e) => ToggleBirds());
            birdMenu.DropDownItems.Add(showBirdsItem);
            birdMenu.DropDownItems.Add(new ToolStripSeparator());
            callBirdItem = new ToolStripMenuItem("Call a bird", null, (s, e) => { bird.Summon(); });
            birdMenu.DropDownItems.Add(callBirdItem);

            walkOnWindowsItem = new ToolStripMenuItem("Walk on active window", null, (s, e) => ToggleWalkOnWindows());
            autoHideFullscreenItem = new ToolStripMenuItem("Auto-hide in fullscreen", null, (s, e) => ToggleAutoHideFullscreen());

            var breakMenu = new ToolStripMenuItem("Break reminder");
            for (int i = 0; i < BreakNames.Length; i++)
            {
                int idx = i;
                var item = new ToolStripMenuItem(BreakNames[idx], null, (s, e) => SelectBreak(idx));
                breakItems[idx] = item;
                breakMenu.DropDownItems.Add(item);
            }

            callBack = new ToolStripMenuItem("Call the cat back", null, (s, e) => CallBack());
            callBack.Enabled = false;

            var menu = new ContextMenuStrip();
            menu.Opening += (s, e) => RefreshMenu();
            menu.Items.AddRange(new ToolStripItem[]
            {
                petStatusItem,
                bowlStatusItem,
                bowlsMenu,
                litterMenu,
                showScratchItem,
                showHouseItem,
                showMonitorItem,
                new ToolStripSeparator(),
                cats,
                size,
                ballMenu,
                birdMenu,
                new ToolStripSeparator(),
                walkOnWindowsItem,
                autoHideFullscreenItem,
                breakMenu,
                new ToolStripSeparator(),
                callBack,
                new ToolStripSeparator(),
                new ToolStripMenuItem("Quit", null, (s, e) => ExitThread())
            });

            tray = new NotifyIcon { ContextMenuStrip = menu, Icon = SystemIcons.Application };
            tray.Visible = true;   // until the first cat's frame replaces the icon

            // Remember the last choices.
            int saved;
            if (int.TryParse(ReadValue("cats.txt"), out saved) && saved >= 0 && saved <= 2) choice = (CatChoice)saved;
            double savedScale;
            if (double.TryParse(ReadValue("size.txt"), NumberStyles.Float, CultureInfo.InvariantCulture, out savedScale))
            {
                for (int i = 0; i < SizeScales.Length; i++)
                {
                    if (Math.Abs(SizeScales[i] - savedScale) < 0.001)
                    {
                        scale = SizeScales[i];
                        break;
                    }
                }
            }
            string savedWin = ReadValue("windows.txt");
            if (savedWin != null) walkOnWindows = savedWin.Trim() != "0";
            string savedFs = ReadValue("fullscreen.txt");
            if (savedFs != null) autoHideFullscreen = savedFs.Trim() == "1";
            int savedBreak;
            if (int.TryParse(ReadValue("break.txt"), out savedBreak) && BreakValues.Contains(savedBreak))
            {
                breakMinutes = savedBreak;
            }

            bowls.SetScale(scale);
            bowls.OnRefill = (f, w) => { foreach (CatPet p in pets) p.NotifyBowlRefilled(f, w); };
            bowls.OnChange = RefreshMenu;
            bowls.Start();

            litterBox.SetScale(scale);
            litterBox.OnClean = () => { foreach (CatPet p in pets) p.NotifyLitterCleaned(); };
            litterBox.OnChange = RefreshMenu;
            litterBox.Start();

            scratchingPost.SetScale(scale);
            scratchingPost.OnInteract = () => { foreach (CatPet p in pets) p.NotifyScratchPostClicked(); };
            scratchingPost.OnChange = RefreshMenu;
            scratchingPost.Start();

            catHouse.SetScale(scale);
            catHouse.OnWakeOccupant = () => { foreach (CatPet p in pets) p.WakeFromHouse(); };
            catHouse.OnChange = RefreshMenu;
            catHouse.Start();

            needsMonitor.SnapshotsProvider = () => pets.Select(p => p.NeedSnapshot).ToList();
            needsMonitor.FooterProvider = () =>
            {
                int fPct = (int)Math.Round(bowls.FoodLevel * 100);
                int wPct = (int)Math.Round(bowls.WaterLevel * 100);
                return "Food " + fPct + "% - Water " + wPct + "% - Litter " + litterBox.Uses + "/3";
            };
            needsMonitor.Start();

            ball.SetScale(scale);
            ball.OnThrow = (byCat) => { foreach (CatPet p in pets) p.NotifyBallThrown(byCat); };
            ball.Start();

            bird.Start();

            SetCats(choice, true);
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

        // MARK preferences

        void ToggleWalkOnWindows()
        {
            walkOnWindows = !walkOnWindows;
            WriteValue("windows.txt", walkOnWindows ? "1" : "0");
            foreach (CatPet p in pets) p.WalkOnWindows = walkOnWindows;
            RefreshMenu();
        }

        void ToggleAutoHideFullscreen()
        {
            autoHideFullscreen = !autoHideFullscreen;
            WriteValue("fullscreen.txt", autoHideFullscreen ? "1" : "0");
            foreach (CatPet p in pets) p.AutoHideFullscreen = autoHideFullscreen;
            RefreshMenu();
        }

        void SelectBreak(int index)
        {
            breakMinutes = BreakValues[index];
            WriteValue("break.txt", breakMinutes.ToString(CultureInfo.InvariantCulture));
            foreach (CatPet p in pets) p.BreakMinutes = breakMinutes;
            RefreshMenu();
        }

        // MARK size

        void SelectSize(int index)
        {
            scale = SizeScales[index];
            WriteValue("size.txt", scale.ToString(CultureInfo.InvariantCulture));
            ball.SetScale(scale);
            bowls.SetScale(scale);
            litterBox.SetScale(scale);
            scratchingPost.SetScale(scale);
            catHouse.SetScale(scale);
            foreach (CatPet p in pets) p.SetScale(scale);
            RefreshMenu();
        }

        // MARK cats

        void SelectBallSize(int index)
        {
            BallToy.Size[] sizes = { BallToy.Size.Big, BallToy.Size.Small, BallToy.Size.Medium };
            if (index < 0 || index >= sizes.Length) return;
            ball.SetSize(sizes[index]);
            RefreshMenu();
        }

        void ToggleBall()
        {
            ball.SetVisible(!ball.IsVisible);
            RefreshMenu();
        }

        void ToggleBirds()
        {
            bird.SetEnabled(!bird.IsEnabled);
            RefreshMenu();
        }

        void SelectCats(CatChoice c)
        {
            WriteValue("cats.txt", ((int)c).ToString(CultureInfo.InvariantCulture));
            SetCats(c, true);
        }

        void SetCats(CatChoice c, bool withHouseIntro)
        {
            choice = c;
            if (introHouse != null) { introHouse.Dismiss(); introHouse = null; }
            foreach (CatPet p in pets) p.Dismiss();
            pets = new List<CatPet>();

            CatSheet[] sheets = c == CatChoice.Both
                ? new[] { CatSheet.Cocoa, CatSheet.Mango }
                : new[] { c == CatChoice.Cocoa ? CatSheet.Cocoa : CatSheet.Mango };

            double? houseX = null;
            if (withHouseIntro)
            {
                if (catHouse.IsVisible)
                {
                    houseX = catHouse.DoorwayX;
                }
                else
                {
                    Rectangle sb = Screen.FromPoint(Cursor.Position).Bounds;
                    double cx = sb.Left + sb.Width * 0.30;
                    double hold = sheets.Length > 1 ? 2.1 : 1.65;
                    introHouse = new CatHouse(cx, sb.Bottom, scale, hold);
                    introHouse.Play();
                    houseX = cx;
                }
            }

            for (int i = 0; i < sheets.Length; i++)
            {
                // The second cat aims a little to the side, so they don't stack.
                var pet = new CatPet(sheets[i], i == 0 ? 0 : 130);
                pet.Bowls = bowls;
                pet.LitterBox = litterBox;
                pet.ScratchingPost = scratchingPost;
                pet.CatHouse = catHouse;
                pet.NeedsMonitor = needsMonitor;
                pet.Ball = ball;
                pet.Bird = bird;
                pet.OnFullscreenChange = (hidden) =>
                {
                    ball.SetFullscreenHidden(hidden);
                    bird.SetFullscreenHidden(hidden);
                };
                pet.SetScale(scale);
                pet.WalkOnWindows = walkOnWindows;
                pet.AutoHideFullscreen = autoHideFullscreen;
                pet.BreakMinutes = breakMinutes;
                pet.IsBreakGuide = (i == 0);
                pet.OnAwayChange = RefreshMenu;
                pets.Add(pet);
                if (houseX.HasValue) pet.Start(houseX, 0.45 + i * 0.50, i == 0 ? 1 : -1);
                else pet.Start();
            }

            // The bird turns up on the display the cats are on.
            if (pets.Count > 0)
            {
                Point catPoint = new Point((int)pets[0].CatRect.X, (int)pets[0].CatRect.Y);
                bird.SpawnScreen = Screen.AllScreens.FirstOrDefault(s => s.Bounds.Contains(catPoint));
            }

            // Two cats on screen: they know about each other.
            if (pets.Count == 2)
            {
                pets[0].Partner = pets[1];
                pets[1].Partner = pets[0];
            }

            Icon icon = pets.Count > 0 ? pets[0].TrayIcon : null;
            if (icon != null)
            {
                tray.Icon = icon;
                if (currentIcon != null) currentIcon.Dispose();
                currentIcon = icon;
            }
            needsMonitor.RefreshNow();
            RefreshMenu();
        }

        // MARK menu state

        void RefreshMenu()
        {
            petStatusItem.Text = string.Join("  |  ", pets.Select(p => p.StatusSummary).ToArray());
            int fPct = (int)Math.Round(bowls.FoodLevel * 100);
            int wPct = (int)Math.Round(bowls.WaterLevel * 100);
            bowlStatusItem.Text = "Food " + fPct + "% - Water " + wPct + "% - Litter: " + litterBox.StatusText;
            showBowlsItem.Checked = bowls.IsVisible;
            showLitterItem.Checked = litterBox.IsVisible;
            showScratchItem.Checked = scratchingPost.IsVisible;
            showHouseItem.Checked = catHouse.IsVisible;
            showMonitorItem.Checked = needsMonitor.IsVisible;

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
            if (tip.Length > 63) tip = tip.Substring(0, 63);
            callBack.Text = title;
            tray.Text = tip;

            for (int i = 0; i < choiceItems.Length; i++)
            {
                choiceItems[i].Checked = i == (int)choice;
            }
            BallToy.Size[] ballSizes = { BallToy.Size.Big, BallToy.Size.Small, BallToy.Size.Medium };
            for (int i = 0; i < ballSizeItems.Length; i++)
                ballSizeItems[i].Checked = ball.BallSize == ballSizes[i];
            hideBallItem.Checked = !ball.IsVisible;
            showBirdsItem.Checked = bird.IsEnabled;
            // There is no point calling a bird that is switched off.
            callBirdItem.Enabled = bird.IsEnabled;
            // No cat about, no bird.
            bird.HasAudience = pets.Exists(p => !p.IsAway);

            for (int i = 0; i < sizeItems.Length; i++)
            {
                sizeItems[i].Checked = Math.Abs(SizeScales[i] - scale) < 0.001;
            }
            walkOnWindowsItem.Checked = walkOnWindows;
            autoHideFullscreenItem.Checked = autoHideFullscreen;
            for (int i = 0; i < breakItems.Length; i++)
            {
                breakItems[i].Checked = BreakValues[i] == breakMinutes;
            }
        }

        void CallBack()
        {
            foreach (CatPet p in pets) p.CallBack();
            RefreshMenu();
        }

        protected override void ExitThreadCore()
        {
            if (introHouse != null) { introHouse.Dismiss(); introHouse = null; }
            foreach (CatPet p in pets) p.Dismiss();
            ball.Dismiss();
            bird.Dismiss();
            bowls.Dismiss();
            litterBox.Dismiss();
            scratchingPost.Dismiss();
            catHouse.Dismiss();
            needsMonitor.Dismiss();
            tray.Visible = false;
            tray.Dispose();
            if (currentIcon != null) { currentIcon.Dispose(); currentIcon = null; }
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

# Desktop Cat

A cat that lives on your desktop. It walks around the bottom of the screen,
runs after your cursor, jumps, stretches, plays, and curls up on the taskbar to
sleep. Click it and it reacts. Double click it and it goes off to do its own
thing for a while. There is a little ball on the desk too: pick it up, throw
it, and the cats will chase it down and catch it.

There are two cats — **Cocoa**, a brown-and-white one with blue eyes, and **Mango**,
a cream-and-orange one with green eyes. Pick either one, or let them both live on your screen.

Everything is drawn from two sprite sheets (8 rows × 6 columns, 48 frames
each), cut into individual transparent PNGs at build time.

## Run it

```sh
./build.sh run          # build DesktopCat.app and launch it
./build.sh              # build only
```

Or open `Walking Cat.xcodeproj` in Xcode and press Run.

The cat has no window of its own: it is a background (menu bar) app, so it
never appears in the Dock and never takes focus. Quit it from the cat icon in
the menu bar.

## Run it on Windows

The Windows port lives in `Windows/` and uses the same sprite frames:

```
Windows\build.bat        # builds Windows\DesktopCat.exe and copies the frames in
Windows\DesktopCat.exe   # run it
```

It compiles with the C# compiler that ships with Windows
(`C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe`), so there is
nothing to install — but it does need the repo's `Walking Cat\Resources\Frames`
next to `Windows\`. The cat lives in the notification area (the tray); quit it
from the cat icon there. The exe is unsigned, so SmartScreen may ask you to
choose "More info → Run anyway".

The frames are drawn 1:1 in pixels (no DPI scaling), and the cat's choice of
menu is remembered in `Windows\cats.txt`.

## The menu bar item

| Item | What it does |
|---|---|
| Cats → Cocoa / Mango / Both cats | switch which cats are on screen |
| Call the cat back | bring back a cat that went away (shows the time it returns) |
| Quit | quit |

Your choice of cats is remembered between launches.

## How it behaves

| Behaviour | Trigger |
|---|---|
| Walk / run | picks its own thing to do every few seconds |
| Chase the cursor | you move the mouse quickly, or click |
| Jump | it clicks on the cat, or the cursor is up in the air |
| Sit / play / stretch | idle behaviour, and after waking up |
| Sleep | you leave the mouse alone for a while — it trots to the edge and curls up |
| Disappears | **double click** the cat — it goes away for 15 to 45 minutes |
| Greets | two cats on screen: they walk up to each other, sit nose to nose, and paw at each other |
| Follows | one cat trots after the other for a while (it catches up first if they are far apart) |
| Plays | one cat chases the other and pounces when it catches it; then the other one chases |
| Bites | one cat creeps up, crouches, leaps onto the other's back and bites its neck; the one underneath kicks and squirms, then sits up and shakes it off |
| Chases the ball | you throw the ball; the cats run after it, dive for it and catch it in their mouths |
| Ball size | the **Ball** menu: Big, Small or Medium (and Hide Ball to take it away) |
| Plays with the ball | the cat that caught it holds it, then bats it away and goes after it again (and so does the other cat) |
| Hunts the bird | a wild bird flies past: the cat runs at it and leaps for it — a bird that is too high gets away |
| Eats the bird | the cat catches it, holds it in its paws and eats it — with a puff of feathers |

With both cats on screen they do these things together every so often, as
long as neither is asleep, away, or chasing your cursor. Clicking a cat, or
sending it away, ends whatever the two were doing.

`swift Tools/socialcheck.swift [seconds]` watches the two cats and fails if
they never get close to each other (needs `defaults write com.local.desktopcat
catChoice -int 2` and the app running). Move the mouse now and then while it
runs, or the cats go to bed and it fails for the wrong reason.

`swift Tools/birdcheck.swift [seconds]` does the same for the bird: it fails
if a bird turns up and no cat ever goes for it. Birds are rare and quick, so
give it a couple of minutes, or use **Call a bird** to bring one along.

Clicks pass straight through the cat to whatever is underneath, so it never
interrupts what you are doing. It draws above every window and the Dock, and
follows the cursor across displays. Two cats aim at slightly different spots
so they don't pile up on each other.

## The ball

A small pink ball sits on the desk by the bowls. Press the mouse on it, drag
it where you want it and let go: the ball flies off with the speed you
flicked it at, bounces along the floor and off the edges of the desktop.

The **Ball** menu in the menu bar has **Big**, **Small** and **Medium** for
the ball's size, and **Hide Ball** to take it off the desk altogether.

The cats notice. They run after it, and when it drops low enough near one of
them it dives for it and catches it in its mouth — then holds it for a moment,
knocks it away again and goes after it. With two cats on screen they take
turns. The ball can be picked up and thrown again at any time, even out of a
cat's mouth.

## The bird

Every so often a little blue bird flies across the screen. It appears at any
height, wanders about for a few seconds, and is gone again — it does not hang
around.

The cats go for it straight away. The first cat that is not busy spots the
bird, runs at it, and leaps for it with its paws out — it even twists in the
air to follow the bird. What happens next is a toss-up:

- The bird is within reach: the cat catches it, holds it in its paws and eats
  it, in a puff of feathers. It is gone for good.
- The bird is too high, or too low and skimming the floor: the cat misses, and
  the bird shoots up and away.

Either way the whole thing takes two or three seconds. If the other cat is
about, it comes over and watches the first one eat.

The **Bird** menu has **Show Birds** to turn them off (they come back with the
app), and **Call a bird** to bring one along right now.

While a cat is away the cats go idle (no timers, no CPU). It comes back on
its own and stretches, or you can bring it back early with **Call the cat
back**. No bird turns up while every cat is away — there would be nobody to
hunt it.

## Share it

`./dist.sh` builds both zips into `dist/`:

| File | Contents |
|---|---|
| `DesktopCat-macOS.zip` | `DesktopCat.app`, universal (Apple Silicon + Intel) |
| `DesktopCat-Windows.zip` | `DesktopCat.exe` + `Frames/`, runs on any Windows 10/11 |

Neither is signed with a paid certificate, so the first launch needs a
confirmation: right-click → Open on macOS, "More info → Run anyway" on Windows.

## Layout

```
Walking Cat/main.swift      app entry point, menu bar item, cat switching
Walking Cat/CatPet.swift    window, animation, and the behaviour state machine
Walking Cat/BallToy.swift   the throwable ball: physics, and the throw itself
Walking Cat/BirdToy.swift   the wild bird: its flight, and the drawing of it
Walking Cat/Resources/Frames  96 sprite frames (a_r0c0.png, b_r0c0.png, …)
Walking Cat/Resources/AppIcon.icns  the app icon — both cats on a squircle
Sheets/cat-a.jpg            source sheet for Cocoa
Sheets/cat-b.jpg            source sheet for Mango
Sheets/app-icon.png         1024px master the app icon is drawn from
Tools/extract_frames.swift  cuts a sprite sheet into frames
Tools/make_icon.swift       draws the app icon from two sprite frames
Tools/make_iconset.sh       turns that master into the .icns
Tools/petclick.swift        clicks the pet where it is, for testing
Tools/socialcheck.swift     checks that two cats seek each other out
Tools/birdcheck.swift       checks that the cats hunt the bird
Windows/DesktopCat.cs       Windows port: same behaviour, WinForms + tray icon
Windows/build.bat           builds it with the built-in C# compiler
Windows/app.manifest        marks the app DPI-aware so the cat isn't stretched
```

### Re-extracting the frames

The sheets are not on a regular grid, so the tool finds the cell bounds from
the artwork itself, knocks the grey backdrop and its drop shadow out with a
border-connected flood fill (the cats' near-black outlines, warm fur and eyes
all survive), and trims each frame:

```sh
# the sheets are different sizes and draw the cats at different sizes within
# their cells, so the scale differs to make both cats the same size on screen
# (0.67 was fitted so the two sets of 48 frames match in size)
swift Tools/extract_frames.swift Sheets/cat-a.jpg "Walking Cat/Resources/Frames" 0.7  a_
swift Tools/extract_frames.swift Sheets/cat-b.jpg "Walking Cat/Resources/Frames" 0.67 b_
```

The last argument is the file name prefix (`a_` / `b_`) so both cats can share
one folder. The number before it is the scale the frames are cut at; the cats
are drawn 1:1 with those pixels, so they end up roughly 120 points tall.

### Regenerating the app icon

The icon is the two cats sitting side by side on a macOS-style squircle. It is
drawn from the sprite frames, so it stays in step with the artwork:

```sh
swift Tools/make_icon.swift          # Sheets/app-icon.png, 1024x1024
./Tools/make_iconset.sh              # Walking Cat/Resources/AppIcon.icns
```

`make_icon.swift` takes the frame names to draw from (`a_r3c3.png` and
`b_r3c3.png` — the sitting pose) and the size of the squircle in the 1024px
canvas. `make_iconset.sh` runs `sips` and `iconutil` over the master to make
the `.icns`; `build.sh` copies it into the bundle and `Info.plist` points at it
with `CFBundleIconFile`.

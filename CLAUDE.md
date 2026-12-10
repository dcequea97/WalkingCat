# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```sh
./build.sh            # build build/DesktopCat.app (arm64, swiftc, ad-hoc signed)
./build.sh run        # build, kill the running cat, launch
./dist.sh             # dist/DesktopCat-macOS.zip (universal) + DesktopCat-Windows.zip
```

`dist.sh` needs the .NET SDK (`brew install --cask dotnet-sdk`) for the Windows half.

Windows (run on Windows, nothing to install):

```
Windows\build.bat    # csc.exe from .NET Framework 4.x → Windows\DesktopCat.exe + Frames\
```

Asset pipeline:

```sh
swift Tools/extract_frames.swift Sheets/cat-a.jpg "Walking Cat/Resources/Frames" 0.7  a_
swift Tools/extract_frames.swift Sheets/cat-b.jpg "Walking Cat/Resources/Frames" 0.67 b_
swift Tools/make_icon.swift && ./Tools/make_iconset.sh   # Sheets/app-icon.png → AppIcon.icns
```

The per-sheet scale differs because the two sheets draw the cats at different sizes; the values are fitted so both cats come out the same height. Re-run `dist.sh`/`build.sh` after touching frames — they are copied into the bundle at build time, not referenced from the app.

There are no tests and no linter. Behaviour is checked by hand with the drivers in `Tools/`: `whereis.swift` (print the pet window's bounds; the owner name is `Desktop Cat`, with a space), `petclick.swift [dbl]` (click the cat where it is), `mouse.swift move|click|dblclick|jitter|drag` (drive the cursor; `drag x1 y1 x2 y2 [steps]` presses, drags and releases — a throw). They post CGEvent taps, so they need Accessibility permission. `socialcheck.swift [seconds]` and `birdcheck.swift [seconds]` are the runnable checks: the first fails if the two cats never get close, the second if a bird turns up and no cat goes for it.

## Architecture

**Two hand-kept-in-sync implementations, no shared code.** `Walking Cat/` is the macOS app (AppKit, Swift); `Windows/DesktopCat.cs` is the Windows port (WinForms, C#). Anything behavioural — the `Action` and `Social` enums, the clip table, the tuning constants, the decision probabilities, the edge-wrap and floor logic, the menu — exists twice and must be edited twice. They have already drifted: the Windows port persists its settings in plain text files next to the exe (`cats.txt`, `size.txt`) where macOS uses `UserDefaults` (`catChoice`, `catScale`). The Size submenu (Small 0.45 / Medium 0.7 / Large 1.0, Large = as drawn on the sheet) exists on both.

**Frames are the shared contract.** `Sheets/*.jpg` → `Tools/extract_frames.swift` → `Walking Cat/Resources/Frames/{a_,b_}r<row>c<col>.png`, 8 rows × 6 columns per cat. Row meaning: 0 idle, 1 walk, 2 run, 3 sit, 4 sleep, 5 leap, 6 paw, 7 stretch. Both platforms read the same PNGs (Windows gets a copy next to the exe). Frames are looked up by name (`r3c2`), and `Action.clip` names a row plus the columns to play (an optional `intro` plays once first), so a sheet cut into more columns per row needs no code change — but reordering the rows still breaks both apps in the same way. Column 3 of the stretch row is the cat mirrored by mistake on the sheet; the clip skips it. A clip can also name how long each frame is held (`Clip.holds`); without it every frame lasts 1/fps, which is fine for a walk but makes a bite read as a flicker, so the bite holds its contact frame longer than its lift.

**`CatPet` is the whole behaviour.** One instance per cat, each owning a borderless, click-through window at `.statusBar` level:

- A 60 Hz `Timer` on the run loop (`tick`) advances the clip, moves, decides, and repositions the window. There is no display link and no idle path.
- Clicks never reach the window (`ignoresMouseEvents`); a global `NSEvent` monitor hit-tests `catRect` instead. Single click is deferred 0.3 s so the second click of a double click can cancel it and send the cat away instead. Holding the button down on the cat is a stroke (`stroke`): it sits, and dozes off after 6 s.
- `decide` runs every 2.5–6.5 s and picks idle/walk/trot/sit/play/stretch/zoom (zoomies)/stalk (creep, then pounce); a still mouse for 16 s makes it trot to a screen edge and sleep; a cursor moving faster than 450 pt/s triggers a chase 35% of the time (`chaseChance`).
- Cat attitude: a click gets a reaction 30% of the time (`attentionChance`); otherwise the cat glances over and carries on, and a social session is not interrupted. Double click (send away) always works.
- `step` wraps the cat from one screen edge to the other (endless runner) *except* while `pendingSleep`, when it stops at the edge. `floor(at:)` looks up the bottom of the display under the cat's x, so multi-display setups with different heights work.
- Away state (15–45 min) invalidates every timer, so the app does no work at all until the single wake timer fires or "Call the cat back".
- Cat-to-cat (`Social`): with two cats on screen, a decision can start greet / follow / play / leapfrog / parade / mirror (the same moves in sync) / bite. All but follow need both, so the starter calls `join` on the other; follow only changes the follower. A cat that finds the other asleep joins it in a `cuddle` (curl up beside it). `socialStep` runs after `decide` every frame and drives it; the session ends on its timer, or as soon as either cat is clicked, sent away, asleep, or chasing the cursor (`together(with:)` is the test). Distances go through `wrappedDx`, the short way round the edge-wrap.
- The mount-and-bite (`Social.bite`) is the one two-cat move with a stage machine, and the only one that puts a cat on top of the other. The biter (`isChaser`) walks up, coils low (`crouch`), leaps onto the other's back (`mount`, the leap row) and chomps at its neck (`bite`: row 6 columns 4-3, the head down on the neck and back up), while the other cat lies curled (`pinned`) and kicks (`kicked`) with every bite. The pair always face the same way, so the biter's head reaches the neck whichever side it came from; the biter's window is raised by the ride height (`orderFrontRegardless` puts it in front of the other cat's window). The offsets are fractions of the pinned cat's frame (`biteNeck`/`biteHead`/`biteRide`), because the two sheets are not laid out the same way.
- `jumpHeight`/`jumpDuration`/`jumpVX` are per-leap, so the same `jump` action serves a hop on the spot and a leapfrog vault; `roll` is the leap with the view turned right round (`PetView.rotation`).

**`BallToy.swift` is the ball the user throws** (`Walking Cat/BallToy.swift`; the Windows port has the same class in `DesktopCat.cs`). It lives in its own small window one level above the cats, so it can fly over the whole desktop at any height. The user grabs it with the mouse (a global `NSEvent` monitor hit-tests the ball; the drag is followed from the ball's own 60 Hz timer, so it stays smooth), and the throw velocity comes from the last few cursor samples. It falls under gravity, bounces off the floor and the walls of the desktop, and comes to rest on the floor of whichever display it is over.

The cats play with it (`BallPlay` in `CatPet`): they run after it, and when it is low enough and close enough they *dive* for it — the `dive` action is the paw row (Cocoa: columns 3-8-4-4, Mango: 4-3-3), and the contact frame starts at 0.18 s into the clip, which is exactly when the ball reaches the cat's nose. The cat slides forward so that its face lands on the ball, holds it in its mouth while it sits up, then bats it away again and goes after it. A cat gives up after three fetches.

The two anchors that make it line up (`ballFaceOffset`, `ballMouthFraction`) are the position of the nose in the contact frame and in the sitting frame, measured per sheet: the sheets draw the cats differently, so the numbers are not the same. If the frames are re-cut, they have to be measured again — the nose is the small pink patch just below and in front of the eyes.

The **Ball** menu (next to **Size**) sets the ball's size — Big / Small / Medium, which multiply the radius by 1.45 / 0.65 / 1 — and **Hide Ball** takes it off the desk (`showBall` and `ballSize` in `UserDefaults`, `ball.txt` on Windows). A bigger ball sits further forward (`ballForward`), so its near edge stays against the cat's nose instead of covering its face.

**`BirdToy.swift` is the wild bird** (`Walking Cat/BirdToy.swift`; the Windows port has the same class in `DesktopCat.cs`). It lives in its own small window one level above the cats and the ball, and it is drawn with CoreGraphics (there is no bird art): a body, a head, a beak and two wings that beat. It appears at any height on the display the *cats* are on (`spawnScreen`), wanders towards a new spot every second or two, hovers on the spot for a moment, and flies off the top of the display after eight to fourteen seconds. It mostly keeps to the band the cats can jump for, but it does climb out of reach and swoop along the floor. It tilts into its climb (`BirdView.bank`) and beats its wings harder when it is working.

The cats go after it (`BirdPlay` in `CatPet`): the first free cat spots the bird and runs at it (`hunt`), then leaps for it with the `jump` action when it is close enough (`leap`). The leap is aimed so the cat's reach lands where the bird is, and it bends in the air to follow the bird — the steering is done on the *reach*, not on the cat, or the paws overshoot by `reachForward`. A bird within `birdCatchRadius` of the reach is caught and eaten (`caught`, the `eat` action) and is gone for good; a bird that is out of reach is missed, and it shoots up and away (`bird.startle()`). The encounter lasts two or three seconds. The leap heights are in screen points and are *not* scaled with the cat — a small cat jumps the same height as a big one, it just has less to reach with.

While the cat is hunting, `move()` must not also step it: the walk/trot/run cases check `birdPlay == .none` for that, the same way they check `ballPlay == .none` for the ball.

The two anchors that make it line up (`reachForward`, `reachHeight`) are how far in front of the cat it reaches and how high off the floor that is, as fractions of the cat's frame: the cat catches the bird with its head, not its feet. If the frames are re-cut, they have to be measured again.

A bird that is eaten leaves a puff of feathers: the `feather` particle (`ParticleKind`), which drifts down and turns over as it falls. The other cat, if it is about, comes over and watches the first one eat instead of leaping at a bird that is already spoken for.

The **Bird** menu has **Show Birds** (the user's preference — `showBirds` in `UserDefaults`, `bird.txt` on Windows) and **Call a bird**, which brings one along at once. A bird only turns up when a cat is about to watch it: no cat on screen, no bird (`bird.hasAudience`).

**`main.swift` is only the menu.** It owns the `NSStatusItem`, the `CatChoice` (Cocoa / Mango / Both), and the scale. A second cat gets `targetOffset: 130 * scale` so the two don't stack on the cursor. State lives in `UserDefaults` (`catChoice`, `catScale`); Windows persists the choice in `cats.txt` next to the exe instead. It also owns the `BallToy`: `ball.onThrow` tells the cats a ball went flying, and each cat is handed the ball (`pet.ball`). The `BirdToy` is handed to the cats the same way (`pet.bird`).

**Windows build constraint.** `build.bat` uses the C# 5 compiler that ships with Windows, so `DesktopCat.cs` must stay inside C# 5 (no `nameof`, no string interpolation, no expression-bodied members). The `.csproj` (`LangVersion 5`, `net48`) exists only so `dist.sh` can cross-compile from macOS.

## Repo notes

- There is no `.gitignore`; `build/` (including the built binary and a copy of every frame) and `dist/` are tracked, so any build dirties the working tree.
- `Info.plist` at the repo root is the bundle's plist for both `build.sh` and the Xcode target (`GENERATE_INFOPLIST_FILE = NO`). `LSUIElement` is what keeps the app out of the Dock.
- The Xcode project is a folder-synchronized target named "Walking Cat" that produces `DesktopCat.app`; `build.sh` is the faster loop and is what the README documents.

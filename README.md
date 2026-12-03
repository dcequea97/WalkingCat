# Desktop Cat

A cat that lives on your desktop. It walks around the bottom of the screen,
runs after your cursor, jumps, stretches, plays, and curls up on the taskbar to
sleep. Click it and it reacts.

Everything is drawn from the sprite sheet in
`Gemini_Generated_Image_41s1jo41s1jo41s1.jpg` (8 rows × 6 columns, 48 frames),
cut into individual transparent PNGs at build time.

## Run it

```sh
./build.sh run          # build DesktopCat.app and launch it
./build.sh              # build only
```

Or open `Untitled Project.xcodeproj` in Xcode and press Run.

The cat has no window of its own: it is a background (menu bar) app, so it
never appears in the Dock and never takes focus. Quit it from the cat icon in
the menu bar.

## How it behaves

| Behaviour | Trigger |
|---|---|
| Walk / run | picks its own thing to do every few seconds |
| Chase the cursor | you move the mouse quickly, or click |
| Jump | it clicks on the cat, or the cursor is up in the air |
| Sit / play / stretch | idle behaviour, and after waking up |
| Sleep | you leave the mouse alone for a while — it trots to the edge and curls up |

Clicks pass straight through the cat to whatever is underneath, so it never
interrupts what you are doing. It draws above every window and the Dock, and
follows the cursor across displays.

## Layout

```
MyApp/main.swift      app entry point, menu bar item
MyApp/CatPet.swift    window, animation, and the behaviour state machine
MyApp/Resources/Frames  48 sprite frames (r<row>c<col>.png)
Tools/extract_frames.swift  cuts the sprite sheet into frames
```

### Re-extracting the frames

The sheet is not on a regular grid, so the tool finds the cell bounds from the
artwork itself, knocks the grey backdrop and its drop shadow out with a
border-connected flood fill (the cat's near-black outline, warm fur and blue
eyes all survive), and trims each frame:

```sh
swift Tools/extract_frames.swift <sheet.jpg> MyApp/Resources/Frames 0.7
```

The trailing number is the scale the frames are cut at; the cat is drawn
1:1 with those pixels, so it ends up roughly 120 points tall.

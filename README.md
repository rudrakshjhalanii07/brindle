<img src="docs/icon.png" width="128" alt="Brindle icon: a letter B with amber and dark streaks">

# Brindle

Hold right ⌘ and your Mac's trackpad becomes a control pad. Let go and it is a trackpad again.

![The pad while drawing a W, with a label reading Open WhatsApp](docs/pad-drawing.png)

Brindle is a native macOS menu bar app in Swift, with no dependencies to install.

## Why I made it

I liked the idea behind [ZincWolf Trackpad](https://zincwolf.app/trackpad): hold a key, and the trackpad turns into controls. It is a paid app, and I wanted something free for my own use, so I built my own version.

## What it does

While you hold right ⌘:

| Where | What happens |
|---|---|
| Left edge | Slide for brightness |
| Right edge | Slide for volume |
| Top left | Record the current window; press again to stop |
| Top middle | Play or pause |
| Top right | Screenshot of the full screen |
| Middle | Click and scroll as usual, or draw a shape |

| Draw | Action |
|---|---|
| Circle | Screenshot of an area |
| V | Show or hide the desktop |
| L | Lock the screen |
| M | Mute |
| W | Open WhatsApp |
| D | Open a private Safari window |

Choose what each button and shape does in **Settings**, from the menu bar icon. Recordings have no sound and are saved in `Movies/Brindle`.

![The settings window, with a preview of the pad showing how to draw a D](docs/settings.png)

## How it was built

**Reading a drawing.** A line is resized, evenly spaced and then checked against a few plain geometric rules, with no machine learning. A V is two straight strokes with a corner. A D is sharp on its left and round on its right. Unclear lines do nothing, and the pad names the shape before you lift your finger.

**Never trapping the pointer.** Brindle holds the pointer still while the pad is on, so any failure could leave someone stuck. While testing, I removed its Accessibility permission with the pad on, and the pad stayed on. macOS was still telling the running app that it had permission. Brindle now regularly tries to create a new input tap, which macOS refuses once permission is gone, and lets go of the pointer.

**Look.** "Brindle" is a streaked animal coat, so tapered streaks make up the icon and the level bars. The accent colour comes from your wallpaper. Black-and-white wallpapers give silver, and dark colours are lightened until they are easy to see.

![The pad in a teal theme while changing the volume](docs/pad-slider.png)

**Testing.** The gesture and colour rules do not depend on the Mac's interface, so they are tested on their own with more than 6,000 checks. Every shape is drawn at many sizes, tilts, proportions and speeds with a shaky hand, next to look-alikes that must do nothing. In 20,000 random scribbles, fewer than 2% were read as a shape, and 5 as the L that locks the screen.

## Credits, and what is new

**Inspired by [ZincWolf Trackpad](https://zincwolf.app/trackpad).** The hold-a-key idea, with edge sliders, buttons and drawn gestures, comes from there. Brindle uses none of its code, artwork or text, and is not connected with ZincWolf.

**Includes code from [Kinara](https://github.com/0x1p0/kinara) by 0x1p0, under the MIT licence.** `ThirdParty/MultitouchBridge` reads finger positions from the trackpad. Its licence is in [LICENSE-Kinara.txt](ThirdParty/LICENSE-Kinara.txt) and is also copied into the app.

**Written for Brindle:**

- the hold key, the pad's layout and the rules that keep normal clicks, scrolling and shortcuts working
- the shape reader, and the label that names a shape as you draw
- the pointer safety checks
- window recording, screenshots and the other actions
- colours taken from the wallpaper
- the settings window
- the name, icon and on-screen design

## What's next

These are designed or planned, and not built yet.

**A layout for each app.** The pad will change with the app in front. The first two layouts:

| Control | Safari | Spotify |
|---|---|---|
| Top left | Previous tab | Previous track |
| Top middle | New tab | Play or pause |
| Top right | Next tab | Next track |
| Circle | Reload the page | Repeat |
| W | Close the tab | Shuffle |
| V | Reopen the closed tab | Like the song |

- The edges, L, M and D stay the same in every app, so L always locks the screen.
- The pad will show the app's name, a label on each button, and the shapes that are different there.
- Settings will let you change each app's layout or turn it off. Every other app keeps the normal pad.

**A layout for each website.** In Safari, the pad will also be able to change with the site in the current tab. On YouTube, for example, the buttons could skip back, play or pause, and skip forward, with the circle for full screen.

- W and V will still close and reopen tabs on every site.
- Brindle will only compare the site's name with your list. It will not save the address or send it anywhere.
- Website shortcuts are often single letters, so Brindle will not send them while you are in a text box.

## Status

Version 0.2, tested on one MacBook running macOS 26.5. The sliders, buttons, all six shapes, window recording, wallpaper colours, the settings window, permission checks, and sleep and wake have all been tested by hand.

If you use tap to click, tapping a button may also click whatever is under the pointer.

## Licence

Brindle is free to use, change and share under the [MIT licence](LICENSE). The Kinara code in `ThirdParty` keeps its own [MIT licence](ThirdParty/LICENSE-Kinara.txt).

## Build it

You need macOS 14 or later and Apple's Command Line Tools. Window recording needs macOS 15.

    bash build.sh

Then allow Brindle under **Privacy & Security → Accessibility**. Recording windows also needs **Screen Recording** permission. Each new build has to be allowed again.

Run the checks:

    swiftc -O Sources/PadEngine.swift Sources/PadAction.swift Sources/Palette.swift Tests/main.swift -o /tmp/padtests && /tmp/padtests

Redraw the icon:

    mkdir -p /tmp/icon && cp tools/make-icon.swift /tmp/icon/main.swift
    swiftc Sources/Mark.swift /tmp/icon/main.swift -o /tmp/make-icon && /tmp/make-icon Resources/Brindle.icns docs/icon.png

Touch reading, brightness, showing the desktop and locking the screen use private Apple calls, so Brindle cannot go on the Mac App Store.

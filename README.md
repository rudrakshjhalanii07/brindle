# HoldPad 0.1 (working name)

Hold right ⌘ and the trackpad becomes a control pad. Let go and it is normal again.

- Left edge: brightness. Right edge: volume.
- Top row: previous, play/pause, next.
- Middle: a normal click. Two-finger gestures stay with macOS.

Build and open: `bash build.sh` (macOS 14 or later, Apple's Command Line Tools).

`Sources/PadEngine.swift` holds the gesture rules. Its sizes and speed are the numbers at the top of `PadLayout` and `PadEngine`.

Check the gesture rules:

    swiftc Sources/PadEngine.swift Tests/main.swift -o /tmp/padtests && /tmp/padtests

`ThirdParty/MultitouchBridge` is from Kinara (https://github.com/0x1p0/kinara), MIT licence. Keep its licence file in anything you ship.

Touch reading and brightness use private Apple frameworks, so this can be sold directly but not on the Mac App Store.

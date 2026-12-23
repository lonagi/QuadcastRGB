# Contributing

Bug reports, translations and code are all welcome. For anything bigger than a fix, open an issue first so we can agree on it before you spend an evening.

The repository holds two programs:

| Folder | What it is |
| --- | --- |
| `app` | QuadCast Light, the Mac app. Swift 6 and SwiftUI, no third-party packages |
| `modules`, `main.c` | quadcastrgb, the command line driver by Ors1mer. See [docs/DRIVER.md](docs/DRIVER.md) |

Changes to the driver itself are better sent to [the original project](https://gitlab.com/Ors1mer/QuadcastRGB), where all its users get them.

## Build and run

You need a Mac with Xcode 26 or newer.

```bash
cd app
swift run QuadCastLight --demo   # a pretend mic, no hardware needed
swift run QuadCastLight          # your real mic
swift run QuadCastLight --screenshots ~/Desktop/shots   # draws every screen and the pictures of the README
swift test
```

The demo does not touch USB or your sound settings, so it is the easiest way to work on the interface.

`swift run` starts a bare program without an app bundle. macOS then has no text to show when it asks for the microphone, and `quadcast://` links do not work. To test those, build the real app:

```bash
scripts/build-app.sh       # makes app/dist/QuadCast Light.app
scripts/check-app.sh       # starts it in demo mode and checks that it stays up
```

To make a disk image and a release, see [docs/RELEASING.md](docs/RELEASING.md).

## Where things are

| In `app/Sources` | What lives there |
| --- | --- |
| `GlowCore` | Scenes, effects and the rules for what the light shows. No USB, no sound, no interface |
| `GlowUSB` | Talks to the light. The protocol is described in [docs/PROTOCOL.md](docs/PROTOCOL.md) |
| `GlowAudio` | Gain, mute, input selection and the level meter, through CoreAudio |
| `GlowUI` | The windows, the menu bar item and the texts |
| `QuadCastLight` | Starts the app and connects the parts |

The interface knows the hardware only through the protocols in `GlowCore/Services.swift`. The demo mode and the tests use stand-ins for them.

An effect is a pure function of time in `GlowCore/EffectRenderer.swift`. The mic and the preview both call it, so a new effect shows up on both.

## Rules for code

- Swift 6 language mode, no warnings.
- It has to build with Xcode 26. Put newer APIs behind `#if compiler` and `#available`.
- New files start with `// SPDX-License-Identifier: GPL-2.0-only`.
- Add a test when you change behaviour that a test can check.
- Never block quitting, logging out or shutting down.

## Rules for texts

They apply to everything people read: the app, the README and the release notes.

- Use plain words and sentence case.
- Do not use long dashes, or dots as separators. Use a comma, a colon, a hyphen with spaces or two sentences.
- Every text exists in English and Russian, in `app/Sources/GlowUI/Resources`. If you do not speak one of them, write the other and say so in the pull request.

## If your mic is not recognised

Open an issue with the USB id of your mic. The bug report form shows how to find it. If the mic uses the same protocol, adding it is a small change, but somebody with that mic has to try it.

## Licence

The project is under GPL-2.0-only. By contributing you agree that your work is published under it.

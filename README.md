<div align="center">

<h1><img src="docs/images/cover.webp" alt="QuadCast Light: light and sound control for the HyperX QuadCast S on a Mac"></h1>

**The macOS port of the QuadCast RGB driver, with an app around it.**

Pick a light for the mic, see at a glance that you are muted, keep your gain where you left it.
Free, open source, no account. Unofficial, not made by HyperX or HP.

<a href="https://github.com/lonagi/QuadcastRGB/releases/latest"><img src="docs/images/download.webp" width="285" alt="Download for Mac"></a>

macOS 14.2 or newer, Apple silicon and Intel

[Install](#install) &nbsp;&nbsp;&nbsp; [Will it work with my mic?](#will-it-work-with-my-mic) &nbsp;&nbsp;&nbsp; [Questions](#questions) &nbsp;&nbsp;&nbsp; [По-русски](README.ru.md)

<img src="docs/images/hero.webp" width="900" alt="QuadCast Light switches scenes: the mic on the screen and the whole window take the colour of the light">

</div>

## Why

HyperX makes its light software, NGenuity, for Windows only. On a Mac the QuadCast S just runs through its rainbow. QuadCast Light gives you the light, and adds the sound controls that macOS hides or forgets.

## What it does

### Light that looks like you meant it

<img src="docs/images/light-split.webp" width="820" alt="The Light tab: a pink top and a blue bottom half, nine effects, colours, brightness and speed">

- Nine effects: solid, breathe, blink, cycle, wave, lightning, candle, aurora and a voice meter that follows how loud you speak.
- Eight scenes to start with. Change them, or save your own.
- The top and the bottom of the mic can show different lights.
- The mic on the screen shows the same light as the mic on your desk.
- Your light comes back by itself after sleep and after you plug the mic in again.

### A mic that tells you what is going on

<img src="docs/images/states.webp" width="820" alt="Three mics: blue with your light, red on air, dim white at the bottom when muted">

- **Muted:** the light changes, so you never talk to nobody again.
- **On air:** if you turn it on, the light changes while another app records from the mic, and QuadCast Light names the app.
- **Screen off:** the mic goes dark together with the display, if you like.
- The lights for muted and on air are yours to change.

### Sound that stays put

<img src="docs/images/sound.webp" width="820" alt="The Sound tab: mute, level meter, mic check, gain, headphone volume, push to talk">

- **Keep the gain here** stops Zoom, Chrome and others from turning your mic down.
- **Always use this mic on the Mac** keeps it selected when AirPods connect.
- **Check the mic** records five seconds and plays them back, so you hear what others hear.
- Mute, push to talk, headphone volume and hearing yourself. For mute, push to talk and the light you can set shortcuts that work in every app.

### Always one click away

<img src="docs/images/menu-bar.webp" width="340" align="right" alt="The menu bar window: mute, scenes, gain">

Mute, scenes and gain live in the menu bar. Close the window and forget about it.

No room in the Dock? Turn off "Keep in the Dock" in the settings, and the icon is there only while the window is open.

For Stream Deck, Shortcuts and scripts there are links:

| Link | What it does |
| --- | --- |
| `quadcast://scene/Campfire` | Shows a scene by its name |
| `quadcast://light/toggle` | Light on or off, also `on` and `off` |
| `quadcast://mute` | Mutes the mic |

There is no link that unmutes. Any web page can open a link, and none should be able to unmute your mic.

<br clear="right">

## Install

1. [Download](https://github.com/lonagi/QuadcastRGB/releases/latest) the file that ends in `.dmg` and open it.
2. Drag QuadCast Light to Applications.
3. Open QuadCast Light with the mic plugged in. There is nothing else to install.

### The first time, macOS will warn you

QuadCast Light is free and is not checked by Apple yet, so macOS stops it once. If the name of your file does not end in `-unsigned`, skip this.

1. Open QuadCast Light and close the warning. Do not move the app to the Trash.
2. Open System Settings, then Privacy & Security, and scroll down.
3. Next to the line about QuadCast Light click Open Anyway and confirm. macOS says the app may cause harm and asks for your Mac password, this is expected.

You need to do this once per version.

## Will it work with my mic?

| Microphone | Light | Sound |
| --- | --- | --- |
| HyperX QuadCast S, USB id `03f0:048c` | Yes, tested | Yes, tested |
| HyperX QuadCast S, other versions | Should work, not tried yet | Should work, not tried yet |
| HyperX DuoCast | Should work, not tried yet | Should work, not tried yet |
| HyperX QuadCast without the S | No | Not tried |
| HyperX QuadCast 2 and QuadCast 2 S | No | Not tried |

Have one that was not tried? Please [tell us how it went](https://github.com/lonagi/QuadcastRGB/issues/new/choose), good or bad.

## Questions

<details>
<summary><b>It says another app is controlling the light</b></summary>

<br>

Only one program can hold the light at a time. Usually it is `quadcastrgb`, the command line tool, perhaps started by a script when you log in. It has no window, so there is nothing to quit:

1. Open Activity Monitor, search for `quadcastrgb` and stop everything it finds. In Terminal, `killall quadcastrgb` does the same.
2. Click "Try again" in QuadCast Light.

If it comes back, at once or after a restart, a login script starts it. If QuadCast Light shows the button "Show the file", click it. Otherwise choose Go, then Go to Folder in Finder and enter `~/Library/LaunchAgents`. Delete the file with `quadcastrgb` in its name, log out and back in, then click "Try again".

</details>

<details>
<summary><b>The mic goes back to its own light when I quit QuadCast Light</b></summary>

<br>

QuadCast Light does not save the light in the mic, it keeps sending it. Closing the window is fine, only quitting stops it. Turn on "Open at login" in the settings and let QuadCast Light live in the menu bar. With a still light it uses next to no processor time.

</details>

<details>
<summary><b>There is no icon. How do I open or quit QuadCast Light?</b></summary>

<br>

With "Show in the menu bar" and "Keep in the Dock" both off, it works without an icon. Start QuadCast Light again from Applications or Spotlight and the window opens. To quit, press Command-Q while the window is open.

</details>

<details>
<summary><b>The icon stays in the Dock after I close the window</b></summary>

<br>

The yellow button only minimises the window, use the red one. If the icon still stays, macOS is showing it as a recent app. Turn off "Show suggested and recent apps in Dock" in System Settings under Desktop & Dock.

</details>

<details>
<summary><b>Why does it ask for the microphone?</b></summary>

<br>

For the level meter, the voice light and the mic check. Light, mute and gain work without it.

</details>

<details>
<summary><b>What happens to my voice and my data?</b></summary>

<br>

Nothing leaves your Mac. QuadCast Light saves no sound, has no account and no statistics. It goes online only when you click "Check for updates".

</details>

<details>
<summary><b>How do I remove it?</b></summary>

<br>

Turn off "Open at login", quit QuadCast Light and drag it to the Trash. Your scenes are in `~/Library/Application Support/QuadCast Light`, delete that folder too if you do not need them.

</details>

Something else? [Open an issue](https://github.com/lonagi/QuadcastRGB/issues/new/choose).

## For developers

The app is plain Swift and SwiftUI without dependencies. It talks to the mic through IOUSBHost and CoreAudio, needs no driver, no libusb and no admin rights.

```bash
git clone https://github.com/lonagi/QuadcastRGB.git
cd QuadcastRGB/app
swift test
swift run QuadCastLight --demo
```

`--demo` runs the whole app without a mic.

| Read this | If you want to |
| --- | --- |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Change something in the app or add a language |
| [docs/PROTOCOL.md](docs/PROTOCOL.md) | Know how the light of the mic works over USB |
| [docs/RELEASING.md](docs/RELEASING.md) | Make a release |
| [docs/DRIVER.md](docs/DRIVER.md) | Use `quadcastrgb`, the command line driver for **Linux**, BSD and macOS |

## Thanks and licence

QuadCast Light exists because [Ors1mer](https://gitlab.com/Ors1mer/QuadcastRGB) worked out how the light of the QuadCast S works and wrote `quadcastrgb`. This repository is a fork of that project, and the original driver is still in it.

Free software under [GPL-2.0-only](LICENSE). Not affiliated with HyperX or HP. HyperX, QuadCast, DuoCast and NGenuity are names of their owners.

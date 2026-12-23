# Changelog

What is new in QuadCast Light, written for people who use it. Newest version first.

## 2.0.2

- With "Keep in the Dock" off, Command-H no longer takes QuadCast Light out of the Dock and Command-Tab while its window is open.

## 2.0.1

- QuadCast Light can work without any icon: turn off both "Show in the menu bar" and "Keep in the Dock" in the settings. To open the window, start the app again from Applications or Spotlight. To quit, open the window and press Command-Q.
- When it opens at login, the window stays closed.

## 2.0.0

The first version of the Mac app. It starts at 2.0.0 because the 1.x versions in this repository belong to the command line driver.

QuadCast Light is a Mac app for the HyperX QuadCast S: it controls the light and the sound of the mic, and works without NGenuity or Windows.

### Light

- Nine effects: solid, breathe, blink, cycle, wave, lightning, candle, aurora and a voice meter that follows how loud you speak.
- Eight ready-made scenes, from Studio red to Northern lights. Change them, save your own and switch with one click.
- The top and the bottom of the mic can show different lights.
- The mic on the screen looks like a QuadCast S and shows the same light as the mic on your desk, at the same moment.
- The light comes back by itself after sleep or after you plug the mic in again.

### Reactions

- See that you are muted: the mic changes its light.
- See that you are on air: turn it on under Reactions, and the light changes while another app records from the mic. QuadCast Light also tells you which app it is.
- The light can go off when the screen sleeps or locks.

### Sound

- Mute, gain, headphone volume and "Hear yourself", with a live level meter.
- "Keep the gain here" stops Zoom, Chrome and other apps from turning your mic down.
- "Always use this mic on the Mac" keeps it selected when AirPods connect.
- Mic check: record five seconds and listen to yourself. Nothing is saved.

### Everywhere else

- A menu bar icon with the controls you need most.
- Global shortcuts for mute, push to talk and the light.
- `quadcast://` links for Stream Deck and Shortcuts. For safety there is no link that unmutes the mic.
- English and Russian.

### Good to know

- Needs macOS 14.2 or newer. Works on Apple silicon and Intel.
- Tested on a QuadCast S with USB id 03f0:048c. Other QuadCast S versions and the DuoCast should work, but have not been tried yet. QuadCast 2 and QuadCast 2 S are not supported.
- Only one program can control the light. Stop quadcastrgb before you start QuadCast Light.
- QuadCast Light does not save the light in the mic, it keeps sending it. When you quit QuadCast Light, the mic goes back to its own light. Closing the window is fine, the light stays.
- QuadCast Light is free, has no account and collects no data. It goes online only when you press the button that checks for updates.

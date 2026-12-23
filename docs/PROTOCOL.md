# How the light of a QuadCast S works over USB

[Ors1mer](https://gitlab.com/Ors1mer/QuadcastRGB) worked out this protocol for quadcastrgb. This page describes it in words and adds what we measured on a real mic for QuadCast Light. HyperX and HP have not published any of it.

## Two USB devices in one mic

A QuadCast S shows up as two devices with the same name:

| Device | USB id on our mic | Purpose |
| --- | --- | --- |
| Sound | 03f0:0d8b | An ordinary USB sound card. macOS drives it by itself |
| Light | 03f0:048c | Takes colours. macOS attaches no driver to its interface 0 |

Because interface 0 is free, a program can open it without administrator rights and without an entitlement. Only one program can hold it at a time.

HyperX changed the id between batches. These ids are known to use the same protocol:

| Light id | Mic | Tested with QuadCast Light |
| --- | --- | --- |
| 03f0:048c | QuadCast S | Yes |
| 0951:171f | QuadCast S | No |
| 03f0:0f8b | QuadCast S | No |
| 03f0:028c | QuadCast S | No |
| 03f0:068c | QuadCast S | No |
| 03f0:098c | DuoCast | No |

The untested ones come from quadcastrgb. QuadCast 2 and QuadCast 2 S use a different protocol and do not work.

## One frame

A frame sets the colour of both halves. It is two control transfers of 64 bytes each, a header and then the data, both with the same setup:

| Field | Value | Meaning |
| --- | --- | --- |
| bmRequestType | 0x21 | To the device, class request, for an interface |
| bRequest | 0x09 | HID Set_Report |
| wValue | 0x0300 | Feature report, number 0 |
| wIndex | 0 | Interface 0 |
| wLength | 64 | |

Header:

| Byte | Value |
| --- | --- |
| 0 | 0x04 |
| 1 | 0xF2 |
| 8 | 0x01, the number of data packets that follow |
| all others | 0 |

Data:

| Byte | Value |
| --- | --- |
| 0 | 0x81, a colour follows |
| 1, 2, 3 | Red, green and blue of the top half |
| 4 | 0x81, a colour follows |
| 5, 6, 7 | Red, green and blue of the bottom half |
| all others | 0 |

For example, a red top and a blue bottom:

```
04 F2 00 00 00 00 00 00 01 00 ... 00
81 FF 00 00 81 00 00 FF 00 00 ... 00
```

## Keeping the light on

The mic does not remember a colour. It shows what it is told only while frames keep coming, and goes back to its factory rainbow soon after they stop. So a solid colour also has to be sent over and over, and every effect is computed on the Mac.

- quadcastrgb waits 55 ms between frames.
- A frame takes 1.6 to 2.4 ms on our mic, 5 ms at worst.
- 50 frames a second ran without errors.
- Nothing is stored in the mic. Unplug it and it starts with the rainbow again.

## Sleep and unplugging

When the Mac sleeps or a USB hub resets, the mic leaves the bus and comes back as a new device. The old handle is dead and every transfer on it fails. The program has to notice, find the device again and open it again. A program that does not do this leaves the mic in rainbow mode after the first sleep.

## Where this is in the code

- Packets: `app/Sources/GlowCore/LightPackets.swift`
- Opening the device, sending and reconnecting: `app/Sources/GlowUSB`
- The original in C: `modules/devio.c`

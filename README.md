# Corne Overlay

A small macOS menu bar app that shows the keys of the active [Miryoku](https://github.com/manna-harbour/miryoku) layer on screen while you type on a Corne (crkbd) split keyboard.

When you hold a layer key, for example Space for the Nav layer, the overlay switches to that layer right away and marks the key you are holding. This helps you learn a layered 36-key layout without looking at the keyboard.

![Overlay showing the Base layer](docs/screenshots/base.png)

## Screenshots

One screenshot per layer. While a layer key is held, the overlay shows that layer and outlines the held key in white ("gehalten" = held). Grey keys marked "2× tippen" (tap twice) switch the base layer or enter the bootloader.

| | |
|---|---|
| **Nav** (hold Space) | **Mouse** (hold Tab) |
| ![Nav layer](docs/screenshots/nav.png) | ![Mouse layer](docs/screenshots/mouse.png) |
| **Media** (hold Esc) | **Button** (hold Z or /) |
| ![Media layer](docs/screenshots/media.png) | ![Button layer](docs/screenshots/button.png) |
| **Num** (hold Backspace) | **Sym** (hold Enter) |
| ![Num layer](docs/screenshots/num.png) | ![Sym layer](docs/screenshots/sym.png) |
| **Fun** (hold Delete) | |
| ![Fun layer](docs/screenshots/fun.png) | |

## How it works

While a layer key is only being held, a keyboard sends nothing to the computer. That is why the app cannot work out the active layer on its own. The keyboard firmware reports it instead:

- **Firmware:** On every layer change, QMK sends the active layer over Raw HID (usage page `0xFF60`, usage `0x61`). The code is in [`miryoku_overlay.c`](https://github.com/MarcelSkalski/miryoku_qmk/blob/miryoku/users/manna-harbour_miryoku/miryoku_overlay.c) in a fork of `miryoku_qmk`.
- **App:** Sends a heartbeat to the keyboard every second and draws the layer the keyboard reports. The keyboard only sends layer changes while heartbeats arrive, so typing is not slowed down when the app is not running.

The overlay therefore needs the patched firmware. With stock Miryoku firmware the app shows "nicht verbunden" ("not connected"). You can still look at the layers with *Layer-Vorschau* (layer preview) in the menu.

## Requirements

- macOS 13 or later.
- A Corne (crkbd rev1) running Miryoku QMK with the Raw HID layer reporting, see [the firmware fork](https://github.com/MarcelSkalski/miryoku_qmk).
- Xcode Command Line Tools (Swift 5.9 or later), to build the app.

## Build and run

```bash
./build-app.sh
open KeyboardOverlay.app
```

`build-app.sh` builds the release binary and wraps it in `KeyboardOverlay.app`. The app is a menu bar app (⌨︎) without a Dock icon. It is signed ad hoc. On another Mac, open it the first time with right-click → *Open*.

The app is built for the architecture of the Mac it is built on.

## Usage

- **Move:** drag the overlay anywhere.
- **Resize:** drag the grip in the bottom-right corner. It appears while the mouse is over the overlay.
- **Menu bar (⌨︎):**
  - *Immer anzeigen* (always show) or *Nur beim Halten eines Layers* (only while a layer is held).
  - Size and opacity.
  - *Fixieren* (lock): the overlay ignores the mouse and clicks pass through.
  - Reset position and size.
  - Layer preview.

Clicking the overlay does not take keyboard focus away from the app you are typing in. Position, size and settings are saved.

The labels in the app are in German.

## Keymap

The layers are defined in [`Sources/KeyboardOverlay/Keymap.swift`](Sources/KeyboardOverlay/Keymap.swift). They match Miryoku's defaults:

- Colemak-DH base.
- QWERTY extra layer.
- Default nav layer.
- Home row mods in the order GUI, Alt, Ctrl, Shift.

If your Miryoku build uses other options, for example QWERTY alphas or the flipped layers, change this file to match. The layer numbers must match `MIRYOKU_LAYER_LIST` in the firmware.

## Protocol

32-byte Raw HID reports. Bytes 0–1 are always `'M' 'O'`, byte 2 is the protocol version (`1`), byte 3 is the command.

| Direction | Command | Payload |
|---|---|---|
| host → keyboard | `0x01` hello / heartbeat | byte 4: host OS (`1` = macOS) |
| keyboard → host | `0x02` layer state | bytes 4–7: `layer_state`, bytes 8–11: `default_layer_state` (uint32, little endian); byte 12: highest active layer |

The firmware uses the host OS byte to choose the clipboard shortcuts (⌘ on macOS, Ctrl on Windows and Linux). An app for another OS must not send `1`.

## Project layout

```
Package.swift
build-app.sh                  builds KeyboardOverlay.app
docs/screenshots/             README images
Sources/KeyboardOverlay/
  main.swift                  app, overlay window, menu
  OverlayView.swift           SwiftUI drawing of the keyboard
  Keymap.swift                Miryoku layers
  HIDLink.swift               Raw HID connection to the keyboard
```

For a quick look without a keyboard, `.build/release/KeyboardOverlay --render <dir>` writes one PNG per layer.

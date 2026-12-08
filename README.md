# Nape Pro Trackball Lock

**Push-to-move for the Keychron Nape Pro.** The trackball moves the cursor only while you hold a key. Your other mice keep working as usual.

> Unofficial. Not affiliated with or endorsed by Keychron.

## Why

The Nape Pro is designed to sit right below the spacebar, so you can move the cursor without leaving the typing position. The catch: while typing, your thumb keeps brushing the ball, and the cursor drifts away from where you were working.

Neither the firmware nor Keychron Launcher has an option to turn the trackball off. This script fixes it on the PC side.

## Features

- **Blocks only the Nape Pro.** Other mice and touchpads are not affected.
- **Push-to-move.** Hold the activation key (default: Right Ctrl) to move the cursor with the trackball.
- **Keyboard clicks.** While holding the activation key, `F` / `J` = left click (hold to drag), `D` / `K` = right click.
- **No driver.** Pure AutoHotkey v2 script. Exit it and everything is back to normal.
- **One-time setup.** Roll the trackball for 5 seconds on the first run and the script remembers your Nape Pro.
- **Safeguards.** Auto-unlocks on administrator windows, recovers from stuck keys, and turns itself off if something unexpected happens.

## Requirements

- Windows (tested on Windows 11)
- [AutoHotkey v2](https://www.autohotkey.com)
- [Keychron Launcher](https://launcher.keychron.com), to assign a keycode to a Nape Pro button

## Setup

### 1. Assign the activation key in Keychron Launcher

Assign the **Right Ctrl** keycode to any Nape Pro button (e.g. `M1`).

> **Do not use "Scroll Lock".** On the Nape Pro, the firmware handles it internally (it toggles trackball scroll mode) and never sends it to the PC.
>
> **Do not use "Pause" either.** Windows cannot reliably tell whether it is being held.

The settings are saved on the Nape Pro itself, so you only need to do this once, even if you use several computers.

### 2. Run the script

1. Install AutoHotkey v2.
2. Save `nape_rawinput_lock.ahk` in a folder you will keep, and double-click it.

### 3. Register your Nape Pro

On the first run, a tooltip asks you to roll the trackball for about 5 seconds.

- Roll **only the Nape Pro**. Don't touch any other mouse during that time.
- The script identifies the device that moved the most as your Nape Pro, and saves its hardware ID to `nape_rawinput_lock.ini` in the same folder.

Done. From now on, the Nape Pro moves the cursor only while the activation key is held.

> If you connect the Nape Pro in different ways (2.4 GHz receiver / Bluetooth / USB-C), each connection has a different hardware ID. Register once per connection type from the tray menu. Changing USB ports does not matter.

### 4. (Optional) Start automatically

Press `Win + R`, type `shell:startup`, and put a **shortcut** to `nape_rawinput_lock.ahk` in that folder. Keep the original file where it is.

## Usage

| Action | How |
|---|---|
| Move the cursor with the trackball | Hold the activation key (Right Ctrl) and roll |
| Left click / drag | Hold the activation key, press `F` or `J` (hold to drag) |
| Right click | Hold the activation key, press `D` or `K` |
| Shift-click / Ctrl-click | Also hold `Shift` or **left** `Ctrl` |
| Turn the lock on/off | `Ctrl + Alt + Shift + L` |
| Register again / reset / reload / exit | Tray icon menu |

When you release the activation key, `F` `D` `J` `K` type normally again.

## Configuration

Edit the settings block near the top of the script, then choose **Reload** from the tray menu.

| Setting | Default | Description |
|---|---|---|
| `ENABLE_KEY` | `"SC11D"` | Activation key, as a scan code. `SC11D` = Right Ctrl |
| `LEFT_CLICK_KEYS` | `["SC021", "SC024"]` | Keys for left click (F, J) |
| `RIGHT_CLICK_KEYS` | `["SC020", "SC025"]` | Keys for right click (D, K) |
| `MIDDLE_CLICK_KEYS` | `[]` | Keys for middle click, e.g. `["SC022", "SC023"]` (G, H) |
| `NAPE_HOLD_MS` | `150` | How long blocking continues after the Nape Pro stops moving (ms) |
| `FIX_LEAK` | `true` | Put back tiny movement that slips through before blocking starts |
| `LEARN_MS` | `5000` | Registration time (ms) |
| `RUN_AS_ADMIN` | `false` | Restart as administrator, so the lock also works on admin windows (UAC prompt on every start) |

Keys are matched by **scan code**, so they work the same regardless of keyboard layout or IME state.

## How it works

1. The script registers for **Raw Input**, which tells it which device each mouse movement comes from.
2. Normally nothing is blocked, so other mice move the cursor directly without going through the script.
3. As soon as movement from the Nape Pro arrives, the script blocks physical cursor movement. If a tiny bit of movement reached the cursor before blocking kicked in, it puts the cursor back.
4. While blocking, movement from other mice is re-sent with `SendInput`, so they keep working even if you use both at the same time.
5. When the Nape Pro has been quiet for `NAPE_HOLD_MS`, blocking stops.
6. While the activation key is held, nothing is blocked.

## Troubleshooting

**The trackball scrolls instead of moving the cursor, and the button toggles.**
You assigned "Scroll Lock" in Launcher. Use Right Ctrl (or another regular keycode) instead. See [Setup](#1-assign-the-activation-key-in-keychron-launcher).

**Pressing the button opens a Hanja conversion window (Korean layout).**
The script is not running, or it did not catch the key. On some Korean keyboard settings, Right Ctrl acts as the Hanja key. The script matches it by scan code (`SC11D`), so this should not happen while the script is running.

**I updated the script but nothing changed / it behaves oddly.**
Deleting or overwriting the file does not stop a running script. Exit it from the tray menu first, replace the file, then run it again.

**The lock does not work on Task Manager or other admin windows.**
That is intentional: a non-admin script cannot re-send movement to admin windows, so it unlocks there instead of freezing other mice. Set `RUN_AS_ADMIN := true` if you need it.

**Other mice move twice as far in some games.**
Programs that read Raw Input directly can see both the original movement and the re-sent one while the Nape Pro is moving. Turn the lock off with `Ctrl + Alt + Shift + L` while using them.

**Registration failed.**
Roll the trackball continuously for the whole 5 seconds, then try again from the tray menu.

**Why not a driver-based approach (e.g. Interception)?**
Kernel input drivers can block a specific device more directly, but a bug or a device-count limit can leave your keyboard or mouse unusable until a reboot. This script stays in user mode: if anything goes wrong, exiting it restores everything.

## Privacy

- The script reads mouse input to tell devices apart and watches a few keys (the activation key, click keys, and the toggle hotkey).
- It does not log, store, or send any input anywhere.
- `nape_rawinput_lock.ini` contains only your Nape Pro's hardware ID (e.g. `VID_3434&PID_D026&MI_00`).

## Limitations

- Tested on Windows 11 with the Nape Pro connected through the 2.4 GHz receiver. Other setups (Bluetooth, multiple monitors with different scaling, touchpads, high polling rate mice) have not been tested much yet. Reports are welcome.
- Windows only (AutoHotkey). macOS and Linux would need a different tool.
- While the script runs, the activation key is consumed by the script. With the default setting, Right Ctrl cannot be used for shortcuts (use left Ctrl).

## License

[MIT](LICENSE)

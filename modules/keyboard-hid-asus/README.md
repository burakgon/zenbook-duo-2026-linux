# keyboard-hid-asus

Makes the detachable keyboard's backlight, Fn keys, Fn-lock and mic-mute LED work over USB and Bluetooth, and stops the keyboard's battery reports from pressing hotkeys.

## The problem
- The keyboard backlight never changes, most Fn keys do nothing over USB, and the mic-mute LED never lights.
- The keyboard (`0b05:1cd7` docked over USB, `0b05:1cd8` over Bluetooth) is not in the `hid-asus` ID table of any released kernel up to 7.4, so it falls back to `hid-generic`.
- Even when bound, stock `hid-asus` sends 64-byte feature reports; this keyboard expects 16 bytes and times out (`-110`). The hotkey report `0x5a` is also declared in a form `hid-asus` cannot map to keys.
- The keyboard reports its battery in that same hotkey report, `5a 3d <percent> <status>`: over Bluetooth each time the level changes by 1%, docked only once it is full. Read as hotkeys, the percentage presses the key with that code until the next report: 95% ScreenXpert (`KEY_PROG2`), 53% display off, 32% brightness up, 16% brightness down.

## What it changes
- Installs the `dkms` package if it is missing.
- Registers and builds the DKMS package `zenbook-duo-hid-asus` version `1.8` (source copied to `/usr/src/zenbook-duo-hid-asus-1.8`), installed to `/updates/dkms`. It adds the Duo IDs (the touchpad stays on `hid-multitouch`), clamps feature reports to the device's report length, rewrites the `0x5a` hotkey descriptor, and adds the missing Duo key codes.
- Three sources, picked by kernel series (`dkms/select-source.sh`):
  - 7.4 and later: the `hid-asus` that is queued upstream for 7.5 (from linux-next), which supports the Duo keyboards, plus the additions below.
  - 7.2.x and 7.3.x: those kernels' own `hid-asus` plus the Duo changes.
- Additions that upstream does not have: Fn-lock off when the keyboard connects (over USB the top row starts as F-keys), the handshake again after the touchpad is set up and after a resume, the mic-mute LED, and the battery report filter.
- Drops the battery report before it reaches the hotkeys. The battery level on the desktop comes from BlueZ, which reads the keyboard's GATT Battery Service as soon as it connects over Bluetooth; UPower lists it as a keyboard and the Plasma battery applet shows it. The driver registers no battery of its own: the hotkey report carries no level until the next 1% change, and UPower hides BlueZ's entry while a kernel battery exists for the same keyboard.
- On 7.4 and later, Fn+F switches the power profile: it sends the "Battery" key, which Plasma binds to *Switch Power Profile*. The upstream driver switches the kernel's shared platform profile instead, which has no quiet mode up to 7.4 and leaves power-profiles-daemon with a different profile.
- It is built only for kernels whose headers are installed.
- Reloads `hid_asus` and rebinds the keyboard's ASUS control interface right away, so no reboot is normally needed (reboot if the backlight still does not respond).

## Check
```sh
./duo status keyboard-hid-asus
cat /sys/class/leds/asus::kbd_backlight/brightness   # 0-3
upower -i "$(upower -e | grep keyboard_dev)" | grep percentage   # over Bluetooth
```

## Undo
`sudo ./duo revert keyboard-hid-asus`, then reboot. The `dkms` package stays installed.

## Notes
- Kernels: 7.2 and later. A series newer than the newest source builds from that one; if the kernel's HID interfaces change and the build fails, `system-health` tells you.
- Upstream: Duo support is queued for 7.5 (`fb66c26fe9ae`, `278233f63fc9`, `934f445a7a2f`, `9c7029661fe3`, `a2162a1521a0`, `62fc76876294`, `7e803b410c1b` in linux-next). It has no mic-mute LED, Fn-lock or battery report filter, so this module still helps on 7.5: without the filter the battery percentage presses hotkeys over Bluetooth.
- Tested on 7.4.0 docked over USB: backlight, mic-mute LED, key map. Bluetooth was last tested with version 1.6 on 7.3.
- Over Bluetooth the keyboard must be paired first; after that the backlight and keys work detached too.
- The Copilot, MyASUS (`KEY_PROG1`), ScreenXpert (`KEY_PROG2`), F13 and screen-swap (`KEY_F19`) keys have no action assigned; you can bind them in System Settings > Shortcuts.

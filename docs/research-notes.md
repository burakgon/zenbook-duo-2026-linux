# Research notes and upstream references

Upstream sources the modules in this repo rely on, collected on 2026-10-04 and updated on 2026-12-27 (kernel 7.4). Their status will change over time, so re-check them after kernel updates. Findings and measurements are in [`hardware-report.md`](hardware-report.md).

## Audio

- `ca02ffd4975c` soundwire: dmi-quirks: Disable ghost Realtek on Asus Zenbook Duo (Charles Keepax, 2026-07-20). In 7.3-rc1, no stable tag. → `audio-ghost-rt722`
- `86c8360c97f6` ASoC: cs35l56: Add DAI for SDCA OT25 stream (Richard Fitzgerald, 2026-10-05), patch 1 of a pair whose patch 2 is `4b7f393a01f8` ASoC: sdw_utils: Switch CS35L56/57/62/63 to use OT25 DAI. Both are in 7.3. 7.2.11 backported only patch 2 (`Fixes:` tag), so `sof_sdw` waits for `cs35l56-ot25` and the card never registers. Reported on the stable list on 2026-10-16 (Galaxy Book6 Pro, CS35L57); patch 1 was queued for 7.2.12 on 2026-10-17. → `audio-cs35l56-ot25`

## Display (xe)

- DSB poll error / VRR DC balance: xe #8564, #9253, #9296, #9385, #8556, #9258. Root cause: 555819270707 (v7.0). Fix: `c034e8a46e4c` drm/i915/vrr: Disable DC balance by default (mainline 2026-10-03, 7.3-rc6, `Cc: stable # v7.0+`); adds the `xe.enable_dc_balance` parameter (default 0).
- Partial DSB fixes (in 7.3-rc5, not in 7.2.y): f7140c7cef30, 4a68c7516c57, b201029ca695.
- In 7.4: Panel Replay fixes for cursor updates and the update area ("psr: Flush on cursor update also when not using Selective Fetch", "psr: Don't clip plane state destination rectangle", "display: Add enabled pipe planes into state for selective fetch", "psr: Clear selective fetch area when duplicating plane state", …). They may also cure the ghost cursor. → `display-psr-et-off`
- DMC v2.38 (linux-firmware 38999bf6, 2026-12-09, first in 20261224): Panel Replay timeouts, #10013. v2.36 is 830ba56b (2026-05-22). → `display-dmc-firmware`
- 6 bpc vs DSC: v1 of "prefer DSC" was rejected; the merged 22931a311193 (7.3-rc1) only covers DP→HDMI. KWin HDR forces DSC. Risk: #8923.
- eDP-2 / PHY B: #7764, #8392, #9196 ("PHY B failed to request refclk"). Fix: `b8c29d1e64a` drm/i915/ptl+: Fix TypeC detection for eDP on port B (Imre Deak, 2026-10-29), in 7.4, 7.3.8 and 6.18.67. → `display-edp2-tcss` on older kernels
- HDR with Panel Replay: #9692 (PTL, BT.2020 PQ: frozen picture, new frames at 30 Hz), open.

## Keyboard (hid-asus)

- IDs: UX8406MA 0x1b2c/0x1b2d, UX8406CA 0x1bf2/0x1bf3, **UX8407AA 0x1cd7 (USB) / 0x1cd8 (BT)**.
- Pisati/Leivenzon/Jones series: the first version (2026-05-13) was picked up into hid.git and dropped the same day due to a build failure. The new one is in linux-next for 7.5: `fb66c26fe9ae` (IDs), `278233f63fc9` (report descriptors), `934f445a7a2f` (hotkeys), `9c7029661fe3` (hid-input on the hotkey interface), `a2162a1521a0` (profile key), `7e803b410c1b` (device names), and `62fc76876294` (no feature reports larger than declared). Not in it: mic-mute LED, Fn-lock, battery report filter. → `keyboard-hid-asus`
- Protocol (report 0x5a, 16 bytes): handshake `5A "ASUS Tech.Inc." 00`, backlight `5A BA C5 C4 LL` (0-3), Fn-lock `5A D0 4E 01/00`.
- Fn codes: 0x10/0x20 brightness, 0xc7 keyboard backlight, 0x7c microphone, 0x6a ScreenPad, 0x9c display switch, 0x86 MyASUS, 0x5f ScreenXpert.
- The keyboard falls back to F-key mode while the touchpad is being configured: the handshake must be repeated about 2 s after probe.
- Already merged: asus-nb-wmi UX8407AA `key_wlan_event = ASUS_WMI_KEY_IGNORE` (2997606dd177, 7.1).

## Touchscreen

- raydium_i2c_ts: there is no upstream patch that makes it skip HID-over-I2C devices. Precedent: 65299e8bfb24 "Input: elants_i2c - do not bind to i2c-hid compatible ACPI instantiated devices" (`_CID` + HID `_DSM` check). Related Oops reports: Muhammad Bilal (2026-07-28), Pooyan Azad v2 (2026-09-28).

## ISH

- loader.c search order (7.0+, family support 043251b2dd1c): CRC32 combinations of vendor/family/name/sku. On this machine: ASUS=59b8d9f2, "Zenbook Duo"=f26dba0f, "Zenbook Duo UX8407AA"=c68ec386, SKU ""=00000000.
- ASUS package: SensorHub_DCH_Intel_Z_V5.8.62.0_48536.exe (SHA-256 735a2915…), image `AsusSign_ishS_SI_CommonPTL_5.8.1.7779_V0018.bin` (SHA-256 e031f54f…). linux-firmware has no ASUS image.

## asus-wmi

- Screenpad mask fix: Denis Benato's series (159e956fd4f9, 341b4769f5cf, 99215e618ff2, 854be60ed0e9 in pdx86); on 7.4 the value is right. The device is meaningless on the Duo (asusctl #25).
- Platform profile: `995c3787255d` thermal: intel: int340x: Add 'quiet' to hidden choices of SoC power slider (2026-12-11, for 7.5). The shared profile then reaches asus-wmi's quiet mode. → `power-profile-sync`
- asus-armoury: no Zenbook (UX) model is in its table. The DSDT does not implement the PPT WMI IDs (0x001200A0/A3) anyway; power limits are managed through DTT/RAPL.

## KDE

- Brightness with two internal panels: KDE bug 525717 (PowerDevil exposes both backlights as one "Built-in Screen"). Workaround: KWin `allowSdrSoftwareBrightness=false` for eDP-2. → `desktop-kde-duo`
- Touchpad acceleration: KWin MR 6937 (custom curves), milestone 6.9, still open on 2026-12-27. → `touchpad-accel`
- HDR: libdisplay-info 0.4.0 (7324cca/73ec53d, 2026-07-23; in Arch now) parses the CTA-861 block embedded in DisplayID 2.0 that carries the panel's HDR metadata; 0.3.0 does not.

## Community

- scrambletools/zenbook-duo-omarchy (UX8407AA, Hyprland), alesya-h (UX8406MA), Fmstrat (UX8406CA), zakstam (Rust, USB+BT backlight), therealarnold666 (xe PHY B patch); tracking issue: OpenGamingCollective/asusctl#25.
- Bluetooth: the keyboard gets a new address every time it enters pairing mode. Pair from the laptop side: `bluetoothctl scan le` → pair/trust/connect. Pairing mode is F11/the Bluetooth key; the passkey is typed on the keyboard.

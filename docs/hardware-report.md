# ASUS Zenbook Duo 2026 (UX8407AA) on Linux — hardware report

Initial scan: 2026-10-04 on `7.3.0-rc5-1-cachyos-rc`. Boot logs from `7.2.9-1-cachyos` (three boots) were also analysed. Later measurements (2026-10-04/05) were taken on 7.2.9. The review for kernel 7.4 and BIOS 311 (2026-12-27/28) is in [section 3.10](#310-kernel-74-and-linux-firmware-20261224-2026-12-27); it says which of the fixes below are still needed.

Raw data (ACPI tables, the DTT data vault, a thermald dump) lives in `hardware-scan/`. To regenerate it: `./duo scan --acpi`.

Upstream commits, bug numbers and patch series referenced here are collected in [`research-notes.md`](research-notes.md).

## 1. Hardware summary

| Component | Model | Driver | Status (7.3-rc5) |
|---|---|---|---|
| CPU | Core Ultra X9 378H (Panther Lake-H, 4P + 8E + 4LP-E, 16C/16T, max 5.0 GHz) | intel_pstate (HWP/EPP), hybrid capacity scaling | ✅ |
| iGPU | Arc B390 (Xe3, 8086:b080), display ver. 30 B0, DMC 2.36, GuC 70.72.1 | xe | ⚠️ DSB/PSR errors |
| NPU | Intel NPU 5 (8086:b03e) | intel_vpu, fw 2026-08-20 | ✅ |
| Displays | 2× BOE NB140B9M (T01 top / T02 bottom), 14", 2880×1800, 48–144 Hz VRR, 10-bit, HDR (BT.2020 PQ), 500 nits (full screen), 1060 nits (10% window), OLED | xe eDP-1 / eDP-2 | ⚠️ 6-bit output by default (section 3.1.3) |
| Touchscreen (top) | Raydium HID-over-I2C, ACPI TPL0 `RAYD0001` (`_CID PNP0C50`) | **wrong: raydium_i2c_ts** | ❌ dead + Oops |
| Touchscreen (bottom) | Raydium 2386:8C06, ACPI TPLX `RAYD0002` | i2c_hid_acpi + hid-multitouch (+ stylus) | ✅ |
| Keyboard (docked) | Primax 0b05:1cd7 (USB via pogo pins), 0b05:1cd8 in Bluetooth mode | **hid-generic** (+ touchpad: hid-multitouch) | ⚠️ no backlight and no ASUS Fn keys |
| ASUS HID (I2C) | ACPI HPTC, 0b05:1b4c, vendor page 0xff31, report 0x5a | hid-generic | ❓ function not yet known |
| Sensor hub | Intel ISH (8086:e445) → accelerometer, ALS, hinge | intel_ish_ipc | ❌ firmware → ✅ (module applied) |
| Camera | ASUS FHD (13d3:52b9) UVC: 1080p RGB + 640×400 IR + HID "prox/attention" sensor | uvcvideo, hid-sensor-prox | ✅ (IR/Hello: to do) |
| Audio | SOF PTL + SoundWire: 2× CS35L56 amplifiers (link 2), CS42L43 codec (link 3) | sof-audio-pci-intel-ptl, sof_sdw (function topologies) | ✅ 7.3 / ❌ 7.2.9 |
| Wi-Fi | Intel BE201 (Wi-Fi 7, 320 MHz, MLO), fw 107 | iwlwifi + iwlmld | ✅ (6 GHz/320 MHz, 3.8 Gbps) |
| Bluetooth | Intel CNVi (btintel_pcie), fw 214-29.26 | btintel_pcie | ✅ |
| Storage | Micron 2600 2 TB (DRAM-less, HMB 16 MB), fw V9MA002 | nvme, APST enabled | ✅ (14 unsafe shutdowns logged) |
| Memory | 32 GB LPDDR5X-9600 (Samsung) | zram 30 GB zstd, MGLRU | ✅ |
| USB4/TB | 2 ports, two TB domains, user security level + IOMMU DMA protection | thunderbolt, boltd | ✅ |
| Battery | 99 Wh, 2 cycles | BAT0, `charge_control_end_threshold` | ✅ (limit 100%) |
| Thermal/power | DTT (INTC10D4), SoC Power Slider, asus-wmi platform profile | int3400, processor_thermal | ❌ → ✅ (thermald) |
| Firmware | BIOS UX8407AA.311 (2026-07-31; 310 until 2026-12-28), EC 3.4, ME 21.0.6.1538 | fwupd: only a UEFI dbx update available | ✅ |

## 2. Audio on 7.2.9

In every 7.2.9 boot, **no sound card is created**. The BIOS lists, next to the real CS42L43 on SoundWire link 3, a **Realtek RT722** codec that is not physically present (`link 3 mfg_id 0x025d part_id 0x0722`). 7.2.9 creates DAI links for both, and registration fails with `sysfs: cannot create duplicate filename '…/sof_sdw/SDW3-Playback-SimpleJack'` → `sof_sdw: probe … failed with error -12`.

- Upstream fix: `ca02ffd4975c soundwire: dmi-quirks: Disable ghost Realtek on Asus Zenbook Duo` (Charles Keepax, Cirrus Logic, for the UX8407AA). It is in 7.3 but has no `Cc: stable` tag, so it was not backported to 7.2.y.
- Fix in this repo: the `audio-ghost-rt722` module (DKMS, 7.2.x only: `soundwire-intel` + the quirk). Applied.

More generally, there are 279 display commits between 7.2 and 7.3-rc5, and several Panther Lake specific fixes were not backported to 7.2.9: DSB safe window (b201029ca6, 4a68c7516c, f7140c7cef), PSR DC3CO (cd0121502c), stolen memory/FBC (0687ec06f5, f0cabcc880), and others. For this hardware 7.3 is clearly more mature than 7.2.

## 3. Findings by subsystem

### 3.1 Display (xe)

#### 3.1.1 DSB poll errors and VRR

- `[CRTC:153:pipe A] DSB 0 poll error` appears continuously on 7.3-rc5 as well (about 4–5 per minute, only while the screen is on).
- **Root cause**, confirmed upstream (xe #8564, #9253, #9296, #9385, #9258): the "VRR DC balance" feature introduced in v7.0, active when VRR is enabled on the top panel. KDE's VRR policy for eDP-1 was "Always" (the only possible DSB poll point is `intel_vrr_check_push_sent()`).
- **Fix**: `c034e8a46e4c drm/i915/vrr: Disable DC balance by default` was merged into mainline on 2026-10-03 (7.3-rc6) with `Cc: stable # v7.0+`. 7.4 has it.
- **Workaround**: the KDE VRR policy was first set to "Automatic" on both panels (VRR only for fullscreen games/video, which also avoids low-refresh flicker on OLED), and then to "Never", because Panther Lake eDP VRR is currently broken upstream (xe #8976 stuck at vmin, #9253/#9296 DSB errors/stutter, #9385). With "Never", zero DSB errors were logged over a full boot. Alternatively, `xe.enable_dsb=0`.

#### 3.1.2 Panel Replay and the ghost cursor (`display-psr-et-off`)

- Panel Replay with Selective Update (SU) is active on the top panel and enters the SLEEP state; it was initially reported disabled on the bottom panel.
- With Early Transport (ET) enabled, stale copies of the cursor remain on the top panel (mounted 180° rotated): 2–3 ghost cursors, verified on hardware. Disabling Panel Replay entirely, or disabling only ET (debugfs `i915_edp_psr_debug=0x20`), fixes it.
- There is no module parameter for ET. `display-psr-et-off` writes this bit at boot. The ET fixes present in 7.2.9 and 7.3-rc5 do not fix this bug (to be reported upstream).
- Fallback if stutter or corruption is seen: `xe.enable_panel_replay=0 xe.enable_psr=1` (PSR1). Related: xe #8923, #9119, Omarchy #11016 (Panel Replay latency on 7.2).
- A/B measurement: package power 1.06 W with Panel Replay, 1.29 W without.
- On 7.2.9: `Selective fetch area calculation failed in pipe A`.

#### 3.1.3 10-bit output (`display-dsc-10bit`)

- By default eDP-1 at 2880×1800@144 Hz is driven at **bpp=18 (6 bit + dithering)**. HBR2×4 (17.28 Gbps effective) is not enough for 8 bpc (20.4 Gbps). The panel supports DSC (RGB, 4 slices, 1/16 bpp), but the driver chooses to lower bpc instead of using DSC. The sink also lists HBR3, but `max_link_rate` is capped at 540000.
- Upstream rejected a general "prefer DSC on DP/eDP" change (Imre Deak: power and DSC reliability). The merged 22931a311193 only covers DP→HDMI converters, and falling back to 6 bpc on eDP is intentionally kept. There is no module parameter.
- Options considered: (1) enabling HDR for eDP-1 in KDE forces the driver to ≥30 bpp, i.e. DSC (verified in the code); (2) a 12-line local patch limited to eDP; (3) writing 1 to `eDP-1/i915_dsc_fec_support` in debugfs (takes effect on the next modeset, lost on reboot). Risk: open PTL bug #8923 (corruption on 2880×1800 DSC panels with Panel Replay early transport). The driver itself drops PR/SU based on the panel's "Panel Replay DSC support" capability.
- Chosen: option (3). `display-dsc-10bit` writes `i915_dsc_fec_support=1` for eDP-1 and eDP-2 at boot. Live test: bpp 18 (dithered) → 30, DSC on, Panel Replay SU stays on and enters SLEEP, power 4.95 → 4.78 W (no measurable cost). No large visible difference (expected; the difference shows in dark gradients). Still to verify: that it takes effect at KWin's first modeset on the next boot.

#### 3.1.4 Brightness (`display-dpcd-backlight`)

- The initial assessment was wrong: the PWM backlight value changes but never reaches the panel. The panels accept brightness only over AUX/DPCD (DPCD 0x701=0x99, 0x702=0x86).
- `display-dpcd-backlight` sets `xe.enable_dpcd_backlight=1`; range 0–504. Both panels can be controlled independently through sysfs; 22 rapid changes (with PR on and off) caused no freeze.
- KDE limitation (bug 525717): PowerDevil's backlighthelper presents the two backlight devices as a single "Built-in Screen" and writes the same value to both. KWin binds that single device to the first internal output (eDP-1), so the bottom screen's slider only does software dimming. Result: the top slider changes the hardware brightness of both panels, and the bottom slider applies extra software dimming to the bottom panel.
- Fix (no patches, KDE setting only): in KWin's output configuration, set `allowSdrSoftwareBrightness=false` for the bottom panel (eDP-2). KWin then offers no brightness slider for the bottom panel (kscreen-doctor: "Brightness control: unsupported"). The single slider and the brightness keys drive eDP-1, and PowerDevil writes the same value to both panels' hardware backlights. Verified: at 60% both panels read 303, at 79% both read 398. No software dimming. If this setting is lost (configuration reset), the bottom panel gets a software-dimming slider again. The `desktop-kde-duo` module sets it.
- **Tried and rejected**: patched PowerDevil + KWin packages (a separate hardware slider per panel). It worked, but needed a rebuild for every KDE release, so it was removed (git history: 695e1b2).
- A freeze once seen while using the brightness keys has no identified cause; the lockup detector and pstore are set up to capture it if it recurs.

#### 3.1.5 HDR

- KWin reports "HDR: incapable". Panel and kernel are ready: the EDID contains ST2084 (PQ), BT.2020 and 1060 nits; the connector exposes HDR_OUTPUT_METADATA, Colorspace and max bpc properties.
- However, the panel provides its HDR static metadata in a CTA-861 block embedded inside DisplayID 2.0. libdisplay-info 0.3.0 does not parse this block (support arrived in 0.4.0 via 7324cca/73ec53d, 2026-07-23).
- With libdisplay-info 0.4.0 (in Arch since the December updates) KWin reports "HDR: disabled" for both panels, so it can be turned on. Not tested yet; see section 3.10 for the open kernel bug.

#### 3.1.6 Other display notes

- `asus_screenpad` backlight value is 130816/255: the DSDT returns `brightness | 0xFF00 | 0x10000` for `0x00050032`, and asus-wmi does not mask it on init. Fixed upstream (Denis Benato): on 7.4 it reads 255/255. On the Duo this device is meaningless anyway: the bottom panel's brightness is `card0-eDP-2-backlight`.
- ALPM / LOBF: aux-less ALPM is enabled; LOBF is off (not needed with Panel Replay).
- Bugs reported for this model: xe #7764 (booting with the keyboard docked → eDP-2 flip_done timeout, LOBF) and #9196 (re-enabling eDP-2 can lock up PHY B, "PHY B failed to request refclk"; recovers only after a full power cut), both fixed (section 3.1.7); #8392 (flip_done timeout on pipe B blanks the bottom panel), still open.

#### 3.1.7 Bottom panel (eDP-2) lost after a docked boot

**Fixed upstream in 7.3.8, 7.4 and 6.18.67** by `b8c29d1e64a` drm/i915/ptl+: Fix TypeC detection for eDP on port B (Imre Deak, 2026-10-29). On these laptops port B is wired to a Type-C PHY; the driver did not detect it for an eDP panel, so it neither requested TCSS power nor used the TC code paths. With the fix the panel's AUX channel is called `AUX B/DDI B/PHY TC1` instead of `… PHY B` (`/sys/class/drm/card*-eDP-2/ddc/name`). Another UX8407AA owner confirmed it in xe #7764 (docked boot, undock, dock; 7.3.8, 2026-12-12). `display-edp2-tcss` is only for older kernels now. The analysis below is from before the fix.

Reproduced here on 2026-10-06 (7.2.9): two warm reboots with the keyboard docked; the first undock after each enabled eDP-2. The first gave `PHY B failed to request refclk`, `Failed to bring PHY B to idle`, `Port B PLL not locked`, `Timeout waiting for DDI BUF B to get active`, then a hard hang 11 s later (no further journal lines); the second hung before anything reached the journal. Two other UX8407AA projects investigated xe #7764 / #9196 in depth:
- [zenbook-duo-omarchy](https://github.com/scrambletools/zenbook-duo-omarchy) (`reference/xe-bug-report/report.md`, 7.1.9): powering on with the keyboard docked fails the first eDP-2 enable in 9 of 9 boots with `PHY B failed to request refclk`, `Failed to bring PHY B to idle`, then `[CRTC pipe B] flip_done timed out`; every later commit touching pipe B stalls 10 s and shutdown takes about a minute. The state survives warm reboots; only a full power reset (charger out, hold power 15 s) clears it. A second trigger is an eDP-2 modeset interrupted by shutdown.
- [zenbook-duo26-Ubuntu26.04](https://github.com/therealarnold666/zenbook-duo26-Ubuntu26.04) (`XE_EDP2_KEYBOARD_AB_REPORT.md`, `UX8407AA_KERNEL_AND_RUNTIME_FIXES_2026-07-27.md`): with all their userspace masked, docked boots give `AUX B/DDI B/PHY B: timeout (status 0x7c7c023f)` and `Failed to read DPCD register 0x60`; at the failure the PHY B clock control reads `0xa0008400` against `0xf0008400` on the healthy PHY A (requests set, PLL/refclk acknowledgements missing). Their kernel patch (`patches/kernel/0001-ux8407aa-port-b-tcss-power-and-diagnostics.patch`, 7.2-rc4 base) requests TCSS power before C20 PLL programming on Port B; validated over multiple cold boots. Turning off PSR/Panel Replay, DSB, power-well variants and link retrain did not fix it for them.
- Root cause and fix (`display-edp2-tcss`, verified here on 2026-10-06): Port B's C20 PHY sits in the TCSS. Port B is not a TC port, so xe never sets `XELPDP_TCSS_POWER_REQUEST` for it; the firmware does when it lights the panel at power-on. Register reads (`PORT_BUF_CTL1_B` at 0x16FC00, `PORT_CLOCK_CTL_B` at 0x16FC60 on display version 30): docked power-on with stock xe `req=0 state=0` and clock control stuck at `0xa0008400`; with the patch (request TCSS power, with the PTL mailbox workaround 14020908590, before programming the PHY clocks; release it after the PLL is disabled) `req=1 state=1` and `0xf0008400`, identical to PHY A. Tested: docked power-on, then undock, dock, undock again; suspend and resume with the panel on; no PHY B messages. While the panel is off the request is released (`req=0`), so the docked state is the stock one. Before releasing was added, holding the request while docked showed no measurable package-power or PC10/SYS%LPI difference (A/B, 4×60 s). The patch also recovered a boot that followed a failed eDP-2 enable on the previous boot. The Ubuntu project's broader patch (TCSS hold plus pipe B DSB/FlipQ off and diagnostics) states that the TCSS request was the change that stopped the failure; only that part is kept.
- What this repo does (`desktop-kde-duo`, fallback without the patched driver): after a docked power-on (first `idProduct=1cd7` enumeration in the kernel log within 20 s of boot, recorded at boot by `zenbook-duo-boot-dock.service`) the bottom panel is not enabled at all for that boot and lifting the keyboard shows a notification; dock changes debounced for 1 s, no eDP-2 enable during shutdown (`PreparingForShutdown`), and a kernel-log check (`journalctl -k -b -g`) at start and 12 s after each enable; on a hit the panel stays off for the boot and the user gets a notification with the power-reset steps. `./duo doctor` reports the same patterns as a FAIL. The README asks to power on with the keyboard lifted.

### 3.2 Touchscreens and orientation

#### 3.2.1 Top touchscreen bound to the wrong driver (`touchscreen-hid`)

- In ACPI, TPL0 is clearly HID-over-I2C (`_CID PNP0C50`, HID `_DSM` → descriptor 0x0001), but `raydium_i2c_ts` claims the device via `_HID RAYD0001`:
  - libinput rejects the device: `kernel bug: device has min == max on ABS_X`. **Touch and pen on the top screen are completely dead.**
  - Observed in one boot: `Oops: general protection fault … RIP: raydium_i2c_irq+0x138` → kernel "Tainted: D".
- Fix: the `touchscreen-hid` module (blacklist; effective after reboot) and `kernel/patches/0001-…raydium…patch` (suitable for upstream submission; follows the precedent of 65299e8bfb24 in elants_i2c).

#### 3.2.2 Panel mounting and rotation (`sensors-accel-mount`)

- The top panel (eDP-1) is mounted 180° rotated; the bottom panel (eDP-2) is mounted normally (0°). (An initial assumption that both were rotated was wrong.) KWin does not apply the DRM `panel_orientation` property; a kernel parameter was tried and reverted.
- `sensors-accel-mount` installs an hwdb entry `ACCEL_MOUNT_MATRIX=-1,0,0;0,-1,0;0,0,1`, so the sensor reports the correct orientation for the chassis.
- The top digitizer is not rotated with its panel (raw coordinates match what the viewer sees), while compositors map touch in the panel's own scan-out frame: KWin turns its touches 180° together with the output transform.
- **Fix (`touchscreen-hid`, since 2026-10-12)**: a udev rule gives the top touchscreen and pen `LIBINPUT_CALIBRATION_MATRIX=-1 0 1 0 -1 1` (180°) as libinput's default calibration. KWin applies calibration × per-device orientation, never resets the calibration and resets the orientation to 0 on every output change, so nothing has to be rewritten at run time; the resulting matrix is the one orientation 8 produced. The Ubuntu project for this laptop uses the same rule.
- **Tried and replaced**:
  - a KWin `CalibrationMatrix` in `kcminputrc` (`-1,0,0,1,0,-1,0,1,…`): the offsets were in the fourth column, but KWin passes only the first three columns of the first two rows to libinput, so every touch collapsed onto one point and calibration was wrongly written off;
  - KWin per-device touch orientation `Orientation=8` plus mapping RAYD0001→eDP-1, RAYD0002→eDP-2, reapplied at each login (`tools/kde-touch-setup.sh`), and setting each output's auto-rotate policy to "InTabletMode" with a fixed rotation (`tools/duo-kscreen`, since `kscreen-doctor` cannot set this). Reason: KWin resets the touch orientation every time an output's rotation changes, and with auto-rotate "Always" transient accelerometer readings while moving the laptop flipped the screen for a moment and broke touch. Both tools were superseded by duo-rotate and were removed. duo-rotate then rewrote orientation 8 after every output change until that crashed KWin (3.2.4).

#### 3.2.3 duo-rotate (`desktop-kde-duo`)

KWin's auto-rotation does not suit this device: the panels are mounted 180° apart, KWin rotates every output in the same direction, does not reposition the panels, and reacts immediately to every sensor reading.

duo-rotate (`modules/desktop-kde-duo/src/duo-rotate.cpp`) is a Qt/libkscreen user service, installed by `desktop-kde-duo`:

- while the keyboard is docked over USB (0b05:1cd7), the laptop layout is fixed and the bottom panel is turned off; when undocked, the iio-sensor-proxy orientation is applied once it has been stable for ≥1 s;
- top = sensor orientation (inverted/none/left/right), bottom = top + 180°; panels are stacked vertically or side by side according to the hinge;
- touch and pen mapping (RAYD0001→eDP-1, RAYD0002→eDP-2) is checked at start, whenever KWin adds a screen or an input device (e.g. when i2c-hid re-probes the touchscreens on resume) and after every resume, and written only when wrong; KWin keeps it in `kcminputrc`. Writing it while the panel is off makes KWin save an empty mapping: that happened on 2026-11-30, 2 s after a resume, when KWin had no screens yet. After the next login KWin then guesses between the two identical panels until the mapping is written again. Until 2026-12-27 a lifted keyboard triggered that only if it connected over Bluetooth; now the panel turning on does, and nothing is written for a panel that is off. The top digitizer's 180° comes from the udev calibration (3.2.2). Until 2026-10-11 duo-rotate also rewrote KWin's per-device orientation 8 after every output change (3.2.4);
- KWin's own auto-rotation is disabled (policy Never);
- book mode: KScreen's Left/Right are RandR's 90°/270° counter-clockwise, so with the top panel at Left the hinge (its scan-out top edge) is on the right of the image and the bottom panel goes to the right (fixed 2026-10-06, it had been placed on the wrong side);
- it also runs on the Plasma login screen (user `plasmalogin`, `plasma-login-wayland.target`), which otherwise kept its own output config with the top panel upside down. That user manager has no `WAYLAND_DISPLAY` (its KWin serves the default `wayland-0`), iio-sensor-proxy's policy only lets active user sessions claim the accelerometer (a polkit rule adds `plasmalogin`), and it cannot read the kernel log, so `zenbook-duo-boot-dock.service` records the docked-at-power-on state in `/run/zenbook-duo/docked-at-boot` at boot.

Verified on hardware: laptop layout, upright (book) mode, touch, and the login screen (orientation, rotation, keyboard dock). Not yet implemented: posture detection from the hinge sensor.

#### 3.2.4 KWin crash: touch settings saved from two threads (2026-10-12)

- Symptom: at 02:07:38 a `kcminputrc` save failed (`Couldn't lock local file`), later saves timed out (`Failed to lock file …/kcminputrc.lock with error 1` at 02:08:23, 02:09:08 and 02:09:54), input stalled, and at 02:10:00 kwin_wayland died with SIGSEGV (general protection fault in `QLockFile::tryLock` → `QString::toLocal8Bit` on the `libinput-connection` thread). Applications without Wayland reconnect support (browsers, Thunderbird, terminals, Electron apps) died with it.
- Core dump (KWin 6.7.5, KConfig 6.30, Qt 6.11.2): the libinput thread was handling a D-Bus property write from duo-rotate (`QMetaProperty::write` → `Device::setOrientation` → `KConfig::sync`); at the same moment the main thread ran an output change from a timer (`Workspace::applyOutputConfiguration` → `InputRedirection::updateScreens` → `Connection::applyScreenToDevice` → `Device::setOrientation(Qt::PrimaryOrientation)` → `KConfig::sync`) and was sleeping in `QLockFile::tryLock`. duo-rotate's write for the pen had been waiting for 26 s (logged at 02:09:34 for the touchscreen, at 02:10:01 for the pen), so the libinput thread, which also reads all input, was blocked for that long.
- Cause: KWin moves each input `Device` to the libinput thread, so D-Bus writes run there, while `applyScreenToDevice()` calls the same setters from the main thread on every output change. Both save the one shared `kcminputrc` `KSharedConfig`, and the D-Bus path does not take the connection's mutex; KConfig is not thread-safe.
- Trigger: KWin's automatic brightness (ambient light sensor) on eDP-1 applies an output configuration for every brightness step, several per minute in a dim room. Each step reset the top digitizer's orientation 8 → 0 (one `kcminputrc` save per device) and duo-rotate wrote 8 back 400 ms later (two more saves): 136–642 rewrites per boot, until one write overlapped an output change.
- Fix: the udev calibration (3.2.2); duo-rotate no longer writes the orientation or reacts to output changes, and moves existing setups over once (orientation back to 0, the identity `CalibrationMatrix` that the old setup left in `kcminputrc` back to the default). Verified: over four automatic-brightness steps afterwards `kcminputrc` was not written, there were no lock warnings, and orientation 0 and the calibration stayed in place.
- Upstream: KWin bug (D-Bus writes to `org.kde.KWin.InputDevice` properties race with output changes), to be reported.

### 3.3 Keyboard (`keyboard-hid-asus`)

- 0b05:1cd7 binds to hid-generic. The ASUS control interface is interface 4 (usage page 0xff31/0x76, report 0x5a). The ID is not in the `hid-asus` table up to 7.4 (queued for 7.5).
- Verified via hidraw: the `ASUS Tech.Inc.` handshake is echoed back, and the capability query returns `…08 01 21 41`, i.e. **byte[6]=0x01 → backlight supported**. The command `5A BA C5 C4 LL` (LL = 0–3) is accepted.
- The report 0x5a input is declared as Variable (`09 76 … 81 02`), so hid-asus cannot map the keys; the descriptor must be rewritten to Array (`19 00 2a ff 00 … 81 00`).
- Upstream: a new version of the Pisati/Leivenzon/Jones series (0x1b2c/0x1b2d, 0x1bf2/0x1bf3, 0x1cd7/0x1cd8) is in linux-next for 7.5, tested on a UX8407AA. Since 1.8 (2026-12-27) `keyboard-hid-asus` builds from it on 7.4 and later; section 3.10 lists what is added to it.
- Fn key codes (report 0x5a, byte 1): 0x10/0x20 brightness, 0xc7 keyboard backlight, 0x7c microphone, 0x6a ScreenPad, 0x9c display switch, 0x86 MyASUS, 0x5f ScreenXpert. Fn-lock: `5A D0 4E 01/00`.
- `keyboard-hid-asus` provides backlight, Fn keys, Fn-lock and the microphone LED over both USB and Bluetooth. (An earlier separate `keyboard-backlight` udev module was folded into it.) Copilot/MyASUS/F13/display-switch keys have no action assigned.
- Bluetooth: the keyboard must be paired for it to work when detached; once paired, backlight and keys work over BT. See [`research-notes.md`](research-notes.md) for pairing steps.
- Battery: the keyboard sends `5a 3d <percent> <status>` in the same report, over Bluetooth each time the level changes by 1% (status 00; every 7–9 minutes in use on 2026-10-22/23), docked only once full (`5a 3d 64 01`). Connecting sends none: on 2026-10-23 the first report came 18.5 minutes after a reconnect at 01:59 (39% → 38%) and 5.7 minutes after undocking at 10:43 (→ 99%). Through the Array descriptor the percentage pressed the hotkey with that code until the next report: logged on 2026-10-22, `0x38` (56%) held `KEY_PROG1` for 8.5 minutes; 53% is display off, 32% brightness up, 16% brightness down. Since 2026-10-22 `keyboard-hid-asus` drops the report from the input path.
- The level itself comes from the keyboard's GATT Battery Service (`0x180F`, Battery Level `0x2A19` with notifications): BlueZ reads it within seconds of connecting and follows every change (`org.bluez.Battery1`), and UPower lists it as a keyboard (`keyboard_dev_<address>`). `keyboard-hid-asus` 1.4 (2026-10-22) also registered the HID report as the power supply `asus-keyboard-<address>-battery`. It only appeared at the first report and then made UPower drop BlueZ's entry for the same keyboard, so it added a second source and nothing else; 1.5 (2026-10-23) registers none. UPower 1.91.5 does not bring a dropped BlueZ entry back when the kernel supply goes away (the entry has left its device list), so after updating from 1.4 with the keyboard connected, the keyboard is listed again at its next reconnect or after `systemctl restart upower`.
- Mic-mute LED: the USB and the Bluetooth link each register `asus::micmute`. When a link goes away (docking, undocking, a Bluetooth disconnect), the LED core turns the LED off after the device is gone, which logged `Setting an LED's brightness failed (-5)` twice per change up to 1.5. Since 1.6 the write is skipped once the link is being removed (verified on 2026-10-29 with a Bluetooth disconnect: no error, the LED is registered again on reconnect).

#### 3.3.1 Touchpad palm rejection (`touchpad-palm`)

- The touchpad (hid-multitouch, 126×74 mm, reports `ABS_MT_TOOL_TYPE` but no pressure or touch size) is on USB when docked and on Bluetooth when detached. systemd's `65-integration.rules` sets `ID_INTEGRATION=external` for both, and libinput 1.32 skips disable-while-typing, edge palm zones and `MT_TOOL_PALM` handling on external touchpads (`Disable-w-typing: n/a`).
- Fix: a libinput quirk `AttrTPKComboLayout=below` for `0b05:1cd7` and `0b05:1cd8`. An external touchpad+keyboard combo gets the same palm handling as an internal touchpad and pairs DWT with the keyboard of the same vendor/product (`palm: dwt activated with … Touchpad<->Asus Keyboard`).
- Bluetooth: the keyboard's touchpad is a BlueZ uHID device (`0005:0000:0000.0027`, `PRODUCT=5/0/0/0`): the device is created before BlueZ reads the PnP ID (`Modalias: usb:v0B05p1CD8d0308`), so `MatchVendor`/`MatchProduct` never match it. A second quirk section matches `MatchName=*Zenbook Duo Keyboard Touchpad` instead. Verified 2026-12-22: `/org/kde/KWin/InputDevice/event18` reported `supportsDisableWhileTyping = false` before and `true` after, and the checkbox appears in System Settings → Touchpad.
- Marking the devices internal instead (like libinput's ROG Flow Z13 quirk) would pair the keyboard with the lid switch: with the keyboard detached and the laptop closed on an external monitor, a key press would report the lid as open, and the touchpad would be disabled. The combo layout has neither effect.

#### 3.3.2 Touchpad motion on Bluetooth and axis resolution (`touchpad-motion`)

- The touchpad scans every 7.1 ms (141 Hz); the Bluetooth LE link has a connection event every 7.5 ms. About every 130 ms two reports leave in the same connection event and reach the host 0.4–0.8 ms apart.
- libinput's jump detection divides the distance by that arrival gap, sees 10–40 mm per 12 ms frame (limit 20 mm), logs `kernel bug: Touch jump detected and discarded` and drops the motion. `libinput record` while moving the cursor: 43 discards in 30 s, ~2 mm of finger travel each, 4.3% of all motion. Docked (USB, 1 ms polling): none in 7 minutes.
- Every report carries the touchpad's scan time (HID *Scan Time*, `MSC_TIMESTAMP`), 7.1 ms apart however the reports arrive. libinput ignores it except on a few Dell touchpads.
- Fix: a libinput Lua plugin for `0b05:1cd8` turns libinput's jump detection off for that device and runs the same test on the scan time. Replaying the recording into a virtual device: 0 instead of 47 discards, 1789 mm of finger travel delivered instead of 1715 mm, no real jump missed.
- Resolution: the descriptor gives 124.2 × 75.6 mm for 3911 × 2382 units (31.5 units/mm on both axes); the kernel rounds each axis on its own to 31 and 32, so up/down moved 3% less than left/right. An hwdb entry sets 31 on both.
- Found on the way in libinput 1.32: `tp_process_msc()` returns early for `MSC_TIMESTAMP` instead of for everything else, so the Dell `AttrMscTimestamp=watch` fix never runs; the tools' `--set-plugin-path` adds the default paths instead of using the given one; the plugin API's `usages()` skips the highest code of every event type.

#### 3.3.3 Touchpad acceleration (`touchpad-accel`, optional)

- libinput's touchpad curve, measured on this touchpad at KDE speed 0.2 (screen mm per finger mm): 2.0–3.0 at 3–10 mm/s, 3.0 at 50 and 130 mm/s, 6.3 at 300 mm/s. Apple's Magic Trackpad 2 curve: 0.8–1.1, 2.7, 5.9, 10.9. Half of all motion frames in a recording of normal use were under 30 mm/s.
- KWin 6.8 has only libinput's flat and adaptive profiles; custom curves are planned for Plasma 6.9 (KWin MR 6937). libinput's custom profile measures speed from one event's arrival time, so on Bluetooth the speed of a bunched report comes out 10–15× too high.
- `touchpad-accel` preloads a library into `kwin_wayland` that replaces `libinput_event_pointer_get_dx()`/`_get_dy()` for `0b05:1cd7`/`0b05:1cd8` only, with IOHIDFamily's parametric acceleration and the MT2 curve table. An event within 1.5 scan periods of the previous one counts as one scan of motion. Against the touchpad's own scan time, 90% of gains are within ±13%, docked and on Bluetooth.
- `kwin_wayland` has the file capability `CAP_SYS_NICE`, so ld.so runs it in secure-execution mode: preload paths are ignored, and only a bare name from `/usr/lib` with the set-user-ID bit is preloaded. A first install with a path silently did nothing.

### 3.4 Power and performance: the biggest win

The Intel DTT data vault in the BIOS (GDDV, 3131 bytes, LZMA) was decoded (`hardware-scan/dtt/`). Windows applies these tables; Linux did not:

| DTT target (Windows) | Condition | PL1 min–max | PL2 | TCC offset |
|---|---|---|---|---|
| Whisper | Oem0=1 (asus-wmi quiet) | 20–30 W | 35 W | 11 |
| Standard / Default | Oem0=0 (balanced) | 28–42 W | 55 W | 8 |
| Performance | Oem0=2 | 45–55 W | 64 W | 3 |
| Stand_* | Oem3=7 (kickstand) | per profile | — | — |
| Book1/Book2 | Oem3=8/9 | 15–30 W | 23–33 W | 8–11 |
| HOT | SEN1 ≥ 74 °C | 15–18 W | 18 W | 30 |
| MS | Display off | 20–30 W | 35 W | 11 |

- Before: MMIO RAPL was fixed at **PL1=20 W / PL2=30 W**; a profile change only sent `Notify(IETM, 0x88)`, and nothing was listening.
- `power-dtt` (thermald `--adaptive`), applied and verified:
  - balanced → PL1 ramps 30→42 W, PL2 55 W, TCC 8
  - performance → ODV0=2, PL1 55 W, PL2 64 W, TCC 3
  - quiet → ODV0=1, PL1 30 W, PL2 35 W, TCC 11
- Profile mismatch (`power-profile-sync`): the unified platform-profile interface takes the intersection of asus-wmi's `quiet` and the Intel SoC slider's `low-power` choices. Only `balanced performance` remains, so the power-profiles-daemon "power-saver" profile could **not** engage the quiet fan mode and the Whisper limits (it only set EPP=power). `power-profile-sync` maps power-saver → quiet + low-power. With it:
  - power-saver = Whisper (ODV0=1, PL1 30 W, PL2 35 W, TCC 11, EPP power, Xe power_saving)
  - balanced = Standard (42/55 W)
  - performance = 55/64 W, TCC 3
- Balanced, full load (16 threads, 60 s): for the first ~20 s 55 W / 3.2 GHz / 93 °C, then thermald pulls the MSR PL1 down to 30 W (2.5 GHz, 80 °C). Throttle reasons: Thermal, PL1, PL2 log. This matches the Windows DTT passive policy. Of the DTT sensors, SEN1/3/4/6/7/8 read 0 °C (ACPI `_TMP`); SEN2 reports a real value.
- intel_lpmd (PTL M204 config: WLT hints + SoC slider management) and thermald run together; Omarchy/Dell use the same combination. intel_lpmd intentionally sets `min_perf_pct=50` on AC.
- `power-tpm-rng`: `hwrng` was reading the TPM about 20 times per second; disabled.
- `power-runtime-pm`: runtime PM set to "auto" for 10 platform PCI functions. Otherwise runtime PM is largely fine; NVMe has L1.2 enabled.
- Idle package power 0.66–0.79 W (CorWatt 0.03, GFX 0.01, RAM 0.14), in the same class as Dell XPS PTL reports (1.4–1.5 W system). The display engine reaches DC6, the GT C6; NVMe drops to PS3 after 100 ms and PS4 after 2 s. Idle S0i2.0/2.1 and PC10 residency are good.
- `SysWatt` (psys) is meaningless on AC with a full battery (~16–17 W, unchanged when the screen is turned off). Real measurements must be taken on battery with `tools/power-measure.sh`.
- With a browser playing YouTube (audio stream open, pipewire-pulse ~94 wakeups/s, xe vcs3 busy), Pkg%pc10 ≈ 0% and `slp_s0` does not increase even with the screen off. Real idle S0ix should be evaluated with the browser closed.
- **TRM (thermal vector) interrupts**: ~640/s while playing YouTube (tested with HFI, HWP and thermald disabled; no change). 0/s once the browser is closed, so this is a side effect of the playback load, not a kernel bug.
- EAS (energy-aware scheduling): an energy model is registered, but EAS is off because `intel_pstate` is in active mode ("cpufreq is not ready"). EAS needs passive mode + schedutil, where EPP is unavailable. Omarchy also stays in active mode. No A/B measurement on Panther Lake yet.
- FRED is enabled by default on 7.2 (`fred_sysvec_*` traces); Omarchy's `fred=on` parameter is unnecessary.

### 3.5 Sensors (`sensors-ish-firmware`): solved

- The generic `ish_ptl.bin` in linux-firmware is rejected due to its signature (`cmd 2 failed 10`).
- `AsusSign_ishS_SI_CommonPTL_5.8.1.7779_V0018.bin`, from the driver package ASUS publishes for the UX8407AA, is installed under the name the kernel looks for (`ish_ptl_59b8d9f2_c68ec386.bin`) and loads live **without a reboot**. Resulting sensors: `accel_3d`, `als`, `hinge` (hinge/screen/keyboard angles). iio-sensor-proxy: orientation = normal, light ≈ 7 lux.

### 3.6 Audio

- 7.2.x: see section 2 (`audio-ghost-rt722`).
- 7.2.11: no sound card again, for a different reason. The stable backport `4b7f393a01f8` makes `sof_sdw` connect the amp feedback to the CS35L56 DAI `cs35l56-ot25` (SoundWire DP4), but the codec patch that adds that DAI (`86c8360c97f6`) was not backported: `ASoC: CODEC DAI cs35l56-ot25 not registered`, and the card waits forever. `audio-cs35l56-ot25` builds the 7.2.11 CS35L56 codec with that patch; after reloading the codec the waiting card registered without a reboot (ASUS tuning and calibration loaded, speakers and mics in PipeWire). Queued for 7.2.12.
- The Cirrus CS35L56 amplifiers load ASUS-specific tuning and calibration, so the EQ layer that the XPS needs in userspace lives in firmware here. The tuning is a firmware file; the calibration is an EFI variable, which the update to BIOS 311 deleted (section 3.10, `audio-speaker-calibration`).
- On the test system, PulseAudio had replaced pipewire-pulse, which broke browser audio; reverting to pipewire-pulse fixed it. Not a hardware issue.

### 3.7 Network (`wifi-powersave-ac`)

- BE201: 6 GHz/320 MHz MLO, −57 dBm, Rx 3.46 Gbps (EHT-MCS 8, NSS 2), Tx 1.73 Gbps (NSS 1). 7.2.9 loads firmware c106 (7.3: c107; c108 is not supported by the kernel).
- With power saving on, gateway latency averaged 16 ms / max 158 ms; with it off, 7 ms. `wifi-powersave-ac` disables Wi-Fi power saving on AC. Measured again on 7.4 with another router (2026-12-27, one ping every 0.4 s, two runs each): 6.1 and 6.8 ms with power saving, 4.9 and 3.1 ms without. The effect is smaller now, but still there.
- After boot, 2 roams between mesh APs, then stable. Omarchy disables EHT on the BE201 for Dell (`disable_11be`); not needed here, Tx NSS1 to be monitored.
- Occasional `missed beacons exceeds threshold` and MLO `association timed out` (possibly AP side).

### 3.8 Other

- ACPI: `\_SB.AUDC` is defined in both the DSDT and SSDT26 (AE_ALREADY_EXISTS, cosmetic); `_TRT` is empty.
- `intel-hid INTC10CC: failed to get button capability`, `ucsi GET_CURRENT_CAM failed`: cosmetic.

### 3.9 Kernel 7.3 (2026-10-22, `linux-cachyos` 7.3.0-2 and 7.3.0-3)

- Fixed upstream: sound comes up with the stock kernel (the ghost-RT722 quirk and the CS35L56 OT25 DAI are both in 7.3), so `audio-ghost-rt722` and `audio-cs35l56-ot25` are not needed on 7.3.
- Still needed, nothing relevant changed in 7.3: the TCSS power request for Port B (`display-edp2-tcss`; v2 has had no review yet), the mac80211 deauthentication on PMF roams (`wifi-roam-deauth`), the Duo keyboard in `hid-asus` (7.3 only added the MyASUS `0x86` and S-key `0x5f` codes), the ASUS ISH firmware (linux-firmware 20261019 has Dell, HP and Lenovo PTL images only), Early Transport off (no ET change in 7.3) and DSC for 10 bpc (7.3 prefers DSC over 6 bpc only for HDMI sinks). Every patch applies to 7.3.0 unchanged.
- Changes that needed work here:
  - CachyOS tags releases with the `.0` (`cachyos-7.3.0-2`), release candidates without it (`cachyos-7.3-rc6-1`). The DKMS source fetch looked for `cachyos-7.3-*`. It now takes the tag of the package release.
  - pacman 7.1 runs hooks and scriptlets in a network namespace with only a loopback interface (`NetworkAccess` in alpm-hooks(5)). The DKMS hook could not fetch sources (`Failed to connect to github.com port 443 after 1 ms`), so the patched xe and mac80211 were not built for 7.3.0-2. Each module now installs a pacman hook that may use the network and fetches the sources just before DKMS builds.
  - The UCSI debugfs `response` grew from 128 to 192 bits; the charger helper of `desktop-power-widget` accepts both.
  - `system_wq` is deprecated (warning at the first use); `hid-asus` uses `system_percpu_wq`.
- New: on the first 7.3.0 boot (stock xe, keyboard on Bluetooth) the display froze on the login screen for 44 minutes: `DMC wakelock ack timed out` while leaving DC states for an atomic commit, `Unexpected DBuf power power state (0x00000000, expected 0x0000000f)`, then `flip_done timed out` on pipes A and B and repeated wakelock timeouts. The same DMC firmware (v2.36) had no such error in any earlier boot, and the DMC wakelock code is unchanged between 7.2.11 and 7.3. Related 7.3 changes: `PIPEDMC_ERROR` and the GTT/ATS fault interrupts are now enabled on display version 30, and the DC state write check masks the CMTG status bits. Not reproduced in the following boots.

### 3.10 Kernel 7.4 and linux-firmware 20261224 (2026-12-27)

`linux-cachyos` 7.4.0-6, Plasma 6.8.4, libinput 1.33.1, linux-firmware 20261224. Every fix was checked again.

**New problem: display firmware DMC v2.38 (`display-dmc-firmware`)**
- linux-firmware 20261224 updated `i915/xe3lpd_dmc.bin` from v2.36 to v2.38. In the first boot with it, `Timed out waiting for PSR Idle for re-enable` was logged 73 times and `Timed out waiting PSR idle state` 6 times, all between second 5 and 21 of the boot (boot splash and login screen).
- Every Panel Replay setting change then waits 2 s per try. `zenbook-duo-psr-et-off.service`, which makes one at boot, took 10 s instead of 0.05 s, so the login screen came 10 s later.
- The journal has 29 boots with v2.36 (kernels 7.2.9 to 7.3.6) and none of these messages in any of them.
- Same finding upstream: xe #10013 (ThinkPad X1 Carbon Gen 14). Errors in 5 of 6 boots with v2.38, none in 5 boots after going back to the previous linux-firmware on the same kernels; in `i915/` and `xe/` the two packages differ only in the DMC files. That laptop also hung at power-off.
- Fix until linux-firmware ships a repaired version: v2.36 in `/usr/lib/firmware/updates/i915/`, also in the initramfs. First boot with it (2026-12-28, same kernel, BIOS updated in the same restart): none of these messages, the service took 0.09 s, and the login screen started 7.9 s after the kernel instead of 19.1 s.

**No longer needed on 7.4**

| Module | Why |
|---|---|
| `display-edp2-tcss` | fixed upstream (section 3.1.7) |
| `audio-ghost-rt722`, `audio-cs35l56-ot25` | fixed upstream in 7.3 |

**Still needed on 7.4**

| Module | Checked |
|---|---|
| `keyboard-hid-asus` | no Duo IDs in 7.4. Version 1.8 builds the driver queued for 7.5 |
| `wifi-roam-deauth` | mac80211 in 7.4 still leaves the old AP without a deauthentication; the patch applies unchanged |
| `sensors-ish-firmware` | linux-firmware 20261224 has no ASUS image |
| `display-dpcd-backlight` | 7.4 adds a quirk table for DPCD backlights, the UX8407AA is not in it |
| `display-dsc-10bit` | 7.4 prefers DSC over dithering for HDMI only |
| `touchscreen-hid` | `raydium_i2c_ts` still claims `RAYD0001` |
| `power-profile-sync` | `quiet` and `low-power` still don't meet in the shared platform profile; `995c3787255d` (for 7.5) solves that part |
| `power-dtt` | thermald is still not part of a default install |
| `power-runtime-pm` | PCI devices still start with runtime PM off unless their driver allows it |
| `power-tpm-rng` | the fTPM is still offered as `tpm-rng-0` |
| `power-kbd-lid-wake` | `usbhid` still turns on remote wakeup for every boot keyboard |
| `wifi-powersave-ac` | power saving is still on by default; the gain is smaller than on 7.2.9 (section 3.7) |
| `sensors-accel-mount`, `touchpad-palm`, `touchpad-motion` | no entry for this laptop or keyboard in systemd 263 and libinput 1.33.1; the libinput plugin loads |
| `touchpad-accel` | KWin 6.8.4 has no custom curves; MR 6937 is planned for 6.9 |
| `desktop-kde-duo` | KDE bug 525717 (one brightness device for two panels) is open; KWin still rotates all screens the same way |
| `display-psr-et-off` | open: 7.4 has several Panel Replay fixes for cursor updates and the update area. Needs a look at the screen with the service stopped |

**`keyboard-hid-asus` 1.8.** The linux-next driver (`fb66c26fe9ae`, `278233f63fc9`, `934f445a7a2f`, `9c7029661fe3`, `a2162a1521a0`, `62fc76876294`, `7e803b410c1b`) plus: the handshake again after the touchpad set-up and a resume, Fn-lock off, the mic-mute LED, the battery report filter. Two local changes:
- Fn+F (`0x9d`) sends `KEY_BATTERY`, which Plasma binds to *Switch Power Profile*. Upstream cycles the kernel's shared platform profile; up to 7.4 that has no quiet mode, and power-profiles-daemon does not follow.
- `CONFIG_ACPI_PLATFORM_PROFILE` (up to 7.4) and `CONFIG_PLATFORM_PROFILE` (its new name) are both accepted. With only the new name the profile key would do nothing on 7.4.

Tested docked over USB: all five interfaces bound as intended, backlight 0–3, mic-mute LED, key map in debugfs, no kernel messages. Not tested yet: Bluetooth and suspend with this version.

**Bluetooth input under load (`input-bluetooth-priority`).** CachyOS's ananicy rules put `bluetoothd` in `BG_CPUIO` (`SCHED_IDLE`, idle I/O). Bluetooth LE keyboards and mice pass every report through it (`uhid`). Wake-up delay of a process that sleeps 8 ms at a time:

| Load | Priority | p95 | worst | later than 8 ms |
|---|---|---|---|---|
| 20 busy threads in the user session | idle | 1.1 ms | 1.7 ms | 0% |
| 20 busy threads in the user session | normal | 0.1 ms | 2.0 ms | 0% |
| the same + a system service with 4 busy threads | idle | 21.8 ms | 106 ms | 17.4% |
| the same + a system service with 4 busy threads | normal | 0.3 ms | 1.6 ms | 0% |

So a compile job in the user session is harmless (the user and system slices share the CPU fairly); a busy system service is not, because all services compete inside `system.slice` and an idle task there has weight 3.

**BIOS 311** (EZ Flash file of 2026-08-05, installed 2026-12-28). ASUS's notes list 23 security fixes and nothing else, and ASUS does not allow going back. The measurements in this report are with 310 unless noted. Both images were unpacked and compared before the update, the running system before and after it:

- Identical: the 55 ACPI tables stored in the image; the panel configuration (VBT); the embedded controller firmware; the setup menus and their defaults. On the running system DMAR, NHLT, SDEV and 30 other tables are the same byte for byte, and the DSDT and seven SSDTs differ only in memory addresses.
- Kept: the settings (VMD off, Secure Boot off) and the boot order.
- **Lost: the speaker calibration.** The EFI variable `CirrusSmartAmpCalibrationData` was gone, so the CS35L56 amplifiers ran on default values (no `Calibration applied` in the kernel log). `alsactl store` then fails with `No data available` and saves no mixer settings at all. The values were still in `/var/lib/alsa/asound.state`, where alsactl had stored the driver's `CAL_DATA_RB` controls before the update; the variable made from them has the same SHA-256 as the lost one. The driver took it without a restart (`CAL_SET_STATUS` is *Set* on both amplifiers during playback). `audio-speaker-calibration` keeps a copy from now on.
- Changed: Secure Boot, TPM, crypto, variable storage and capsule code, the management engine (21.0.2.1482 → 21.0.6.1538), and the CPU microcode (0x119 → 0x11c; Linux loads the newer 0x11d from `intel-ucode` on both).
- Defaults that matter when an update resets the settings: *Enable VMD controller* is **on**. Other UX8407AA owners run with it on (disk at `10000:e1:00.0`); here it is off, and mkinitcpio had therefore left the `vmd` driver out of all three boot images. `system-vmd-boot` adds it. *Secure Boot Control* is off in the standard defaults and on in the manufacturing defaults.

**VRR and HDR.** No DSB poll error in any of the 30 boots in the journal (VRR "Never" on eDP-1). xe #8976, #9253 and #9296 are still open, so VRR stays off. HDR can be turned on in Plasma now; xe #9692 (Panel Replay with PQ HDR: frozen picture or new frames at 30 Hz) is open.

## 4. Comparison with Dell XPS / Omarchy claims

| Topic | On this machine |
|---|---|
| Panel Replay / PSR | ✅ PR + SU active; Early Transport disabled because of the ghost cursor (`display-psr-et-off`). A/B: package 1.06 W (PR) / 1.29 W (off) |
| ALPM / LOBF | ✅ aux-less ALPM enabled; LOBF off (not needed with PR) |
| DC5/DC6 | ✅ counters increase continuously; at idle only PW_A is on |
| FBC | ➖ disabled while SU is active (expected; same on the XPS) |
| VRR | ⚠️ broken upstream, intentionally "Never" |
| Audio | ✅ ASUS-specific tuning and calibration loaded into the Cirrus CS35L56 (the EQ layer the XPS needs is in firmware here) |
| Camera | ✅ UVC 1080p + IR (Windows Hello). The XPS's IPU7 problems do not apply here. IR face recognition not set up yet |
| NPU | ✅ intel_vpu + fw 2026-08-20; with `intel-npu-driver` + Level Zero, "Intel AI Boost" is listed (the user must be in the `render` group). The CachyOS `openvino` package only includes the CPU plugin; GPU/NPU need OpenVINO from pip |
| GPU compute | ✅ intel-compute-runtime: Level Zero + OpenCL (Intel and rusticl) |
| Hardware video | ✅ intel-media-driver, libvpl, vpl-gpu-rt; VA-API H.264/VP9/AV1 |
| Wi-Fi 7 | ✅ (section 3.7); disabling EHT was not needed |
| lpmd + thermald | ✅ both running; thermald applies the Windows DTT tables |
| ISH firmware | ✅ ASUS-signed (Dell put its image into linux-firmware, ASUS did not) |
| LVFS/fwupd | ➖ the ASUS BIOS is not on LVFS; only a UEFI dbx update is available |
| FRED | ✅ enabled in the kernel (`fred_sysvec_*` traces) |

## 5. Battery measurements (2026-10-05)

On battery, balanced profile, browser closed, a terminal open.

| State | System (BAT0 power_now) |
|---|---|
| Keyboard docked (bottom panel off), top panel 32%, 144 Hz | 9.5–10.2 W |
| Same, 60 Hz | 9.9 W (difference within noise; refresh rate barely matters with Panel Replay) |
| Keyboard detached (BT), bottom panel off | 4.7–6.4 W |

- The docked keyboard drew ~3.5 W: its battery was at 91% and charging through the pogo pins (hardware/EC behaviour, same on Windows). To be re-measured docked once the keyboard is at 100%.
- Package 1.11 W (cores 0.06, GPU 0.04, RAM 0.30), Busy 2.3%, PC10 only 10%, S0ix 3%: open terminal sessions kept redrawing the screen. True idle is lower (earlier measurement: 0.66–0.79 W package).

## 6. Background services and battery (2026-10-05)

Measured over 30 s idle on battery: `duo-rotate`, `zenbook-duo-profile-sync` and its two `gdbus monitor` children all had 0 context switches and 0 CPU ticks.
- duo-rotate: dock state from udev uevents (libudev monitor + 1 s debounce) instead of a 500 ms sysfs poll; the accelerometer is claimed from iio-sensor-proxy only while the keyboard is lifted.
- profile sync: no 60 s re-check loop; it re-applies on PPD `ActiveProfile` changes and after `PrepareForSleep(false)`, and reads the profile with `busctl` (3 ms) instead of `powerprofilesctl` (Python, about 120 ms CPU).
- system-health: no resident process (pacman hook + one oneshot per login).
- Bottom panel cost, measured A/B with the keyboard docked (same keyboard charging state): eDP-2 on 11.0 W, off 9.1 W, so about 1.9 W at maximum brightness. The panel came back at 504/504 while the top panel was at 363/504: after eDP-2 is enabled again its backlight resets to maximum, and PowerDevil only writes both backlights on a brightness change. duo-rotate now copies the top level to eDP-2 after enabling it and after resume.
- The battery fuel gauge (`BAT0/power_now`) updates about every 10 s and averages internally; short spikes do not show.
- desktop-power-widget: a QML plugin inside plasmashell reads sysfs every 2 s (1 s while its popup is open), no helper process. Its breakdown uses RAPL `package-0`, `core` and `dram` (made readable for `wheel` by a udev rule); `psys` reads about 2x the battery drain on this model (21.6 W vs 9.9 W) and is not used.
- Testing resume handling needs `systemctl suspend` (with an RTC alarm from `rtcwake -m no`): `rtcwake -m freeze` writes `/sys/power/state` directly and logind never emits `PrepareForSleep`.

## 7. Suspend (s2idle, 2026-10-05)

- 6 h 2 min lid-closed sleep on 7.2.9, keyboard docked: clean entry and resume (Wi-Fi back after 6 s). Battery 88% → 82%, about 0.9%/h or 0.8–0.9 W, in line with Windows Modern Standby.
- Residency (PMC counters): S0i2.1 for practically the whole sleep, package C10 throughout; **S0i2.2 never**. `/sys/power/suspend_stats/last_hw_sleep` read only 258 s because that 32-bit microsecond counter wraps every ~71.6 min; use `pmc_core/substate_residencies` instead.
- With `pmc_core/lpm_latch_mode` set to `S0i2.1`, the S0i2.2-only requirements still unmet at S0i2.1 entry are `AON2_OFF`, `AON5_OFF`, `XTAL_AGGR_OFF` and `SOC_PLL_OFF`: the crystal and an always-on domain stay up.
- 60 s `rtcwake -m freeze` tests, each still 0 s of S0i2.2: keyboard docked; keyboard detached; Wi-Fi + Bluetooth blocked (`rfkill`); sensor hub driver removed (`intel_ish_ipc`); MEI drivers removed (`mei_gsc_proxy`, `mei_me`, `mei`).
- Wake loop with the lid closed over the docked keyboard (seen from 2026-10-14): the keyboard (USB `0b05:1cd7`, port 3-6) keeps remote wakeup enabled and wakes the laptop every 10–60 s; KDE suspends it again about 10 s later. 134 suspend cycles in one hour in one boot, 18 in ten minutes in another; the wakeups are charged to the xHCI controller. `power-kbd-lid-wake` turns the keyboard's USB wakeup off before a lid-closed suspend and back on after resume. Since 2026-10-16: five lid-closed sleeps with the keyboard docked and no keyboard wake; the longest one that resumed lasted 5 h 25 min, battery 16% → 13%. One extra wake came with an ASUS EC event (`asus_wmi: Unknown key code 0xb0`).
- `pmc_core/s0ix_blocker` deltas over a sleep point at the CSE (Intel ME): `CSE_PGD0_PG_STS`, `CSE_VNN_REQ_STS` and `CSMERTC_VNN_REQ_STS` keep counting even with the MEI drivers unloaded. The CSE firmware keeps its domain powered by itself; nothing on the Linux side controls it. Whether Windows reaches S0i2.2 on this model is not known.

## 8. Module status and roadmap

| Priority | Module / item | Status |
|---|---|---|
| P0 | `touchscreen-hid`: top touchscreen + pen (driver, 180° calibration) | ✅ applied (after reboot) + kernel patch |
| P0 | `audio-ghost-rt722`: audio on 7.2.x | ✅ fixed upstream in 7.3; the module is only for 7.2.x |
| P0 | `display-dmc-firmware`: DMC v2.36 instead of v2.38 (xe #10013) | ✅ confirmed 2026-12-28: 0 instead of 79 timeouts |
| P1 | `audio-speaker-calibration`: speaker calibration back after a BIOS update | ✅ restored after the update to 311 |
| P0 | `sensors-ish-firmware`: rotation / ALS / hinge | ✅ applied, works live |
| P0 | `sensors-accel-mount`: accelerometer mount matrix | ✅ |
| P0 | `power-dtt`: Windows power tables | ✅ applied, verified |
| P0 | DSB errors: KDE VRR policy "Never" | ✅ VRR DC balance off by default since 7.3-rc6 |
| P1 | `keyboard-hid-asus`: backlight, Fn keys, Fn-lock, mic LED, USB + BT | ✅ (no action assigned to Copilot/MyASUS/F13/display-switch keys) |
| P1 | `power-profile-sync`: power-saver → quiet + low-power | ✅ |
| P1 | `power-runtime-pm`: runtime PM for platform PCI functions | ✅ |
| P1 | `power-tpm-rng`: stop TPM hwrng polling | ✅ |
| P1 | `wifi-powersave-ac`: Wi-Fi power saving off on AC | ✅ |
| P0 | `display-edp2-tcss`: bottom panel after a docked power-on (TCSS power for port B, xe #9196) | ✅ fixed upstream in 7.3.8 / 7.4 (section 3.1.7); the module is only for older kernels |
| P1 | `input-bluetooth-priority`: `bluetoothd` at normal priority | ✅ worst delay 1.6 ms instead of 106 ms under load |
| P1 | `desktop-kde-duo`: duo-rotate (rotation, dual-panel layout following the hinge, touch/pen mapping, bottom panel off while docked), also on the login screen, + single brightness slider for both panels | ✅ (no posture detection from the hinge sensor yet) |
| P1 | `system-health`: DKMS check after kernel updates, fix check at login | ✅ notifies only on problems |
| P2 | `desktop-power-widget`: live power draw in the panel | ✅ |
| P1 | Bluetooth keyboard | ✅ pairs; backlight and keys work |
| P1 | `touchpad-palm`: palm rejection and disable-while-typing on the keyboard's touchpad | ✅ USB verified (DWT paired); Bluetooth verified 2026-12-22 (KWin `supportsDisableWhileTyping`) |
| P1 | `touchpad-motion`: no dropped motion on Bluetooth, equal axis resolution | ✅ 0 instead of 47 discards in a replayed recording |
| P2 | `touchpad-accel` (optional): Apple's trackpad acceleration in KWin until Plasma 6.9 | ✅ loaded by KWin since 2026-10-28 |
| P2 | `display-dpcd-backlight`: panel brightness over DPCD | ✅ |
| P2 | `display-psr-et-off`: ghost cursor | ✅ |
| P2 | `display-dsc-10bit`: 10-bit via DSC | ✅ bpp 18 → 30, PR SU stays on, no power cost (4.95 / 4.78 W) |
| P2 | HDR | 🔜 can be turned on since libdisplay-info 0.4.0; to be tested (section 3.10) |
| P2 | `asus-screenpad`: bogus backlight value | ✅ fixed upstream |
| P2 | Suspend: s2idle validation, S0i2.x | ✅ works, ~0.9%/h; S0i2.1 only, S0i2.2 blocked by CSE firmware (section 7) |
| P2 | Battery charge limit | 🔜 `charge_control_end_threshold`=100 (80% can be selected in KDE power settings) |
| P3 | `camera-ir-howdy`: IR face recognition; `presence`: lock when walking away | 🔜 |
| P3 | `audio-speaker-eq`: speaker EQ (PipeWire filter-chain) | 🔜 |

`tools/duo-kscreen` and `tools/kde-touch-setup.sh` were superseded by duo-rotate (`desktop-kde-duo`) and were removed.

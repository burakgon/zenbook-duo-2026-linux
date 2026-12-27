# display-dmc-firmware

Runs the display with the last good version of Intel's display microcontroller firmware (DMC v2.36). v2.38, in linux-firmware since 20261224, breaks Panel Replay on Panther Lake.

## The problem
- The DMC firmware switches the display hardware in and out of its low-power states. With v2.38, Panel Replay does not go idle in time while the boot splash is shown. The kernel log fills with `Timed out waiting for PSR Idle for re-enable`.
- Each Panel Replay setting change then waits 2 seconds. `display-psr-et-off` makes one at boot, which adds 10 seconds to the boot. Another Panther Lake owner also had a hang at power-off.
- Upstream report: [xe #10013](https://gitlab.freedesktop.org/drm/xe/kernel/-/issues/10013) (ThinkPad X1 Carbon Gen 14): errors in 5 of 6 boots with v2.38, none in 5 boots after going back to the previous linux-firmware, same kernels. In the graphics folders of the two packages only the DMC files differ.
- On this laptop: no error in 29 boots with v2.36 (kernels 7.2.9 to 7.3.6). The first boot with v2.38 (kernel 7.4.0) logged 79, and the boot-time setting took 10 s instead of 0.05 s. Back on v2.36 with the same kernel: none, and 0.09 s.

## What it changes
- Downloads `i915/xe3lpd_dmc.bin` v2.36 from the linux-firmware repository (tag 20261124, SHA-256 checked) and installs it as `/usr/lib/firmware/updates/i915/xe3lpd_dmc.bin`. The kernel and mkinitcpio look there first. The packaged file is not touched.
- Rebuilds the initramfs, which holds its own copy of the file. A reboot is needed.
- Does nothing if linux-firmware ships a version that is not affected.

## Check
```sh
./duo status display-dmc-firmware
journalctl -k -b | grep 'DMC firmware'                    # (v2.36)
journalctl -k -b | grep -c 'Timed out waiting for PSR'    # 0
```

## Undo
`sudo ./duo revert display-dmc-firmware`, then reboot.

## Notes
- This is a stopgap until linux-firmware ships a fixed version. `system-health` tells you when linux-firmware brings another DMC version, so the old one does not stay forever.
- Works with every kernel. Panther Lake models with display version 30.02 use another file (`xe3lpd_3002_dmc.bin`) and are not covered.

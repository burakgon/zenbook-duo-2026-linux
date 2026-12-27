# system-vmd-boot

Keeps Linux bootable when a BIOS update or a BIOS reset turns Intel VMD back on.

## The problem
- Intel VMD is a mode of the storage controller. With it on, the NVMe disk sits behind the VMD device and only the `vmd` driver can reach it.
- The BIOS of this laptop has VMD **on** by default (*Advanced → VMD setup menu → Enable VMD controller*, read from the menu data of BIOS 310 and 311). You may have turned it off for Linux.
- While VMD is off, mkinitcpio's `autodetect` hook leaves the `vmd` driver out of the boot image. If a BIOS update or "load defaults" then turns VMD on, the kernel starts but does not find its root disk.

## What it changes
- Installs `/etc/mkinitcpio.conf.d/zenbook-duo-vmd.conf` (`MODULES+=(vmd)`) and rebuilds the boot images. While VMD is off the driver finds no device and does nothing.

## Check
```sh
./duo status system-vmd-boot
readlink -f /sys/class/nvme/nvme0      # .../0000:55:00.0/... = VMD off, .../10000:e1:00.0/... = VMD on
```

## Undo
`sudo ./duo revert system-vmd-boot`

## Notes
- Not tested here with VMD on. It is the driver other UX8407AA owners boot with: their kernel logs in [xe #7764](https://gitlab.freedesktop.org/drm/xe/kernel/-/issues/7764) and [xe #9196](https://gitlab.freedesktop.org/drm/xe/kernel/-/issues/9196) show the disk as `10000:e1:00.0`.
- Not needed while VMD is on: mkinitcpio then adds the driver by itself.
- The update from BIOS 310 to 311 kept VMD off here (2026-12-28).

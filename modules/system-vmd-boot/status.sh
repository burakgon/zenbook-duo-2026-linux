# shellcheck shell=bash
# 0 = boots with VMD on or off, 1 = only while VMD stays off, 2 = not needed here.
# Behind VMD the disk has a PCI address of its own domain (10000:e1:00.0).
vmd=off
[[ $(readlink -f /sys/class/nvme/nvme0 2>/dev/null) == */pci1000[0-9]:* ]] && vmd=on

if [[ -f /etc/mkinitcpio.conf.d/zenbook-duo-vmd.conf ]]; then
	ok "the boot image has the driver for Intel VMD (VMD is $vmd now)"
	return 0
elif ! have mkinitcpio || [[ ! -e /sys/class/nvme/nvme0 ]]; then
	info "not needed: no NVMe disk, or the boot image is not made by mkinitcpio"
	return 2
elif [[ $vmd == on ]]; then
	info "not needed: VMD is on, so mkinitcpio adds its driver by itself"
	return 2
fi
warn "VMD is off: if a BIOS update or reset turns it on, Linux will not find its disk"
return 1

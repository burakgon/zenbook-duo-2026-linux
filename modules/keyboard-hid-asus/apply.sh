# shellcheck shell=bash
# hid-asus for the detachable keyboard: IDs (the touchpad stays on hid-multitouch),
# feature reports no longer than the device declares (stock sends 64 bytes, this keyboard
# takes 16 and times out), hotkey descriptor, key codes, profile key. For 7.4 this is the
# upstream driver queued for 7.5. On top of it, on every kernel: the handshake again after
# the touchpad set-up and a resume, Fn-lock off, the mic-mute LED, and the keyboard's
# battery report (5a 3d) kept out of the hotkeys.
duo_dkms_install "$MOD_DIR/dkms" zenbook-duo-hid-asus 1.8

# switch the running kernel over: reload hid-asus, rebind the ASUS control interface
if modinfo -n hid_asus 2>/dev/null | grep -q updates/dkms; then
	modprobe -r hid_asus 2>/dev/null || true
	modprobe hid_asus || true
	for d in /sys/bus/hid/devices/0003:0B05:1CD7.* /sys/bus/hid/devices/0005:0B05:1CD8.*; do
		[[ -e $d ]] || continue
		od -An -tx1 -v "$d/report_descriptor" | tr -d '\n' | grep -q '06 31 ff 09 76' || continue
		drv="$(basename "$(readlink "$d/driver" 2>/dev/null)" 2>/dev/null)"
		[[ $drv == asus ]] && continue
		[[ -n $drv ]] && echo "${d##*/}" >"/sys/bus/hid/drivers/$drv/unbind"
		echo "${d##*/}" >/sys/bus/hid/drivers/asus/bind || true
	done
fi

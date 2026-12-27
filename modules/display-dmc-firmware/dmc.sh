# shellcheck shell=bash
# Shared by apply.sh and status.sh.

DMC=i915/xe3lpd_dmc.bin # display 30.00, Panther Lake
DMC_OVERRIDE=/usr/lib/firmware/updates/$DMC
DMC_GOOD=2.36
DMC_BAD="2.38" # space-separated list of affected versions, xe #10013

# Version of the DMC image on stdin: minor and major at byte 88 of its CSS header.
dmc_image_version() { od -An -tu2 -j88 -N4 | awk 'NF == 2 {print $2 "." $1}'; }

# Version that linux-firmware ships (not the override).
dmc_packaged_version() {
	local f=/usr/lib/firmware/$DMC
	if [[ -f $f.zst ]]; then
		zstd -dcq "$f.zst"
	elif [[ -f $f.xz ]]; then
		xz -dc "$f.xz"
	else
		cat "$f" 2>/dev/null
	fi | dmc_image_version
}

# Version the driver loaded in this boot.
dmc_loaded_version() {
	journalctl -k -b --no-pager -o cat 2>/dev/null |
		sed -n 's|.*Finished loading DMC firmware i915/xe3lpd_dmc\.bin (v\([0-9.]*\)).*|\1|p' | tail -n 1
}

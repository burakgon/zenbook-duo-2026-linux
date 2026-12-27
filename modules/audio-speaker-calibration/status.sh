# shellcheck shell=bash
# 0 = values in the BIOS and a copy on the disk, 1 = one of them is missing, 2 = nothing to keep.
var=/sys/firmware/efi/efivars/CirrusSmartAmpCalibrationData-02f9af02-7734-4233-b43d-93fe5aa35db3
copy="$DUO_STATE_DIR/speaker-calibration.efivar"
values="$(od -An -v -tx1 -j12 "$var" 2>/dev/null | tr -d ' \n')"

if [[ $values == *[1-9a-f]* ]]; then
	if [[ -e $copy ]] && systemctl is-enabled -q zenbook-duo-speaker-calibration.service 2>/dev/null; then
		ok "speaker calibration is in the BIOS, with a copy on the disk"
		return 0
	fi
	warn "no copy of the speaker calibration: a BIOS update can delete it for good"
	return 1
elif [[ -e $copy ]] || grep -A1 "'AMP1 CAL_DATA_RB'" /var/lib/alsa/asound.state 2>/dev/null | grep -qE "value '?[0-9a-f]{40}"; then
	warn "speaker calibration is missing from the BIOS (an update deletes it), but can be restored"
	return 1
fi
info "nothing to keep: no speaker calibration in the BIOS and no copy of it"
return 2

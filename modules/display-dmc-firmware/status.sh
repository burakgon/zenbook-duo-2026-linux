# shellcheck shell=bash
# 0 = good firmware running, 1 = faulty one running or reboot pending, 2 = the packaged one is fine.
# shellcheck source=dmc.sh
source "$MOD_DIR/dmc.sh"

packaged="$(dmc_packaged_version)"
if [[ " $DMC_BAD " != *" $packaged "* ]]; then
	if [[ -e $DMC_OVERRIDE ]]; then
		warn "linux-firmware ships DMC v${packaged:-?} now, this module only replaces v$DMC_BAD: sudo ./duo revert $MOD_ID, then reboot"
	else
		info "not needed: linux-firmware ships DMC v${packaged:-?}"
	fi
	return 2
fi
loaded="$(dmc_loaded_version)"
if [[ $loaded == "$DMC_GOOD" && -e $DMC_OVERRIDE ]]; then
	ok "display firmware DMC v$loaded running (linux-firmware ships the faulty v$packaged)"
	return 0
fi
if [[ -e $DMC_OVERRIDE && -z $loaded ]]; then
	ok "display firmware DMC v$DMC_GOOD installed (run as root to see the running version)"
	return 0
elif [[ -e $DMC_OVERRIDE ]]; then
	warn "DMC v$DMC_GOOD installed, but v$loaded is running: reboot"
else
	warn "display firmware DMC v$packaged: Panel Replay timeouts, slow boot, possible hang at power-off"
fi
return 1

# shellcheck shell=bash
# linux-firmware 20261224 updated the display microcontroller firmware (DMC) to v2.38.
# With it Panel Replay does not go idle in time (xe #10013). Take v2.36 from the
# previous linux-firmware release and put it in firmware/updates, which the kernel and
# mkinitcpio both search first; the packaged file stays untouched.
# shellcheck source=dmc.sh
source "$MOD_DIR/dmc.sh"

url="https://gitlab.com/kernel-firmware/linux-firmware/-/raw/20261124/$DMC"
sha256=be1d24f6262aef0a4b8a69e739d2025df2ba7e924a1697b20f5ab59a7977fc71

packaged="$(dmc_packaged_version)"
if [[ " $DMC_BAD " != *" $packaged "* ]]; then
	info "linux-firmware ships DMC v${packaged:-?}, which is not affected: nothing to install"
	return 0
fi

image="$DUO_STATE_DIR/cache/xe3lpd_dmc-$DMC_GOOD.bin"
mkdir -p "$DUO_STATE_DIR/cache"
if ! sha256sum -c --status <<<"$sha256  $image" 2>/dev/null; then
	info "downloading DMC v$DMC_GOOD from linux-firmware (96 KB)"
	curl -fsSL --retry 3 -o "$image.part" "$url" || die "download failed: $url"
	sha256sum -c --status <<<"$sha256  $image.part" || die "checksum mismatch, refusing to use $url"
	mv "$image.part" "$image"
fi
duo_install_file "$image" "$DMC_OVERRIDE"
# system-health speaks up once linux-firmware ships something else than this
echo "$packaged" >"$DUO_STATE_DIR/modules/$MOD_ID/replaces"

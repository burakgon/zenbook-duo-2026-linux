# shellcheck shell=bash
# cachyos-ananicy-rules runs bluetoothd at idle CPU and I/O priority. Bluetooth LE
# keyboards and mice (the detached Duo keyboard, too) send every report through
# bluetoothd, so a busy system service holds up typing and pointer motion.
rules=/etc/ananicy.d
if ! grep -qs '"name": *"bluetoothd"' "$rules/00-default/Services/bluetoothd.rules"; then
	info "no ananicy rule for bluetoothd on this system: nothing to change"
	return 0
fi

# ananicy-cpp reads the directory unsorted and the last rule for a name wins. A new
# entry comes last on btrfs, but anywhere on ext4 (hash order): look for a name that
# comes after the package's 00-default/.
comes_last() { ls -U "$rules" | awk -v f="$1" '$0 == "00-default" {pkg = NR} $0 == f {own = NR} END {exit !(own > pkg)}'; }
dest=""
for name in zenbook-duo{,-1,-2,-3,-4,-5,-6,-7}.rules; do
	probe=""
	[[ -e $rules/$name ]] || { probe="$rules/$name" && : >"$probe"; }
	if comes_last "$name"; then dest="$rules/$name"; fi
	[[ -z $probe ]] || rm -f "$probe"
	[[ -z $dest ]] || break
done
[[ -n $dest ]] || die "no file name in $rules is read after 00-default/"
duo_install_file "$MOD_DIR/files/bluetoothd.rules" "$dest"
systemctl try-restart ananicy-cpp.service

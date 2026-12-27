# shellcheck shell=bash
# 0 = normal priority, 1 = idle priority, 2 = no ananicy rule for bluetoothd here.
if ! grep -qs '"name": *"bluetoothd"' /etc/ananicy.d/00-default/Services/bluetoothd.rules; then
	info "not needed: no ananicy rule for bluetoothd on this system"
	return 2
fi
if pid="$(pgrep -o -x bluetoothd)"; then
	class="$(ps -o cls= -p "$pid" | tr -d ' ')"
elif compgen -G '/etc/ananicy.d/zenbook-duo*.rules' >/dev/null; then
	class="TS" # Bluetooth is off; the rule waits for it
else
	class="IDL"
fi
if [[ $class == IDL ]]; then
	warn "bluetoothd runs at idle CPU priority: Bluetooth keyboard and mouse lag while a system service is busy"
	return 1
fi
ok "bluetoothd runs at normal CPU priority"
return 0

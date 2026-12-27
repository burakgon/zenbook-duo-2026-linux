# shellcheck shell=bash
# The script saves the calibration, or restores it if a BIOS update has already deleted it.
# Run it now for its message; the service repeats it whenever the sound card starts.
duo_install_file "$MOD_DIR/files/speaker-calibration" /usr/lib/zenbook-duo/speaker-calibration 0755
duo_install_file "$MOD_DIR/files/zenbook-duo-speaker-calibration.service" /etc/systemd/system/zenbook-duo-speaker-calibration.service
/usr/lib/zenbook-duo/speaker-calibration
systemctl daemon-reload
duo_enable_unit zenbook-duo-speaker-calibration.service

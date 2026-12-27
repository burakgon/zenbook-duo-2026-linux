# shellcheck shell=bash
# While VMD is off in the BIOS, mkinitcpio's autodetect hook leaves its driver out of the
# boot image. Put it in, so that the disk is found with VMD on as well.
duo_install_file "$MOD_DIR/files/zenbook-duo-vmd.conf" /etc/mkinitcpio.conf.d/zenbook-duo-vmd.conf
duo_need_initramfs

# audio-speaker-calibration

Keeps the speakers' calibration across BIOS updates, and puts it back if an update has already deleted it.

## The problem
- The two speaker amplifiers (CS35L56) use values that were measured for the speakers of each single laptop. They are in the EFI variable `CirrusSmartAmpCalibrationData`.
- The update from BIOS 310 to 311 deleted that variable here (2026-12-28). BIOS settings and boot entries stayed.
- Without it the amplifiers use the default values of their firmware. According to the [driver documentation](https://docs.kernel.org/sound/codecs/cs35l56.html) they then tend to protect the speakers more than necessary.
- The mixer settings are no longer saved at shutdown either: `alsactl store` stops at the missing values (`Cannot read control … AMP1 CAL_DATA_RB … No data available`).

## What it changes
- Installs `/usr/lib/zenbook-duo/speaker-calibration` and a service that runs it each time the sound card starts:
  - The variable is there: it keeps a copy in `/var/lib/zenbook-duo/speaker-calibration.efivar`.
  - The variable is gone: it takes the copy, or else the values in `/var/lib/alsa/asound.state`, gives them to the driver and writes the variable again. The speakers use them right away.
- The driver takes the values only for the chips they were measured on. The BIOS is written only after it has taken them.

## Check
```sh
./duo status audio-speaker-calibration
amixer -D hw:sofsoundwire cget name='AMP1 CAL_DATA_RB'      # numbers = in use, "No data available" = missing
amixer -D hw:sofsoundwire cget name='AMP1 CAL_SET_STATUS'   # 2 (Set) while sound is playing
```

## Undo
`sudo ./duo revert audio-speaker-calibration`. The variable and the copy stay.

## Notes
- Best applied **before** a BIOS update. Afterwards it still works as long as `asound.state` has the old values, and `alsactl` does not overwrite that file while they are missing.
- Tested after the update to 311: the variable made from `asound.state` has the same SHA-256 as the one BIOS 310 had. That was on the running system; the restore at boot by the service has not happened yet.
- The kernel needs `CONFIG_SND_SOC_CS35L56_CAL_SET_CTRL`; CachyOS has it. Without it a copy is still kept, but nothing is restored automatically.
- Values of another laptop do not help: they belong to other chips.

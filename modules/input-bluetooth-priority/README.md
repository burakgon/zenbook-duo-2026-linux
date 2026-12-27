# input-bluetooth-priority

Keeps Bluetooth keyboards and mice, the detached Duo keyboard included, responsive while a system service is busy.

## The problem
- Bluetooth LE keyboards and mice send every report through the `bluetoothd` daemon, which passes it on to the kernel (`uhid`).
- CachyOS sets process priorities with `ananicy-cpp`. Its rule for `bluetoothd` (type `BG_CPUIO`) gives it idle CPU and idle I/O priority, meant for background work.
- An idle-priority task gets almost no CPU time next to a busy task of the same group, and all system services share one group. Measured on this laptop with a process that wakes every 8 ms, like a 125 Hz mouse (20 busy threads, plus a system service with 4):

| | median delay | 95% | worst | later than 8 ms |
|---|---|---|---|---|
| idle priority (packaged rule) | 1.3 ms | 21.8 ms | 106 ms | 17% |
| normal priority (this module) | 0.06 ms | 0.3 ms | 1.6 ms | 0% |

- With only desktop programs busy (a big compile, for example), the difference is small: 1.7 ms against 2.0 ms at worst.

## What it changes
- Installs `/etc/ananicy.d/zenbook-duo.rules` with a normal-priority rule for `bluetoothd` and restarts `ananicy-cpp`. The packaged rule file is not touched.
- `ananicy-cpp` reads the directory in on-disk order and the last rule for a name wins. If `zenbook-duo.rules` would be read before the packaged rules (possible on ext4), the module picks a name that is read after them (`zenbook-duo-1.rules`, …).

## Check
```sh
./duo status input-bluetooth-priority
ps -o cls,ni,comm -C bluetoothd    # TS = normal, IDL = idle priority
```

## Undo
`sudo ./duo revert input-bluetooth-priority`, then `sudo systemctl restart ananicy-cpp bluetooth` or reboot.

## Notes
- Only for systems with the `cachyos-ananicy-rules` package; elsewhere `./duo list` shows it as n/a.

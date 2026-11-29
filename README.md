# rpi-void

The system side of **hyperborea**, a Raspberry Pi 4 Model B Rev 1.5 (8 GB)
running **Void Linux aarch64-musl**. It is a rice for
[ricegen](https://github.com/vonmusl/ricegen) (alias `rgen`), an lbu-style overlay manager.
`overlay/` is this machine's customised root filesystem:
`overlay/etc/unbound/unbound.conf` is `/etc/unbound/unbound.conf`.

The repo stands on its own: with git, a POSIX shell, doas and ricegen
(installed with git, see its README) it can rebuild the system side of
this machine. The user side (`$HOME`) is a separate repo,
[dotfiles](https://github.com/vonmusl/dotfiles); [Provides](#provides) lists what this system gives
it.

## Contents

| Path | What |
|---|---|
| `overlay/` | The customised files, at their path under `/`. Written by `ricegen commit`, installed by `ricegen apply`. |
| `overlay/rice.toml` | This rice's settings: name, target `/`, `os_id = "void"`, the hooks' deps, `git_commit = false`. Everything else is ricegen's default for `/`. |
| `overlay/rice.sh` | The Void hooks: package defaults from xbps, the generated lists, missing packages after apply. |
| `overlay/.riceinclude` | The known paths. A commit tracks the ones that differ from their package default. |
| `overlay/.riceignore` | Never tracked: secrets, account databases, xbps leftovers. |
| `packages.txt` | Manually installed xbps packages (the "world"). Generated. |
| `flatpaks.txt` | Installed flatpak apps. Generated. |
| `sysinfo.txt` | uname, stable fastfetch fields, user and groups. Generated (`fastfetch.jsonc`). |
| `bin/rpi-kernel-update` | Installs or updates Raspberry Pi's prebuilt kernel as an xbps package. See [Kernel](#kernel). |
| `bin/register-qemu` | Registers the x86_64 binfmt handler (root, once per boot). |
| `mise.toml` | Optional `mise run <task>` shortcuts for the commands below. |
| `check.sh`, `CONVENTIONS.md` | Repo rules and their check. |

Scripts run from the repo (`bin/...`). Nothing here is installed into
`PATH`. The four control files in `overlay/` never reach the system.

## Using it

```sh
ricegen init .     # once per machine: register this rice (unique name and root)
ricegen status     # what changed since the last commit, and modified config
                   # files that aren't known yet
ricegen diff       # the full diff
ricegen commit     # system -> overlay/: shows the diff, asks [y/n]
ricegen apply      # overlay/ -> system, through doas: shows the diff, asks
cd overlay/etc && ricegen include foo.conf    # edit the lists (-r removes;
                   # ignore PATH for .riceignore), relative to where you are
ricegen package    # overlay/ as an Alpine apkovl (rpi-void.apkovl.tar.gz)
```

Then record the result with git. With mise: `mise run status`, `mise run
commit`, and so on.

How this repo uses ricegen:

- **Only changes are kept.** A known file that matches what its xbps
  package installed is left out (xbps keeps the checksums in
  `/var/db/xbps/.<pkg>-files.plist`). `rc.local`, `dhcpcd.conf` and
  `sshd_config` are known but stock today, so they aren't in `overlay/`.
  They get tracked the day they change.
- **Enabled services are their symlinks**:
  `overlay/etc/runit/runsvdir/default/<name>` → `/etc/sv/<name>`, like
  `etc/runlevels/` in an Alpine apkovl. apply enables them; it never
  disables one.
- **The tracker** is `/var/lib/rpi-void/tracker`: the rice's name and a
  hash of `overlay/` as of the last sync. apply writes it. commit asks for
  an override without it, or when `overlay/` moved (a `git pull`), so
  another machine's files can't overwrite this one's by mistake.
- **git is left to you** (`git_commit` is off): commit writes files, you
  record them.
- **apply** saves every file it replaces in
  `/var/lib/rpi-void/replaced/<time>/` and never deletes anything.
- **Adding a file:** create or edit it on the system, then `ricegen include
  PATH` (from inside `overlay/`) and `ricegen commit`. Or write it into
  `overlay/` and run `ricegen apply` straight away. Until then, `status` shows it as "gone from the
  system", and a commit would drop it.

## The machine

- **Init:** runit, no systemd. Seat access through `seatd`, no elogind, so
  the user's `~/.profile` creates `XDG_RUNTIME_DIR`.
- **Session:** sway, started from tty1 with `dbus-run-session sway`. No
  display manager.
- **Audio:** PipeWire. The two symlinks in
  `overlay/etc/pipewire/pipewire.conf.d/` make it spawn WirePlumber and
  pipewire-pulse itself, because runit has no per-user services to do it.
  They point at Void's example snippets.
- **Privilege:** doas (opendoas). `overlay/etc/doas.conf` also lets the
  `waybar` group read the root-only `cpuinfo_cur_freq` without a password.
- **Network:** wpa_supplicant and dhcpcd. unbound is the local resolver,
  doing DNS over TLS to Quad9. resolvconf points `resolv.conf` at it.
  WireGuard through `wg-quick`.
- **Time:** chrony (the runit service is named `ntpd`, a symlink to
  `chronyd`). The Pi has **no RTC**, so until chrony syncs, the clock starts
  near 1970, and files written that early get 1970 mtimes.
- **Clocks** (`overlay/boot/config.txt`, `[pi4]`), held at their maximum
  (minimum = maximum): the ARM at `arm_freq=2100` (stock 1800), and the GPU
  blocks (core, V3D, H.264, ISP, HEVC) at `gpu_freq=550` (stock 500).
  `gpu_mem=256`. It needs active cooling. Above 80 °C the firmware
  throttles.
  - The clocks were first fixed to fight HDMI blackouts, which turned out to
    be dirt on the board ([Known issues](#known-issues)). The core at 550 MHz
    only made them rarer. The clocks stay for speed.
  - The `*_min` settings hold the clocks, not `force_turbo=1`, which together
    with `over_voltage` sets the warranty bit for good.
  - **Test clock and voltage changes with a test boot**
    ([Testing a boot config](#testing-a-boot-config)). `over_voltage=4` and
    `v3d_freq=750` both failed to boot to a picture, and the SD card had to
    be fixed from another machine. `gpu_freq=750` ran the core at 750 MHz at
    stock voltage, and the HDMI output blacked out under GPU load. All three
    were tried while the board was still dirty, so they may deserve a retest.
- **Bluetooth:** the built-in controller, enabled with `dtparam=krnbt=on`.
  `bluez` provides `bluetoothd`, a runit service. The user must be in the
  `bluetooth` group. `libspa-bluetooth` lets PipeWire use Bluetooth audio.
  The analog jack is disabled. Void's `rpi-kernel` breaks Bluetooth, so the
  Pi boots Raspberry Pi's kernel; see [Kernel](#kernel).
- **Display:** `hdmi_mode=16` (1080p60).
- **Foreign binaries:** glibc and x86_64 programs run in bubblewrap rootfs
  trees (the dotfiles' `uwrap` family). x86_64 runs through `qemu-x86_64`
  (`qemu-user-static`) via binfmt_misc, registered by `bin/register-qemu`.

## Kernel

The Pi boots Raspberry Pi's own prebuilt kernel (6.18.50), not Void's
`rpi-kernel`. Void's 6.12.114_1 breaks Bluetooth: a stable backport made
every `getsockopt()` on an L2CAP socket fail with EOPNOTSUPP, so
`bluetoothd` cannot register the adapter ([void-packages
#63791](https://github.com/void-linux/void-packages/issues/63791)). Raspberry
Pi fixed it in their 6.12 tree on 2026-10-30, and 6.18 never had it.

`bin/rpi-kernel-update` installs that kernel as the local xbps package
**`rpi-kernel-bin`**:

- It fetches the newest release tag of
  [raspberrypi/firmware](https://github.com/raspberrypi/firmware), the build
  Raspberry Pi OS ships (6.18.50 as of tag 1.20260915). It downloads only
  `kernel8.img`, the device trees, the overlays and the `-v8+` modules,
  about 35 MB.
- It packages them with `xbps-create` into a local repository
  (`~/.cache/rpi-kernel-bin/repo`) and installs it with `doas xbps-install`.
  xbps tracks every file and removes the old modules on update.
- The kernel goes into **`/boot/rpi/`**. Void's `rpi-kernel` stays installed
  in `/boot` as the fallback. The firmware boots `/boot/rpi/` only when the
  config says `os_prefix=rpi/`, and ignores that line if `rpi/kernel8.img`
  or the board's `.dtb` is missing. `cmdline=/cmdline.txt` (an absolute
  path, so the prefix doesn't apply) keeps one shared command line.
  `overlay/boot/config.txt` ends with both lines.
- `bin/rpi-kernel-update -n` checks for a newer release. Run it without
  `-n` to update (it answers xbps's prompt with you), then reboot.
- **Back to Void's kernel:** remove the two lines from `/boot/config.txt`,
  or delete `/boot/rpi/kernel8.img`, and reboot.

On a fresh install, `ricegen apply` installs `config.txt` with both lines,
but the Pi keeps booting Void's kernel until `bin/rpi-kernel-update` has put
one in `/boot/rpi/`. Try boot changes with a test boot first
([Testing a boot config](#testing-a-boot-config)).

The firmware (`/boot/start4.elf`) is still Void's `rpi-firmware`, an older
build than the kernel's release.

## Testing a boot config

A `config.txt` that doesn't boot has to be fixed from another machine.
Test every change to it for one boot first:

1. Write the changed config to `/boot/tryboot.txt`, not `config.txt`.
2. `doas vcmailbox 0x00038064 4 4 1` sets the firmware's one-time tryboot
   flag. Void's `reboot` can't pass `"0 tryboot"`; the kernel deliberately
   keeps a flag set this way.
3. `doas reboot`. That one boot reads `tryboot.txt`. The next normal boot,
   or a power cycle, reads `config.txt` again, so a test that fails to boot
   undoes itself.
4. If it works, copy it over `/boot/config.txt`, remove `/boot/tryboot.txt`
   and `ricegen commit`.

## Fresh install

1. **Base.** Flash Void's aarch64-musl Raspberry Pi image. Create the user
   `aghost` with zsh as its login shell.
2. **Packages.** `doas xbps-install -Su $(cat packages.txt)`, then
   `flatpak install flathub $(cat flatpaks.txt)`. `shellcheck` is not
   packaged for aarch64: install the static release binary from
   <https://github.com/koalaman/shellcheck/releases> by hand.
3. **This repo.** Install ricegen (see its README), clone this repo, then
   `ricegen init .` and `ricegen apply` inside it. That installs
   the boot config, the `/etc` files, the PipeWire snippets, and enables the
   services. Check the root device in `overlay/boot/cmdline.txt` and
   `overlay/etc/fstab` first.
4. **Groups.**
   ```sh
   doas groupadd waybar
   doas usermod -aG wheel,audio,video,input,_seatd,waybar,bluetooth aghost
   ```
   `waybar` exists only for the doas rule. `bluetooth` comes with `bluez`.
   Group changes apply from the next tty login, not on a sway restart.
5. **Secrets, from a backup:** `/etc/wpa_supplicant/wpa_supplicant.conf`,
   `/etc/wireguard/*`.
6. **Kernel:** `bin/rpi-kernel-update`, then reboot. See [Kernel](#kernel).
7. **binfmt for x86_64**, each boot: `doas bin/register-qemu`, or call it by
   its full path from `/etc/rc.local`.
8. **The user side:** clone the dotfiles and follow their README.

## Provides

What this system gives a home repo such as the dotfiles:

- sway, swaylock, swayidle, waybar, foot, wofi, and a `seatd` seat.
- PipeWire with WirePlumber and pipewire-pulse running (the snippets above),
  `wpctl`, `pactl`.
- doas, with the `waybar` group allowed to read `cpuinfo_cur_freq`.
- `bluetoothd` with the user in `bluetooth`; `bluetuith`.
- qutebrowser with `qt6-wayland` and `python3-adblock`; the Windows-metric
  fonts (Liberation, Carlito, Caladea) plus DejaVu.
- zsh, mise, socat, jq, eza, zoxide, starship, direnv, fzf, pv, iw.
- bubblewrap, `qemu-user-static` and the binfmt registration for the
  rootfs wrappers.

`packages.txt` has the full list.

## History: Gentoo

This Pi used to run Gentoo (musl, aarch64). Its system configuration lives
in [rpi-gentoo](https://github.com/vonmusl/rpi-gentoo), another rice.

## Known issues

- **HDMI blackouts: fixed by cleaning the board (2026-11-29).** The monitor
  kept losing the signal for a moment while rendering carried on. At first
  it happened on screen updates, later under any heavy CPU load: a video, or
  a plain busy loop with a still screen. On kernel 6.12 it showed as light
  flicker, on 6.18 as blackouts. The Pi saw nothing: no HVS underrun
  (debugfs `hvs_underrun` stayed 0), no throttling or undervoltage
  (`get_throttled` 0x0), steady core voltage and clocks, no kernel message.
  - The cause was physical. The blackouts stopped once the dust was blown
    off the board, and stayed gone on the old power supply. The likely
    mechanisms are dust bridging contacts, or a connector reseated during
    the cleaning.
  - If they come back: power off, clean the board (soft brush or compressed
    air, not breath), and reseat the micro-HDMI plug before changing any
    config.
  - Software only changed how often it happened. Holding the core at
    550 MHz and switching to 720p made the blackouts rarer. The `hdmi_*`
    lines, the CPU governor, a core held at 500 MHz, `force_turbo` and deep
    color changed nothing. A different power supply seemed to fix it, but
    only because the board was cleaned during the swap.
- **The screen never woke after swayidle's screen-off.** The dotfiles work
  around it (`outputs-on`). Suspected trigger: `hdmi_force_hotplug=1`,
  `hdmi_group=1` and `hdmi_mode=16`, which the firmware turns into
  `video=HDMI-A-1:1920x1080M@60D`. Untested: a boot without those lines.
- **The analog jack is disabled** (`dtparam=audio=on` commented out). The
  jack (PWM) and Bluetooth (UART) don't share hardware, so it can come back.
  When it was enabled it never worked, because the firmware passes
  `snd_bcm2835.enable_headphones=0`. Appending
  `snd_bcm2835.enable_headphones=1` to `cmdline.txt` is the untested fix.
- `/boot` (FAT, mmcblk0p1) was flagged "not properly unmounted" after forced
  reboots. Check it with `/boot` unmounted: `doas umount /boot && doas
  fsck.vfat -a /dev/mmcblk0p1 && doas mount /boot`.
- `config.txt` still has `initramfs initramfs-linux.img followkernel`, but
  no such file exists, so the line does nothing.
- Leftovers: Android-style folders (`DCIM`, `Music`, …) on `/boot`, which
  appeared when the SD card was mounted on another device, and empty
  `/usr/lib/modules/*` and `/usr/src/kernel-headers-*` directories from
  kernel packages removed earlier. All harmless.

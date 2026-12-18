# Node Rescue / Video Output Investigation Notes

## Situation

Node failed to boot after updating kernel from 6.18.68 to 7.3.9 (CVE-2026-145930 fix).
- systemd-boot menu displayed, but black screen after selecting any generation
- No network connectivity
- `/boot` partition (500M) was full of accumulated kernel/initrd files

## Root cause of boot failure

1. `/boot` partition filled up because `boot.loader.systemd-boot.configurationLimit` only
   limits **loader menu entries**, not the underlying kernel/initrd files in `/boot/EFI/nixos`.
   Old files accumulated over many generations.

2. The NixOS bootloader installer copies kernel/initrd files for **all generations in the
   system profile**, regardless of `configurationLimit`. With 7 generations (~546M of files)
   and a 500M `/boot`, the install failed with "No space left on device".

3. The ZFS pool `tank` was left in a "previously in use" state, which could also cause boot
   to hang during pool import.

4. On top of all that, node's **ASUS B450M-A II** was running a very old UEFI firmware
   **(BIOS 2409, Dec 2020)**. This firmware's implementation of the
   `LINUX_EFI_INITRD_MEDIA_GUID` protocol hangs in the kernel's EFI stub with kernels
   >=6.18.58 (across all branches: 6.6.x, 6.12.x, 6.18.x, 7.x). The bootloader choice
   (systemd-boot vs GRUB2) does **not** matter — the kernel's own EFI stub reads the initrd
   via this firmware protocol and hangs on the old firmware.

## Actions taken

- Booted from NixOS 24.11 minimal installer USB
- Imported ZFS pool with `zpool import -f tank`
- Mounted `/dev/nvme0n1p2` as `/mnt` and `/dev/nvme0n1p1` as `/mnt/boot`
- Deleted old system generations 366-371, leaving 372, 373, 374
- Reinstalled systemd-boot bootloader with only 3 generations (~231M on `/boot`)
- Set default boot to generation **373 (kernel 6.18.68)** — last known-good generation
- Cleanly exported ZFS pool before reboot

## Video output investigation (live installer)

Live installer boots and produces video on the same hardware.

| | Live installer | Node gen 373 |
|---|---|---|
| Kernel | `6.6.94` | `6.18.68` |
| GPU | AMD Picasso/Raven 2 (Radeon Vega) `[1002:15d8]` | same |
| Driver | `amdgpu` | `amdgpu` |
| Boot params | `boot.shell_on_fail nohibernate loglevel=4` | `nohibernate root=fstab loglevel=4 lsm=landlock,yama,bpf` |

### Observations

- Hardware/GPU is functional; installer initializes `amdgpu` successfully.
- Node uses much newer kernels (6.18 / 7.3). `amdgpu` behavior may differ.
- Installer's `boot.shell_on_fail` is useful for debugging boot hangs.

## Recommended next steps

1. **Reboot node** into generation 373 (6.18.68) and confirm it comes back online.
2. If 6.18.68 boots, test whether the repo change to 7.3.9 still causes a hang.
3. If 7.3.9 hangs, add debug kernel params before rebuilding:
   ```nix
   boot.kernelParams = [ "boot.shell_on_fail" ];
   ```
   If still black, try GPU workarounds:
   ```nix
   boot.kernelParams = [ "amdgpu.dc=0" "boot.shell_on_fail" ];
   # or
   boot.kernelParams = [ "nomodeset" "boot.shell_on_fail" ];
   ```
4. Long-term: set up periodic cleanup of `/boot/EFI/nixos` old files, or limit system
   generations so `/boot` can't fill up again. Consider a larger `/boot` partition.

## Final resolution

### The real fix: update the UEFI firmware

Testing showed that **6.6.165, 6.12.122, 6.18.66+, and 7.3.9 all fail to boot**, while **6.18.57** works.
The hang occurs after:

```text
EFI stub: Loaded initrd from LINUX_EFI_INITRD_MEDIA_GUID device path
```

Attempting to work around this via **GRUB2** (which uses the traditional `initrd=` command
line) **did not help** — the kernel's EFI stub still detects and uses the firmware's
`LINUX_EFI_INITRD_MEDIA_GUID` protocol regardless of which bootloader loaded it.

Updating the **ASUS B450M-A II BIOS** from **Version 2409 (Dec 2020)** to **Version 4655
(Aug 2026)** **fixed the problem entirely**. The new firmware (AGESA ComboV2 PI 1.2.0.12)
handles the EFI initrd protocol correctly, and all kernels work with any bootloader.

BIOS update path:
- Download: https://www.asus.com/motherboards-components/motherboards/prime/prime-b450m-a-ii/helpdesk_bios
- Latest: **Version 4655** (2026/08/27), file: `PB450MA2.CAP`
- Method: EZ Flash 3 from BIOS setup, requires a **single FAT16/32 USB stick**
- After update: load **Optimized Defaults**, verify boot order has "Linux Boot Manager" first

### Current node state

Since the BIOS update resolved the underlying firmware bug, the node can now use a standard
nixpkgs kernel. The repo now:

- Uses **`pkgs.linuxPackages_6_12`** from nixpkgs (no custom source build), matching the
  kernel used in the nixpkgs channel
- Uses **systemd-boot** (no need for GRUB2 workaround)
- Keeps **`configurationLimit = 3`** to prevent `/boot` from filling up
- The Custom **6.18.57** build is **no longer needed** and was reverted (it also had
  `modDirVersion` build failures in CI)

```nix
boot.kernelPackages = pkgs.linuxPackages_6_12;

boot.loader.systemd-boot.enable = true;
boot.loader.systemd-boot.configurationLimit = 3;
```

**Lessons learned:**
1. `/boot` at 500M is tight — clean up old generations regularly
2. A ~6-year-old UEFI firmware can cause subtle boot handoff issues that look like
   kernel problems
3. The `LINUX_EFI_INITRD_MEDIA_GUID` hang is a firmware-level issue, not a kernel or
   bootloader issue

## Future CVE fix options

**No longer needed** — the BIOS update to Version 4655 (AGESA 1.2.0.12) resolved the EFI
initrd handoff issue entirely. Any modern kernel in nixpkgs now works on this hardware.

## Current node state

- Running generation **381** (NixOS 27.05, kernel **6.12.122**)
- BIOS updated to **Version 4655** (AGSESA 1.2.0.12, Aug 2026)
- Repo targets standard **`linuxPackages_6_12`** with **systemd-boot**
- No more custom kernel builds needed

## Next steps

- [x] Update BIOS firmware to **Version 4655** — fixed the EFI initrd hang
- [x] Move to standard **pkgs.linuxPackages_6_12** from nixpkgs
- [x] Remove custom 6.18.57 kernel build
- [x] Keep **systemd-boot** with **configurationLimit = 3**
- [ ] Deploy new config (CI build), node should boot any modern kernel

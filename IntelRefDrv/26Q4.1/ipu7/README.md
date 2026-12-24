# IPU7 (PTL / IPU75XA) setup scripts for release 26Q4.1

Based on [Intel-MIPI-CSI-Camera-Reference-Driver `release/26Q4.1`](https://github.com/intel/Intel-MIPI-CSI-Camera-Reference-Driver/tree/release/26Q4.1).

## Important Notice

**These scripts are for PTL (IPU75XA) only.** Supported Ubuntu/kernel combinations per the 26Q4.1 release:

| Ubuntu  | Intel Kernel Overlay | Canonical Kernel |
|---------|----------------------|------------------|
| 24.04.4 | 6.17                 |                  |
| 24.04.4 | 6.18 (BKC)           | 6.17             |
| 26.04   | 6.18                 | 7.0              |

## Component versions

| Component                                                       | Commit ID                                  | Note                       |
|-----------------------------------------------------------------|--------------------------------------------|----------------------------|
| [ipu7-camera-bins](https://github.com/intel/ipu7-camera-bins)   | `0525cdfb501b56dcffbacd4e46a13c63ab0f2866` |                            |
| [ipu7-camera-hal](https://github.com/intel/ipu7-camera-hal)     | `a78ca0eee0adacc92914176099910966ec84561c` | fetched from `pull/83/head` |
| [icamerasrc](https://github.com/intel/icamerasrc/tree/icamerasrc_slim_api) | `7517af78f49a18dde6de86042055aa14ebe6d184` |                 |
| Intel-MIPI-CSI-Camera-Reference-Driver (DKMS)                   | branch `release/26Q4.1`                    | no extra patch             |

## Usage

Run all scripts from the same (empty) working directory; sources are cloned into the current directory.
Every script accepts `--dry` to print the commands without executing them.

```bash
mkdir -p ~/ipu7_26Q4.1 && cd ~/ipu7_26Q4.1
<path-to-this-folder>/1_do_clone_sources.sh
<path-to-this-folder>/2_do_install_camera_bins.sh
<path-to-this-folder>/3_do_build_camera_hal.sh
<path-to-this-folder>/4_do_build_icamerasrc.sh
<path-to-this-folder>/5_do_clone_dkms_driver.sh
<path-to-this-folder>/6_do_build_dkms.sh
<path-to-this-folder>/7_do_post_install.sh
```

| Script                          | Description |
|---------------------------------|-------------|
| `1_do_clone_sources.sh`         | Clone ipu7-camera-bins, ipu7-camera-hal and icamerasrc and check out the 26Q4.1 commits |
| `2_do_install_camera_bins.sh`   | Install firmware, libraries, headers and pkgconfig files from ipu7-camera-bins |
| `3_do_build_camera_hal.sh`      | Build and install ipu7-camera-hal (`IPU_VERSIONS="ipu75xa;ipu8"`, static graph, `DYNAMIC_PAC_BUFFERS=10`) |
| `4_do_build_icamerasrc.sh`      | Build and install the icamerasrc GStreamer plugin |
| `5_do_clone_dkms_driver.sh`     | Clone Intel-MIPI-CSI-Camera-Reference-Driver `release/26Q4.1` with submodules |
| `6_do_build_dkms.sh`            | Build and install the `ipu-camera-sensor/0.1` DKMS module for the running kernel |
| `7_do_post_install.sh`          | Set permissions and udev rule, write environment to `/etc/profile.d/ipu7-camera.sh` (moves exports left in `/etc/profile` by older versions, backup `/etc/profile.ipu7.bak`), then reboot after 60 s (`--no-reboot` to skip) |
| `8_post_check.sh`               | After reboot, detect the IPU version and loaded firmware from dmesg and check that the files and settings from scripts 2-4 and 7 are in place |

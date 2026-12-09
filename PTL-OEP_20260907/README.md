# Camera setup on Panther Lake (PTL) with Ubuntu 24.04 (noble)

> **Disclaimer:** This is a quick guide, not an official document. The full
> official documentation is on the Open Edge Platform site:
> <https://docs.openedgeplatform.intel.com/>

## 1. Install the packages

```bash
sudo wget -O- https://eci.intel.com/repos/gpg-keys/GPG-PUB-KEY-INTEL-ECI.gpg \
  | sudo tee /usr/share/keyrings/eci-archive-keyring.gpg > /dev/null

echo "deb [signed-by=/usr/share/keyrings/eci-archive-keyring.gpg] https://eci.intel.com/repos/$(source /etc/os-release && echo $VERSION_CODENAME) isar main" \
  | sudo tee /etc/apt/sources.list.d/eci.list
echo "deb-src [signed-by=/usr/share/keyrings/eci-archive-keyring.gpg] https://eci.intel.com/repos/$(source /etc/os-release && echo $VERSION_CODENAME) isar main" \
  | sudo tee -a /etc/apt/sources.list.d/eci.list

sudo apt-get update

sudo apt install gstreamer1.0-tools libgstreamer1.0-0 gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-plugins-bad
sudo apt install vainfo gstreamer1.0-icamera libcamhal-ipu75xa libcamhal-ipu75xa-common libcamhal0
sudo apt install acpica-tools v4l-utils dkms
```

## 2. Install libva and the Intel media driver for icamerasrc DMABuf

The Ubuntu libva and iHD packages do not support the PTL GPU. Without this
step, icamerasrc with `memory:DMABuf` caps fails with
`Couldn't create a VA DRM display`.

```bash
sudo wget -O /etc/apt/trusted.gpg.d/intel-linux-overlay.gpg \
  https://download.01.org/intel-linux-overlay/ubuntu/E6FA98203588250569758E97D176E3162086EE4C.gpg

echo 'deb https://download.01.org/intel-linux-overlay/ubuntu/ noble main non-free' \
  | sudo tee /etc/apt/sources.list.d/intel-PTL.list

sudo tee /etc/apt/preferences.d/intel-PTL-media <<'PIN'
Package: libva* libigdgmm* intel-media-va-driver* libigfxcmrt* vainfo
Pin: release o=intel-iot-linux-overlay-noble
Pin-Priority: 2000
PIN

sudo apt-get update
sudo apt-get install libva2 libva-drm2 libva-x11-2 libva-wayland2 libva-glx2 \
  libigdgmm12 intel-media-va-driver-non-free vainfo
```

Verify:

```bash
vainfo --display drm --device /dev/dri/renderD128
# vainfo: Driver version: Intel iHD driver for Intel(R) Gen Graphics - 26.2.2 ()
```

If `vainfo` tries to open `xe_drv_video.so` and fails, set
`export LIBVA_DRIVER_NAME=iHD`.

## 3. Install the intel-mipi-gmsl DKMS driver and the SSDT

1. Check that the DKMS package is available:

   ```bash
   apt policy intel-mipi-gmsl-dkms
   # intel-mipi-gmsl-dkms:
   #   Installed: (none)
   #   Candidate: 20260907-0eci7
   ```

2. Install the DKMS package:

   ```bash
   sudo apt install intel-mipi-gmsl-dkms
   ```

   When prompted, select `maxim-serdes`:

   ![Select maxim-serdes](assets/1.png)

   Then select `custom-board`:

   ![Select custom-board](assets/2.png)

3. Verify that the driver is installed:

   ```bash
   dkms status
   # intel-mipi-gmsl-dkms/20260907-0eci7, 7.0.0-31-generic, x86_64: installed
   # intel-mipi-gmsl-dkms/20260907-0eci7, 7.0.0-42-generic, x86_64: installed
   ```

4. Go to the folder that contains the ASL files, then build and install the
   SSDT:

   ```bash
   cd <folder with the ASL files>
   sudo /usr/share/camera/acpi/gen_ssdt.sh ./<your_board>.asl
   ```

5. Reboot.

## 4. Configure the media pipeline

After the reboot, configure all detected cameras:

```bash
sudo /usr/share/camera/acpi/mc-setup.sh
```

## 5. Example

Test the camera:

```bash
gst-launch-1.0 -e -v icamerasrc num-vc=1 scene-mode=auto device-name=acpi-1 io-mode=dma_mode printfps=true '!' 'video/x-raw(memory:DMABuf),drm-format=UYVY,width=1920,height=1536' '!' fpsdisplaysink video-sink=glimagesink sync=false
```

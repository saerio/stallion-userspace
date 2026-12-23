# Stallion Nura userspace

Source inputs for building the ordinary Nura v26.12 systemd/Phosh userspace for Google Pixel 10a (`stallion`, ARM64). The matching [R11 kernel source](https://github.com/saerio/stalion-linux-kernel/commit/cfdb8ee009cdc2f29b71e06994fca992910c064f) is separate.

In a disposable native ARM64 Linux build VM, install Bash, curl, GNU coreutils and GNU tar. From this checkout run:

```sh
sudo ./build/build-rootfs.sh "$PWD/out-r11"
```

This prepares a fresh `out-r11/rootfs` directory using the checked Alpine 3.25.1 bootstrap, signed Alpine/Nura packages, the R11 world list, and the board overlay. The script refuses to use an existing output directory. It doesn't touch a phone, generate a flash image, enable board services, create a login, or add Flatpak remotes. Package repository URLs and upstream source versions are recorded; the distro repositories are mutable, so this isn't a bit-for-bit archive of historical packages.

See [the input and build notes](docs/BUILD-INPUTS.md) for the custom Phoc and Phosh builds, optional services, kernel module requirements and firmware boundary. The initial verification covers package resolution, patch application and overlay staging. A new native package transaction, full image boot and physical validation were not run for this source import.

## Build partition image files

The [offline image tools](image-tools/README.md) package `boot.img`, `vendor_kernel_boot.img`, and raw or Android-sparse ext4 `userdata.img`. They need compiled kernel outputs, a reviewed local vendor ramdisk staging tree, the verified board layout, and a fresh rootfs. They do not build other partitions or touch a connected device.

# Remaining build inputs

`stallion-r11-header.tsv` records the non-device-specific fields of the observed Nura R11-family v4 layout. The combined builder uses these zero-command-line defaults. The profile is for this known layout, not for the other boot images of a Pixel or for another board. Use the lower-level packer if the inputs are for a different layout. Supply each verified capacity explicitly instead of using a prior image size as a capacity.

Bring these inputs to the builder:

1. Uncompressed ARM64 `Image` and matching `zumapro-stallion.dtb` from the same R11 kernel build. Build/install the kernel modules from that same output (`make ... modules_install INSTALL_MOD_PATH=/path/to/staged/rootfs`), then check the kernel release and module tree together. No kernel, DTB or module binary is vendored here.
2. A reviewed local vendor ramdisk staging tree, with executable `init`, architecture-matched early userspace and its dependency closure, and the matching early modules. `make-vendor-cpio.sh` packages this input. The historical early init and its policy were not recovered as a standalone reviewed source input for this release. A synthetic test init does not replace it. Don't copy an old ramdisk or an existing userdata partition into a release build as a substitute for reviewed source.
3. A clean rootfs from `build/build-rootfs.sh`, plus any local account/session provisioning, and firmware you are permitted to use. Stock board WLAN/BT files stay local and are read from the board's active vendor filesystem by the existing runtime logic, not copied into build sources. The Mali helper separately downloads the pinned public firmware and its license for the builder to review; it doesn't copy from a device or auto-install firmware. If using that firmware, place the compressed file in the staged root at `usr/lib/firmware/arm/mali/arch11.8/mali_csffw.bin.zst` with the license retained alongside your distribution material.
4. Target capacities for all three image outputs and a rootfs layout that matches your reviewed init. The combined builder checks the two passed-in byte limits and the ext4 output size, but it doesn't discover values from hardware or verify a complete device boot.

### Pinned tools

```sh
./image-tools/tools/fetch-aosp-mkbootimg.sh ./local-mkbootimg
./image-tools/tools/fetch-mali-firmware.sh ./local-mali
```

The optional firmware setup requires `curl`, GNU coreutils and `zstd`. AOSP tool setup needs Git and Python. Keep downloaded build inputs outside the repository.

```sh
./image-tools/tools/build-all-r11.sh \
  ./local-mkbootimg /path/to/Image /path/to/zumapro-stallion.dtb \
  /path/to/reviewed-vendor-tree /path/to/staged/rootfs \
  "$BOOT_CAPACITY_BYTES" "$VENDOR_CAPACITY_BYTES" "$USERDATA_SIZE_MIB" ./out-images --sparse
```

Omit `--sparse` for raw ext4. The result is three image files and `SHA256SUMS`. Nothing here reads a handset, changes boot verification or boot state, signs an image, or installs it.

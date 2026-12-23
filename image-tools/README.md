# Stallion partition-image build tools

Offline packaging tools for the ordinary Nura R11 image layout. They write new files only, never inspect or write a connected phone, and do not change signing or verification policy. Output files are build artifacts, not evidence that a device will accept or boot them.

| Tool | Output | Required input |
| --- | --- | --- |
| `tools/make-vendor-cpio.sh` | Uncompressed `newc` vendor ramdisk archive | A reviewed local staging tree with executable `init` and any early modules it needs. |
| `tools/pack-boot.py` | Android header-v4 `boot.img` and `vendor_kernel_boot.img`, each with SHA-256 listed | Unsigned uncompressed ARM64 kernel `Image`, matching board DTB, local vendor ramdisk, and the layout parameters and byte limits for the intended target. |
| `tools/pack-userdata.sh` | Raw or Android-sparse ext4 `userdata.img` and SHA-256 | Fresh marked [Nura userspace](https://github.com/saerio/stallion-userspace/commit/dab1cba04f3b61de4c384944f9421a367c9aae67) staging tree and explicit size in MiB. |

The matching [R11 kernel and config](https://github.com/saerio/stalion-linux-kernel/commit/cfdb8ee009cdc2f29b71e06994fca992910c064f) are separate. Build its `Image`, Stallion DTB and modules together. The package scripts do not replace or sign images for any other partition. They do not build the platform's separate Android or vendor components.

## Host tools and usage

Use Bash, Python 3.9 or later, GNU cpio and coreutils, `lz4`, and `e2fsprogs` (`mke2fs`, `e2fsck`, `debugfs`). `img2simg` is required for sparse output; `simg2img` and `dtc` are needed only for the smoke test. Obtain current v4-capable `mkbootimg.py` and `unpack_bootimg.py` from [AOSP mkbootimg](https://android.googlesource.com/platform/system/tools/mkbootimg/+/808ecd09666ffe0ff5800f02af693abce56eb395). The smoke test used that exact revision.

1. Use `tools/make-vendor-cpio.sh` with a local vendor ramdisk staging tree. Review the tree for owner data before using any output outside the builder.
2. Run `tools/pack-boot.py --help` for the exact input flags. Supply the validated addresses, DTB, partition bounds and vendor fragment name for your intended build. The previously observed R11-family format uses a v4 boot header with no generic ramdisk and one platform fragment in its v4 vendor companion, with 2,048-byte vendor pages. This describes the file layout only. It is not proof that these parameters cover another board or installed build.
3. Package the clean root directory returned by the userspace builder: `tools/pack-userdata.sh STAGED_ROOT SIZE_MIB NEW_OUTPUT_DIR [--sparse]`. Use a filesystem-preserving build environment and the intended root tree's permissions, owners, groups, and attributes. `e2fsck` validates structure, not login, boot, or device behavior.

Every image output directory must be new. These tools do not provide installation instructions, perform signing, disable verification, or implement an update mechanism.

## Still local or unverified

- Compiled `Image` and DTB; install kernel modules made with that same build into the rootfs and include the correct early modules in the vendor ramdisk tree. These tools assemble inputs; they do not synthesize a board initramfs or check module ABI compatibility.
- The matching reviewed vendor init source/staging tree and any board-specific configuration referenced by it. The published userspace tree isn't a replacement for that initramfs source. No previous vendor ramdisk, device dump, or prebuilt board firmware is shipped here.
- Licensed or device-local firmware, accounts and device-specific settings stay local. Do not use an existing or copied userdata partition as the staged root.
- Tests cover image formats from synthetic inputs. No reproduction of the historical release or handset boot has been verified from this directory.

Run `tests/smoke.sh /path/to/aosp/mkbootimg` to reproduce the synthetic round trips and failure checks.

## Build the ordinary image set in one step

See [build inputs and the combined R11 builder](inputs/README.md). It includes the verified header profile, a pinned upstream tool checkout, an optional pinned Mali firmware fetch, and the wrapper that packages all three outputs. It is still not a self-contained rebuild of the historical release; the vendor init tree, compiled kernel artifacts, capacity values and local provisioning must come from the builder.

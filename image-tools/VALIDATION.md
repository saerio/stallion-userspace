# Verified offline

Using synthetic input files and the pinned AOSP tools:

- Both Android v4 containers parsed with AOSP `unpack_bootimg.py`. Unpacked and decompressed kernel, platform ramdisk, and DTB matched their inputs byte for byte. The boot image's generic ramdisk was empty. The byte-limit check rejected oversized outputs and removed the incomplete output directory.
- The raw and Android-sparse ext4 builds produced valid files. The Android-sparse output converted back to raw with `simg2img`; `e2fsck -fn` reported a consistent filesystem and `debugfs` recovered the fixture text from both versions.
- Checksums verified; direct attempts to package the live root were rejected.

No device images, payloads, or logs are included. No phone was contacted or booted.

The combined R11 builder also passed on synthetic inputs using a freshly fetched pinned AOSP checkout. It produced the three expected artifacts, verified all three checksums and passed an ext4 read-only filesystem check. The optional Mali fetch verified the pinned source hash and its Zstandard output round-tripped byte for byte. No real device or full rootfs build was tested here.

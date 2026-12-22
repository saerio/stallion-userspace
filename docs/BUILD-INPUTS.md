# Build inputs and boundaries

| Input | Source or handling |
| --- | --- |
| Alpine ARM64 bootstrap | `profiles/r11/minirootfs.sha256`, verified before extraction. |
| Nura v26.12 distro packages | `profiles/r11/world` and `repositories`. The included repository **public** key matches `main/postmarketos-keys/build.postmarketos.org.rsa.pub` in Nura pmaports commit `c1ee6478d9693db31d447423e9202990924b6336`. The rootfs build uses APK signature checks, not `--allow-untrusted`. |
| Phoc and Phosh custom builds | `packages/phoc` and `packages/phosh` contain upstream recipes, source URLs, checked source versions, local patches and adapted `APKBUILD` files. See below. |
| Panel/input/GPU and wireless integration | `overlay/` contains source scripts, units, device profile and session files. It stages files only. It does not create a user or enable timers/services, and it does not create any runtime markers. WLAN uses the board-matched stock vendor files read-only. The extracted WLAN-only helper does not open remote login listeners. |
| Kernel and module tree | Build the matching R11 kernel in the separate kernel repository. Install its modules into the staged root using the same kernel build output, for example with kbuild `modules_install` and `INSTALL_MOD_PATH` set to that root. Run `depmod` for the exact release. Matching early init and boot images are separate from this repo. |
| Firmware | Bluetooth and WLAN need the board's own active stock vendor data; do not substitute a firmware dump. Mali userspace also needs compatible Mali CSF firmware installed at `/usr/lib/firmware/arm/mali/arch11.8/mali_csffw.bin.zst` from a source you can use. No device firmware is bundled. |
| Owner and site provisioning | Set up accounts, display-manager configuration, credentials and networking locally. No previous account databases, default passwords, SSH material, per-owner services or network profiles are included. Stock distro login/user provisioning is a separate step. Custom runtime units that depend on a genuine marker from the matching boot chain retain that requirement. |

## Optional custom compositor and shell

The base builder uses distro packages first. To reproduce the alternative local Phoc and Phosh programs, build the two recipe directories with `abuild` as an unprivileged ARM64 builder in a Nura v26.12 environment (Alpine 3.25, the Nura systemd repository, `alpine-sdk`, signing key created locally, and the recipe `makedepends`). Use the listed upstream versions and keep the recipes' hash checks on. The custom packages were not rebuilt from this exact public import. Test in an isolated root and check dependency/ABI compatibility before using executables from them.

The historical Phosh composition used its alternate executable at `/usr/local/lib/nura-stallion/phosh-wifi-private-0.59.0`. `optional/phosh/` contains the matching opt-in user-unit override. Install neither the override nor a replacement program until the tested alternate binary is available. The authenticated launcher looks for the separately built Phoc executable at `/usr/local/lib/nura-stallion/phoc-gpu-alt-0.59.0` and defaults to distro Phoc when the alternate is absent. The GPU path also checks the expected display and render devices. No program binary is bundled.

The previous release image incorporated hardware-specific boot inputs and owner setup. Those aren't needed to solve the clean userspace package set and this repository doesn't claim to reproduce that image byte for byte. It also doesn't include experimental Mesa builds, modem enablement, a new local service, or a handset installation workflow.

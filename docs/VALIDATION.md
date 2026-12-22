# Initial source validation

- Alpine bootstrap: previously recorded ARM64 tarball SHA-256 is pinned; the public mirror responded with the expected file.
- Signed package indexes: APK's ARM64 solver, starting from the Alpine 3.25.1 package database and reading the four listed HTTPS repositories, completed `--simulate add` for the published world list (860 packages). No APK payloads were installed in this check.
- Phoc and Phosh: both official 0.59.0 tarballs and all recipe patch checksums passed SHA-512 verification. The Phoc patch and both Phosh patches applied on freshly extracted upstream sources.
- Overlay: shell and Python syntax, the staging layout and rejection of unmarked or symlinked destination directories passed `tools/check-source.sh`. The optional Phosh unit override is absent from the default overlay.

This is not a clean native build or a boot test. External packages and firmware can change or become unavailable. See [Build inputs](BUILD-INPUTS.md) for what sits outside the repository.

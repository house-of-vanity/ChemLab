# Windows release CI and OpenArtifact

This workflow builds the **official Godot 4.8 stock desktop + existing project RTX** renderer from the version tag. It does not claim NVIDIA PT/DLSS/Ray Reconstruction: a custom engine build is a separate release prerequisite (pinned source revision/patches, versioned export template, SDK redistribution terms and notices, and GPU validation). Never silently package an experimental local binary or rename this stock build as the NVIDIA variant.

## Release
Set both Cargo crate versions and Cargo.lock to the exact stable or RC version, then push a new tag (e.g. v0.1.1-rc1). Ordinary branch pushes never publish. CI verifies the tagged versions, runs Rust tests, exports the portable package, starts it headlessly and verifies the native version, builds an Inno user-scope installer and checks silent installation/uninstallation. It publishes only the three files (ZIP, Inno EXE, SHA256SUMS) to an immutable GitHub Release, marking RCs prerelease. It then waits for the existing central OpenArtifact publisher's **WinGet-only** publication receipt, bound to the exact release ID.

The central publisher registration in house-of-vanity/arch_repo is required before the first release. Its existing scheduled poll imports RC and stable versions, verifies hashes, mirrors the actual installer, updates the shared signed WinGet source and tests the source with the Windows client. No producer secrets, new registry RBAC, personal token or direct upload needed. Deployment of the registration to its default branch is separate from this source change. Avoid changing the installer AppId after publication; this is the persistent upgrade/uninstall identity.

On a Windows computer with the existing Hexor source already enrolled:
```powershell
winget source update --name hexor
winget install --source hexor --id Hexor.ChemLab --exact
winget show --source hexor --id Hexor.ChemLab --exact --versions
winget upgrade --source hexor --id Hexor.ChemLab --exact
```

A specific RC can be installed with --version 0.1.1-rc1 (example only). The version selection and install become available only after the actual published release and signed index have been verified. See the central publisher's documentation for enrollment of a fresh machine; do not install untrusted certificates.

## Reproduce locally (clean checkout, Windows PowerShell 7)
```powershell
./tools/build_windows.ps1 -Tag v0.1.0-rc15
./tools/build_windows_installer.ps1 -Version 0.1.0-rc15
```
The CI-only -VerifyInstall switch creates and removes a per-user test installation on a disposable GitHub runner. Local invocation only compiles the installer. Build output is under target/windows-release. Neither local command publishes. GPU quality/RTX capabilities are not tested by a headless Windows runner; perform that separate check on the target GPU before tagging.

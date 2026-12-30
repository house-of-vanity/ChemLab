# NVIDIA desktop release gate

The desktop package and official stock Web export share the same Rust and Godot project source. Windows uses the exact pinned NVIDIA Godot fork tree in tools/nvidia-engine-lock.json and its reproducible patch in tools/nvidia-engine.patch. CI fetches the publicly pinned upstream commit, checks the patch hash and reconstructed Git tree, builds with pinned SCons, Windows runner MSVC and the explicit compile flags. It checks the exact Streamline release archive digest and each selected signed NVIDIA production DLL. It never distributes the SDK archive, headers, developer tools, debug plugins, Nsight or unverified optional features. The MIT engine source and patch remain separately available.

The lock stays candidate until the headless build and real hardware renderer verification (including DLL allowlist, native fallback and all preset/visual checks) and SDK license checklist are approved. No release tag should be created until this gate is complete. If a different engine tree, SDK version, flags or enabled modules are selected, update lock, rerun all tests and review licenses. NVIDIA use requires compliant attribution in app and terms bundled at installation; commercial release needs prior NVIDIA notification. Review the original supplied SDK terms before shipment; do not infer commercial permission from this document.

The stock Godot editor exports the common project to a custom NVIDIA template; official Godot is still used for Pages Web export. AppId/package identity stays Hexor.ChemLab, so the installer upgrades the same per-user installation. Windows package continues to expose ChemLab.exe and the matching PCK/bridge DLL, with GPU capability detection and supported fallback rather than unsupported modes advertised as working.

Preflight build-only CI must verify packaging and RC15 upgrade/uninstall on fresh runner. Actual visual, RTX performance and GPU integration tests are independent real-hardware checks. Headless runner cannot prove DLSS/RR quality/FPS.


Windows tag CI has a separate approval gate, and does not build or upload any Windows package while it is closed. The official stock Web Pages workflow is independent: workflow_dispatch builds and smokes the Web site without deployment, and a new release tag triggers both workflows (Web deployment is tag-only). Manual Windows preflight may build the open engine source only; it will not fetch or upload proprietary SDK DLLs. A private local package may be built with the candidate gate explicitly enabled for internal evaluation, never publicly uploaded. The WinGet agreement/acceptance manifest must be deployed separately only once the actual NVIDIA Windows release is cleared.

For internal local evaluation, use the renderer agent's tested source and binary:
\`\`\`powershell
./tools/stage_local_nvidia_inputs.ps1 -EngineCheckout <verified-engine-repo> -StreamlineArchive <official-sdk-zip> -VerifiedTemplateSha256 <renderer-agent-SHA>
./tools/build_windows.ps1 -Tag v0.1.0-rc16 -Nvidia
./tools/build_windows_installer.ps1 -Version 0.1.0-rc16 -VerifyDenialOnly
\`\`\`
The denial check proves the actual setup rejects silent install without license
acceptance and leaves no app installation. Do not pass OwnerConsentConfirmed or
the acceptance switch on behalf of a user. After owner actually reviews/accepts
terms, an isolated local upgrade+uninstall check is possible only on a machine
without an existing ChemLab install using -VerifyInstallLocal -OwnerConsentConfirmed.
The public CI upgrade test runs on its own disposable runner only after the
public license/branding gate has been explicitly approved.

If Web RC16 is tagged/deployed while the Windows license gate remains closed, never move the original tag. After NVIDIA approval only, record that immutable RC16 commit in the approved main branch lock and dispatch the rc16-windows-backfill task. It checks the original tag SHA and the entire engine/runtime lock (excluding approval metadata), overlays only packaging scripts and approval lock from main, and publishes the original application source. If engine/runtime/marks changes are required, publish a new version instead. This task is closed while approval fields are false/empty.

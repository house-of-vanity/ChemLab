# NVIDIA runtime public release checklist (RC16)

Status: **BLOCKED for public Windows DLL distribution**, pending documented review/permission; private internal evaluation only.

- [ ] Project owner reviews and accepts the actual NVIDIA RTX SDK and supplement terms shipped with pinned Streamline 2.10.0. The code author cannot accept on behalf of an end user.
- [ ] Resolve the scope of the supplied version's §7.1(b) in-application marks requirement and §7.2(c) prior written sample approval requirement. Obtain written approval or applicable explicit authorization for the exact in-app mark placement; keep reference/date privately and a nonsecret review reference in the release lock. No unapproved mark use on marketing or website and no endorsement claims.
- [ ] If releasing commercially, notify NVIDIA before release via the SDK's designated channel, providing the required company/publisher/developer, SDK, application name, PC platform, intended ship date and product link. This prerelease is currently a private noncommercial evaluation; do not assume a later public distribution has the same status.
- [ ] Confirm all enabled NVIDIA features comply with the pinned product-specific terms and the exact production DLL allowlist is sufficient. No optional developer tools, Nsight, untested Frame Generation, Reflex, DeepDVC, or development libraries are bundled. Signature validation and no optional OTA/downloaded-plugin loading in the release engine must be checked.
- [ ] Confirm complete installer terms in interactive license page and WinGet agreement prompt; only after explicit acceptance forward the custom silent switch. Original RC15 manifest/bytes remain immutable. Verify private setup refuses unconsented silent install and upgrades RC15 with the same product identity and no duplicate entry.
- [ ] Real GPU validation of exact final engine/runtime and source; capability fallback, visual correctness, shader warmup, settings presets, startup, FPS and no regressions. Verify shared stock Web build separately, never put proprietary runtime on Web.
- [ ] Record exact approved engine patch, tree, build flags, runtime SHA and license approval reference; update the lock status only after all gates checked. No secret or private correspondence in Git. Do not create a public Windows release without explicit readiness from the project owner/authorized release manager.

## Draft inquiry (do not send without owner approval)

Subject: Clarification / approval request for in-app NVIDIA DLSS attribution in ChemLab

Hello NVIDIA Developer Relations,

ChemLab is an independent pre-release Windows educational chemistry sandbox (publisher/developer: Hexor; project URL: https://github.com/house-of-vanity/ChemLab). We are integrating DLSS Super Resolution and Ray Reconstruction through the public NVIDIA-RTX Godot fork and NVIDIA Streamline SDK 2.10.0. The application includes distinct educational simulation functionality and will use the proprietary runtime only with supported NVIDIA GPUs. The web edition uses the stock Godot engine and contains no proprietary NVIDIA SDK binaries.

Could you clarify the approved in-application attribution/mark requirements for this specific integration under §§7.1(b) and 7.2(c) of the NVIDIA RTX SDK supplement dated March 14, 2024, and the approval process for the supplied in-app splash/about/credit sample? We will provide exact samples and requested details before any public NVIDIA Windows release. We do not claim sponsorship or endorsement. Please also advise whether any further notification is required for this noncommercial prerelease, and if so what details you require.

Thank you.


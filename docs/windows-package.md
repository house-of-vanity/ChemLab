# ChemLab for Windows x64

Extract the entire ZIP into one directory and run **ChemLab.exe**. Do not separate it from ChemLab.pck or the native DLL.
This experimental educational simulator requires a Vulkan-capable modern GPU and current drivers for the Forward+ / RTX renderer; not all cards support every ray tracing feature. A headless CI check verifies that the package initializes, but real GPU quality/performance must still be checked on supported hardware.
Third-party licenses and corresponding upstream source references are in licenses/. Public visibility does not grant an open-source license for ChemLab's original code.


## NVIDIA-enabled Windows variant (when approved)
The installer and portable directory include signed NVIDIA DLSS SR/RR runtime
modules and original license notices. Normal ChemLab.exe startup automatically
uses supported hardware/profile settings; unsupported features are not
simulated or advertised as available. No command-line arguments are required.
Review licenses/NVIDIA-runtime-terms.md and the complete original
licenses/NVIDIA-SDK-License.txt before using the integrated SDK. When installing
with WinGet, accept the package agreement yourself; don't use an automated
acceptance switch for someone else.

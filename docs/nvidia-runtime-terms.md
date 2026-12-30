# ChemLab NVIDIA graphics runtime

The Windows NVIDIA renderer integration contains source code provided by NVIDIA Corporation. NVIDIA and DLSS are NVIDIA trademarks. ChemLab is an independent educational sandbox; it is not sponsored or endorsed by NVIDIA. DLSS / Ray Reconstruction functionality requires compatible NVIDIA GPU hardware and drivers. On unsupported hardware use the application's supported fallback renderer; the proprietary NVIDIA SDK functionality is not licensed for use on other hardware.

The Windows package contains only the unmodified, signed production Streamline runtime needed by the tested renderer and its applicable copyright and license notices. The source release and web build do not distribute or use proprietary NVIDIA runtime DLLs. The NVIDIA-provided runtime retains its own license; it is not licensed under any license covering the project's own code or the Godot engine.

The exact applicable NVIDIA RTX SDK license (including the supplement) is distributed with the installer and portable Windows package in licenses/NVIDIA-SDK-License.txt. You must agree to the NVIDIA RTX SDK terms before using its integrated SDK functionality. Use the included components only as integrated into ChemLab, in accordance with those terms; do not separately redistribute, reverse engineer, modify, or remove proprietary notices from the NVIDIA SDK components, bypass security restrictions, or claim NVIDIA sponsorship. The complete original terms, not this summary, govern use of the SDK. The NVIDIA Streamline Framework and NVIDIA Image Scaling components have their separate MIT notices, also shipped in the package.

The current public source/pin for the signed runtime is [NVIDIA Streamline 2.10.0](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.10.0). The same license accompanies the official release ZIP. The installer presents the complete terms through an interactive license page; an unattended deployment requires explicit assent (the WinGet package has an agreement prompt and sends the installer a corresponding explicit acceptance switch after consent). Do not run the silent switch on someone else's behalf without their assent.

ChemLab is a noncritical educational software prerelease, neither a production industrial chemical simulation nor a safety-critical application. No claims of operational or hardware safety are made.


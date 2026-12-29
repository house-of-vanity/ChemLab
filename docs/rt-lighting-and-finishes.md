# Renderer lighting and authored finish integration

The full RTX path uses finite-emitter angular widths with a GGX direct
specular term and sourced dielectric normal-incidence Fresnel. The existing
transparent shadow march evaluates interface transmission and solved optical
haze; refraction/reflection contributions use complementary interface
weights. A single deterministic short primary-surface visibility probe
darkens near-field ambient/fill at horizontal matte contacts. It is not a
second global illumination solution.

The optional caustic cue is deliberately bounded: a clear pair of curved
transmissive boundaries in the existing direct-shadow march can change local
transmitted visibility based on curvature, roughness, angle and distance.
Flat pairs do not focus, cloudy paths suppress the cue, and the returned
direct-light transmission stays at or below the unoccluded source. It does
not trace focused specular-diffuse paths, reproduce a calibrated caustic
distribution, or add a separate photon budget.

The authored-material loader accepts complete albedo/normal/roughness sets
under assets/lab_render/authored. Normal RGB and scalar roughness alpha are
packed into the existing raster/RTX texture path. The RTX sRGB atlas decodes
normal RGB back to raw non-color data before perturbation; alpha remains
linear. Incomplete/missing sets keep the existing deterministic procedural
finishes. Web shaders replace their fine procedural coat with two bounded
texture samples when a set is installed; glass/SSR quality is controlled
separately by the adaptive browser budget.

The thermal diagnostic in RTX is restricted to its exact opaque marker.
Packed condensation/fluorescence words do not activate a visualization
layer. Large platform selection is a depth-tested contour, not a full-screen
selection mask through foreground glass.

Reference terminology: https://pbr-book.org/4ed/Reflection_Models/Roughness_Using_Microfacet_Theory
and https://pbr-book.org/4ed/Reflection_Models/Specular_Reflection_and_Transmission .

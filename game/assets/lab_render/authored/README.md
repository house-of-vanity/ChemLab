# Authored institutional-lab materials

These are original raster surface artworks generated for ChemLab using the user's existing self-hosted ComfyUI Flux.3 Klein workflow. They are not copied from a commercial texture library, and the base artwork is not runtime procedural noise.

## Runtime contract

Each set includes a 768 × 768 RGB albedo PNG and 512 × 512 RGB tangent-space normal and grayscale roughness PNG (15 PNGs total, 6,794,085 bytes).

| Material key | Surface | Seed / source |
|---|---|---|
| `wall_ceramic` | Worn gray-green glazed wall tile, without grout in the crop | 4250917, atlas top-left |
| `bench_epoxy` | Graphite epoxy, fine scuffs and wiping marks | 4250917, atlas top-right |
| `heater_ceramic` | Warm ivory ceramic, old faint ring marks | 4250917, atlas bottom-left |
| `brushed_metal` | Brushed steel, microabrasions | 4250917, atlas bottom-right |
| `rubber_plastic` | Satin molded graphite rubber / plastic with minor scuffs | 4250918, separate source |

The 1536 × 1536 atlas and 1024 × 1024 rubber source were generated with an existing FLUX.3 Klein NVFP4 / Qwen-VL int8 / FLUX VAE workflow, 16 Euler steps, CFG 1.0. Source prompts and unprocessed PNGs were retained in the local art staging folder. The processed maps are the actual, complete runtime assets.

The atlas was cropped inside the visible sample edges; opposing texture edges were feathered into seamless repeats, and the materials were color-corrected (including removal of broad baked illumination in steel). Normal maps and roughness are approximate artistic material proxies derived offline from small-scale luminance and local contrast in the authored artwork, not measured surface scans. No synthetic random scratches or noise were added by the map baker.

The shared material loader packs the normal RGB with roughness in alpha. Keep source data textures lossless and albedo mipmaps enabled. The source maps support the normal raster and RTX material paths without adding per-pixel procedural material generation.

## Source prompts

Atlas, seed 4250917: square 2-by-2 PBR material texture atlas, four exactly equal rectangular quadrants meeting at precise center lines, camera facing straight flat surfaces orthographically. No borders, grid lines, labels, typography, props, samples, bevels, lighting gradients, visible shadows or specular highlights. Photoreal basecolor material scans from a cared-for institutional chemistry laboratory, subtle fine age and wear. Top-left light desaturated gray-green glazed ceramic wall tile, tiny pores and fine hairline scratches, no grout; top-right dark graphite charcoal slate-gray epoxy resin science bench, fine scratches and faint wiped streaks; bottom-left warm ivory off-white glazed heater ceramic, light brown ring-shaped use marks and fine scratches; bottom-right neutral silver-gray finely brushed stainless steel, soft longitudinal brushing and tiny wear marks. Homogeneous material-library-quality surfaces.

Rubber, seed 4250918: seamless square photoreal PBR base color material texture, top-down orthographic, full-bleed flat single material: charcoal graphite gray molded laboratory equipment rubber and satin ABS plastic, medium dark cool gray rather than pitch black, subtle worn microtexture, microscopic stipple, faint rubbed lighter areas and sparse tiny hairline scuffs, physically plausible uniform albedo, institutional chemistry laboratory. No objects, edges, logos, lettering, panel outlines, dramatic highlights, baked shadows or directional lighting. Homogeneous tileable surface.

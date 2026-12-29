shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://shaders/lab_glass_common.gdshaderinc"
#define LAB_HYBRID_OPTICS
#include "res://shaders/lab_glass_mobile_body.gdshaderinc"

shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;
#define LAB_NATIVE_PT_GLASS
#include "res://shaders/lab_glass_common.gdshaderinc"
#include "res://shaders/lab_glass_mobile_body.gdshaderinc"

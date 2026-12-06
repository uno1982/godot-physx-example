shader_type spatial;
// The force field's near side, depth only (a next pass of force_field_shield.gdshader): it draws nothing, but writes the
// depth there so PhysXFlow3D's transparent_sorting Split puts the fire behind the shield under its glow and the fire in
// front of it over it. Only the near side: the glow's own pass draws both sides, and a depth write there would hide
// the far side's glow behind the near side's. Its material's render_priority (1, over the glow's 0) draws it after the
// glow: drawn first, its depth would hide the glow's far side.
render_mode blend_premul_alpha, unshaded, cull_back, depth_draw_always, shadows_disabled;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}

// Muzzle flash and other additive glow on the first-person weapon. Same depth
// squeeze as viewmodel.gdshader, so it sits in front of the world too.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(0.7, 0.4, 1.0);
uniform float energy = 1.0;

void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = mix(POSITION.z, POSITION.w, 0.9);
}

void fragment() {
	// Brighter where the surface faces you: a soft core, fading at the rim.
	float core = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);
	ALBEDO = color * energy * core;
}

// First-person weapon parts: flat-shaded low poly, drawn in front of the world.
//
// Instead of switching the depth test off (then parts can only be sorted by
// render priority, and a detailed model draws its back over its front), keep
// the depth test and squeeze the weapon's depth into the nearest tenth of the
// range. It hides its own back faces correctly and still never clips into a
// ramp you press your face against. Godot 4.3+ uses reversed Z: 1 is near.
shader_type spatial;
render_mode cull_back, shadows_disabled;

uniform vec3 albedo : source_color = vec3(0.5);
uniform float roughness = 0.6;
uniform float metallic = 0.0;
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform float rim = 0.3;

void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = mix(POSITION.z, POSITION.w, 0.9);
}

void fragment() {
	// One normal per face, from the screen-space slope of the position.
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = emission * emission_energy;
	RIM = rim;
	RIM_TINT = 0.5;
}

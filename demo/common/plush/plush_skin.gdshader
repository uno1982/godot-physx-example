shader_type spatial;

// Draws the detailed plush on its simulated soft body: every vertex is tied to
// one triangle of the closed low-poly shape that PhysX simulates.
// CUSTOM0 = triangle corners (point indices), first barycentric weight;
// CUSTOM1 = second weight, offset from the triangle in its own axes.

uniform sampler2D points : filter_nearest; // rows: previous tick, this tick, rest shape
uniform bool simulated = false;
uniform float blend = 1.0;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D roughness_texture : hint_roughness_g, filter_linear_mipmap_anisotropic;
uniform float fuzz : hint_range(0.0, 1.0) = 0.35;

vec3 point_now(int i) {
	return mix(texelFetch(points, ivec2(i, 0), 0).xyz, texelFetch(points, ivec2(i, 1), 0).xyz, blend);
}

mat3 axes(vec3 a, vec3 b, vec3 c) {
	vec3 t = normalize(b - a);
	vec3 n = normalize(cross(b - a, c - a));
	return mat3(t, cross(n, t), n);
}

void vertex() {
	if (simulated) {
		ivec3 i = ivec3(CUSTOM0.xyz + 0.5);
		vec3 a = point_now(i.x);
		vec3 b = point_now(i.y);
		vec3 c = point_now(i.z);
		mat3 now = axes(a, b, c);
		mat3 turn = now * transpose(axes(texelFetch(points, ivec2(i.x, 2), 0).xyz, texelFetch(points, ivec2(i.y, 2), 0).xyz, texelFetch(points, ivec2(i.z, 2), 0).xyz));
		VERTEX = a * CUSTOM0.w + b * CUSTOM1.x + c * (1.0 - CUSTOM0.w - CUSTOM1.x) + now * CUSTOM1.yzw;
		NORMAL = normalize(turn * NORMAL);
		TANGENT = normalize(turn * TANGENT);
		BINORMAL = normalize(turn * BINORMAL);
	}
}

void fragment() {
	ALBEDO = texture(albedo_texture, UV).rgb;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	ROUGHNESS = texture(roughness_texture, UV).g;
	RIM = fuzz;
	RIM_TINT = 0.6;
}

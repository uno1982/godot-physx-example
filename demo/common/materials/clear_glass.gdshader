shader_type spatial;
render_mode cull_back, shadows_disabled;

// Clear tinted glass: bends what is behind it (each color a little
// differently), reflects more toward its edges, and shows two soft studio
// lights. PXTGI can't read a shader: give the material a pxtgi_albedo tag with
// an alpha under 0.5, so light passes through its collision shape.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 tint : source_color = vec3(0.68, 0.95, 1.0);
uniform float bend : hint_range(0.0, 1.0) = 0.35;
uniform float color_split : hint_range(0.0, 0.5) = 0.12;
uniform float density : hint_range(0.0, 4.0) = 0.8;
uniform vec3 glow : source_color = vec3(0.10, 0.42, 0.50); // light scattered inside, so it keeps its color on warm walls
uniform float studio : hint_range(0.0, 4.0) = 1.1;
/// Half the size of a box, to round its edges off; zero for other shapes.
instance uniform vec3 box_half = vec3(0.0);
uniform float bevel : hint_range(0.0, 0.3) = 0.09;

varying vec3 local;
varying vec3 local_normal;

void vertex() {
	local = VERTEX;
	local_normal = NORMAL;
}

float soft_light(vec3 dir, vec3 at, vec3 side, vec2 size) {
	float facing = dot(dir, at);
	vec3 up = cross(at, side);
	vec2 p = abs(vec2(dot(dir, side), dot(dir, up)) / max(facing, 0.01));
	vec2 e = smoothstep(size + 0.08, size - 0.08, p);
	return facing > 0.0 ? e.x * e.y : 0.0;
}

vec3 behind(vec2 uv, vec2 fallback, float my_depth, mat4 inv_projection) {
	// Something in front of the glass must not show up inside it.
	vec4 v = inv_projection * vec4(uv * 2.0 - 1.0, texture(depth, uv).r, 1.0);
	return textureLod(screen, v.z / v.w > my_depth ? fallback : uv, 0.0).rgb;
}

void fragment() {
	vec3 n = NORMAL;
	if (box_half.x > 0.0) {
		vec3 near_edge = smoothstep(box_half - bevel, box_half, abs(local)) * sign(local);
		vec3 rounded = normalize(local_normal + near_edge * (1.0 - abs(local_normal)) * 0.9);
		n = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(rounded, 0.0)).xyz);
	}
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float fresnel = 0.04 + 0.96 * pow(1.0 - facing, 5.0);

	// Where the bent view ray leaves, projected to the screen.
	vec3 bent = refract(-VIEW, n, 1.0 / 1.45);
	vec2 shift = (bent - (-VIEW)).xy * bend * vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) / max(-VERTEX.z, 0.5);
	shift *= 2.0;
	vec3 seen;
	seen.r = behind(SCREEN_UV + shift * vec2(1.0, -1.0) * (1.0 - color_split), SCREEN_UV, VERTEX.z, INV_PROJECTION_MATRIX).r;
	seen.g = behind(SCREEN_UV + shift * vec2(1.0, -1.0), SCREEN_UV, VERTEX.z, INV_PROJECTION_MATRIX).g;
	seen.b = behind(SCREEN_UV + shift * vec2(1.0, -1.0) * (1.0 + color_split), SCREEN_UV, VERTEX.z, INV_PROJECTION_MATRIX).b;
	seen *= pow(tint, vec3(density * (0.5 + 1.6 * (1.0 - facing))));

	seen += glow * (0.25 + 0.9 * (1.0 - facing));

	vec3 mirror = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz);
	float lights = soft_light(mirror, normalize(vec3(-0.6, 0.65, 0.55)), normalize(vec3(0.68, 0.0, 0.74)), vec2(0.28, 0.5))
			+ 0.5 * soft_light(mirror, normalize(vec3(0.85, 0.25, 0.45)), normalize(vec3(-0.47, 0.0, 0.88)), vec2(0.14, 0.7));
	vec3 room = mix(vec3(0.35, 0.25, 0.18), vec3(0.95, 0.9, 0.82), smoothstep(-0.4, 0.8, mirror.y));

	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.06;
	SPECULAR = 0.5;
	NORMAL = n;
	EMISSION = seen * (1.0 - fresnel) + room * fresnel + lights * studio * (0.12 + fresnel);
}

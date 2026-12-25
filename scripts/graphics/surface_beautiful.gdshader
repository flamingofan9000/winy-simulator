// Walls, floors and ceilings under Forward+: the same textures and corruption as
// the classic surface, but lit by real lamps.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform float room_light = 1.0;
uniform float corruption = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float gloss = 0.5;
uniform float relief = 0.6;
uniform float glow = 0.0;

float height_at(vec2 uv) {
	return dot(texture(albedo_tex, uv).rgb, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 uv = UV;
	if (corruption > 0.0) {
		float row = floor(uv.y * 8.0);
		float noise = fract(sin(row * 12.9898 + floor(TIME * 3.0) * 78.233) * 43758.5453);
		uv.x += step(1.0 - corruption * 0.3, noise) * (noise - 0.5) * 0.7;
	}
	// The mesh is flat quads, so the face's direction comes from the screen.
	vec3 face = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(face, VIEW) < 0.0) {
		face = -face;
	}
	// Dark lines in the texture are pressed in a little, so grout and seams catch light.
	float step_uv = 1.0 / 64.0;
	float base = height_at(uv);
	float dx = height_at(uv + vec2(step_uv, 0.0)) - base;
	float dy = height_at(uv + vec2(0.0, step_uv)) - base;
	vec3 across = normalize(dFdx(VERTEX) * dFdy(uv.y) - dFdy(VERTEX) * dFdx(uv.y));
	vec3 down = normalize(dFdy(VERTEX) * dFdx(uv.x) - dFdx(VERTEX) * dFdy(uv.x));
	NORMAL = normalize(face - (across * dx + down * dy) * relief);
	vec3 colour = texture(albedo_tex, uv).rgb * tint * clamp(room_light, 0.0, 1.2);
	ALBEDO = colour;
	ROUGHNESS = clamp(gloss + (0.5 - base) * 0.25, 0.05, 1.0);
	SPECULAR = 0.5;
	EMISSION = colour * glow * smoothstep(0.75, 0.95, base);
}

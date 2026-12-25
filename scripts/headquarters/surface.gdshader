// Classic first-person surface: flat sector light, banded distance fog, corruption tearing.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform float room_light = 1.0;
uniform float corruption = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 fog_color : source_color = vec3(0.02, 0.02, 0.05);
uniform float fog_start = 7.0;
uniform float fog_end = 36.0;

varying float view_distance;

void vertex() {
	view_distance = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec2 uv = UV;
	if (corruption > 0.0) {
		float row = floor(uv.y * 8.0);
		float noise = fract(sin(row * 12.9898 + floor(TIME * 3.0) * 78.233) * 43758.5453);
		uv.x += step(1.0 - corruption * 0.3, noise) * (noise - 0.5) * 0.7;
	}
	vec3 colour = texture(albedo_tex, uv).rgb * COLOR.rgb * tint * room_light;
	float amount = clamp((view_distance - fog_start) / (fog_end - fog_start), 0.0, 1.0);
	amount = floor(amount * 10.0) / 10.0;
	ALBEDO = mix(colour, fog_color, amount);
}

shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.18, 0.62, 0.65, 0.82);
uniform vec4 deep_color : source_color = vec4(0.08, 0.30, 0.42, 0.92);
uniform vec2 wave_speed = vec2(0.035, 0.018);
uniform float wave_scale = 0.16;
uniform vec2 flow_direction = vec2(1.0, 0.0);

void vertex() {
	vec2 flow = length(flow_direction) > 0.001 ? normalize(flow_direction) : vec2(1.0, 0.0);
	float along_flow = dot(VERTEX.xz, flow);
	float across_flow = dot(VERTEX.xz, vec2(-flow.y, flow.x));
	float a = sin((along_flow + TIME * wave_speed.x * 20.0) * 0.65);
	float b = cos((across_flow + TIME * wave_speed.y * 20.0) * 1.1);
	VERTEX.y += (a + b) * wave_scale;
}

void fragment() {
	float band = 0.5 + 0.5 * sin((UV.x + UV.y + TIME * wave_speed.x) * 28.0);
	ALBEDO = mix(deep_color.rgb, shallow_color.rgb, band * 0.35 + 0.35);
	ALPHA = mix(deep_color.a, shallow_color.a, band);
	ROUGHNESS = 0.34;
}

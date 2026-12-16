shader_type canvas_item;
// Pos-processamento "vibes de por do sol": luz quente vindo da esquerda,
// sombras arroxeadas, saturacao e vinheta.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float saturation = 1.18;
uniform float contrast = 1.06;
uniform vec4 sun_color : source_color = vec4(1.0, 0.62, 0.32, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.36, 0.2, 0.55, 1.0);
uniform float sun_strength = 0.3;

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	c = (c - 0.5) * contrast + 0.5;
	// sombras puxam para o roxo, luzes para o laranja
	c = mix(c, c * shadow_tint.rgb * 1.6, (1.0 - l) * 0.25);
	vec2 uv = SCREEN_UV;
	float sun = clamp(1.0 - distance(uv, vec2(-0.1, -0.05)) / 1.25, 0.0, 1.0);
	c += sun_color.rgb * sun * sun * sun_strength;
	c *= vec3(1.07, 0.98, 0.93);
	// vinheta rosada
	float v = smoothstep(0.45, 0.95, distance(uv, vec2(0.5)));
	c = mix(c, c * vec3(0.55, 0.35, 0.6), v * 0.55);
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}

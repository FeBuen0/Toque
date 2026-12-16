shader_type canvas_item;
// Mar animado em pixel art: faixas de cor quantizadas, ondas e brilho do sol.

uniform vec4 shallow : source_color = vec4(0.17, 0.70, 0.75, 1.0);
uniform vec4 deep : source_color = vec4(0.11, 0.33, 0.56, 1.0);
uniform vec4 foam : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform vec4 glint : source_color = vec4(1.0, 0.82, 0.55, 1.0);
uniform vec2 size = vec2(2560.0, 168.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 px = floor(UV * size * 2.0) * 0.5; // meio pixel (tela em 2x)
	float depth = px.y / size.y;
	float t = TIME;
	// ondas horizontais
	float w = sin(px.x * 0.045 + t * 1.3 + px.y * 0.35) * 0.5 + sin(px.x * 0.013 - t * 0.7) * 0.5;
	float band = floor((depth + w * 0.05) * 6.0) / 6.0;
	vec4 col = mix(shallow, deep, band);
	// espuma da arrebentacao (vai e volta)
	float shore = 6.0 + 4.0 * sin(t * 0.9) + 2.0 * sin(px.x * 0.05 + t * 1.7);
	if (px.y < shore) {
		col = foam;
	} else if (px.y < shore + 3.0 && mod(px.x + floor(t * 6.0), 5.0) < 2.0) {
		col = mix(col, foam, 0.6);
	}
	// cristas das ondas
	float crest = sin(px.x * 0.08 + px.y * 0.9 - t * 2.2) + sin(px.x * 0.031 + t * 1.1);
	if (crest > 1.75 && px.y > shore + 4.0) col = mix(col, foam, 0.55);
	// brilho do por do sol na agua
	float h = hash(vec2(px.x, floor(px.y / 2.0)) + floor(t * 3.0));
	if (h > 0.985 && depth > 0.2) col = glint;
	COLOR = col;
}

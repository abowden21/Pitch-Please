shader_type spatial;
render_mode cull_disabled;

uniform float wind_strength = 1.0;

void vertex() {
	// Small ripples supplement the simulated motion between pinned points.
	// Keep the reinforced pole patch still and fade flutter into the panels.
	float center = smoothstep(0.14, 0.23, distance(UV, vec2(0.5)));
	vec2 edge = min(UV, 1.0 - UV);
	float corners = smoothstep(0.0, 0.13, length(edge));
	float wave = sin(UV.x * 26.0 + UV.y * 15.0 - TIME * 7.0);
	VERTEX += NORMAL * wave * min(wind_strength * 0.009, 0.06) * center * corners;
}

// UV space keeps the binding, reinforcement and stitch lines on the moving cloth.
void fragment() {
	vec2 edge = min(UV, 1.0 - UV);
	float hem = min(edge.x, edge.y);
	float seam = min(abs(UV.x - 0.5), abs(UV.y - 0.5));
	float run = edge.x < edge.y ? UV.y : UV.x;
	float panel_blend = smoothstep(-0.025, 0.025, (UV.x - 0.5) * (UV.y - 0.5));
	vec3 canvas = mix(vec3(0.87, 0.145, 0.035), vec3(1.0, 0.265, 0.041), panel_blend);
	// Ripstop grid, double center seam and an inset golden stripe.
	float grid = min(fract(UV.x * 44.0), fract(UV.y * 44.0));
	canvas *= 1.0 - 0.055 * (1.0 - smoothstep(0.0, 0.09, grid));
	canvas *= 1.0 - 0.27 * (1.0 - smoothstep(0.001, 0.003, abs(seam - 0.005)));
	canvas = mix(canvas, vec3(1.0, 0.54, 0.105), 1.0 - smoothstep(0.008, 0.011, abs(hem - 0.052)));
	if (hem < 0.027 || edge.x + edge.y < 0.165) {
		canvas = vec3(0.027, 0.112, 0.101);
		if (abs(hem - 0.018) < 0.002 && fract(run * 55.0) < 0.58) {
			canvas = vec3(0.98, 0.76, 0.37);
		}
	}
	float patch = length(edge - 0.05);
	canvas = mix(canvas, vec3(1.0, 0.65, 0.15), 1.0 - smoothstep(0.006, 0.009, abs(patch - 0.026)));
	ALBEDO = canvas;
	ROUGHNESS = 0.86;
}

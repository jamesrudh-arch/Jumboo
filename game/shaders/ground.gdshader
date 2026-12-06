shader_type spatial;
render_mode cull_back, diffuse_burley;

// Ground surface: dust, oil, paving wear and standing water, all from world position.
// A single flat colour under a whole district reads as a placeholder no matter how good the
// buildings are, and this does it without one extra texture or draw call.

uniform vec4 base_color : source_color = vec4(0.30, 0.25, 0.20, 1.0);
uniform vec4 wear_color : source_color = vec4(0.20, 0.18, 0.16, 1.0);
uniform float puddle = 0.0;
uniform float wear = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i), b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0)), d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Frequency is tied to world size AND faded by distance. Fine detail at 7 cycles per metre
	// aliases into visible ridges and contour lines a few metres out, which reads as corduroy
	// terrain rather than as dirt. Faded octaves are also how the wet patches stay stable.
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float fade_far = 1.0 - smoothstep(18.0, 90.0, dist);
	float fade_mid = 1.0 - smoothstep(6.0, 34.0, dist);
	float n1 = noise(wp.xz * 0.30);
	float n2 = mix(0.5, noise(wp.xz * 1.4), fade_mid);
	float n3 = mix(0.5, noise(wp.xz * 4.6), fade_far);

	vec3 col = base_color.rgb;
	col = mix(col, wear_color.rgb, n1 * 0.55 * wear);
	col *= 0.86 + n2 * 0.22;
	col *= 0.94 + n3 * 0.12;

	// Wet patches collect in low ground. Puddles are specular and reflect the sky, which is
	// what makes a wet street read as wet rather than simply dark.
	float wet = 0.0;
	if (puddle > 0.0) {
		float p = noise(wp.xz * 0.16 + vec2(11.0, 7.0)) * 0.65 + noise(wp.xz * 0.9 + vec2(3.0, 19.0)) * 0.35;
		wet = smoothstep(1.0 - puddle, 1.0 - puddle + 0.14, p);
		wet *= 1.0 - smoothstep(40.0, 140.0, dist);
		col = mix(col, col * 0.62, wet * 0.8);
	}

	ALBEDO = col;
	// A puddle is smooth, but not a mirror: roughness below ~0.25 turns every nearby lamp into
	// a white blob that hides the street it is supposed to be lighting.
	ROUGHNESS = mix(0.95, 0.26, wet);
	METALLIC = 0.0;
	SPECULAR = mix(0.3, 0.55, wet);
}

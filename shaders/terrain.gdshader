shader_type canvas_item;
// Rendering del terreno da texture "impacchettate":
//   R,G = quota uint16 (+12000 m)   B = popolazione log10(1+p)*50   A = terra emersa
// Interpolazione bilineare manuale (i byte impacchettati non possono essere filtrati dalla GPU).

uniform int mode = 0;                 // 0 = terreno, 1 = popolazione, 2 = terreno attenuato (sotto coperture)
uniform float km_per_texel = 0.93;
uniform float relief = 1.0;
uniform float dim = 1.0;

vec4 fetch(sampler2D tex, ivec2 p, ivec2 sz) {
	return texelFetch(tex, clamp(p, ivec2(0), sz - 1), 0);
}

float dec_elev(vec4 t) {
	return (t.r * 255.0 * 256.0 + t.g * 255.0) - 12000.0;
}

// ritorna (quota, pop_enc, terra) interpolati
vec3 sample_bilinear(sampler2D tex, vec2 tc, ivec2 sz) {
	vec2 p = tc - 0.5;
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	vec4 a = fetch(tex, i, sz);
	vec4 b = fetch(tex, i + ivec2(1, 0), sz);
	vec4 c = fetch(tex, i + ivec2(0, 1), sz);
	vec4 d = fetch(tex, i + ivec2(1, 1), sz);
	vec3 va = vec3(dec_elev(a), a.b, a.a);
	vec3 vb = vec3(dec_elev(b), b.b, b.a);
	vec3 vc = vec3(dec_elev(c), c.b, c.a);
	vec3 vd = vec3(dec_elev(d), d.b, d.a);
	return mix(mix(va, vb, f.x), mix(vc, vd, f.x), f.y);
}

vec3 land_color(float e) {
	vec3 c0 = vec3(0.200, 0.255, 0.200);   // pianura
	vec3 c1 = vec3(0.290, 0.318, 0.235);   // collina
	vec3 c2 = vec3(0.392, 0.365, 0.290);   // montagna
	vec3 c3 = vec3(0.520, 0.500, 0.470);   // roccia
	vec3 c4 = vec3(0.860, 0.880, 0.900);   // neve
	if (e < 400.0) return mix(c0, c1, e / 400.0);
	if (e < 1300.0) return mix(c1, c2, (e - 400.0) / 900.0);
	if (e < 3000.0) return mix(c2, c3, (e - 1300.0) / 1700.0);
	return mix(c3, c4, clamp((e - 3000.0) / 1500.0, 0.0, 1.0));
}

vec3 sea_color(float e) {
	vec3 s0 = vec3(0.110, 0.235, 0.320);
	vec3 s1 = vec3(0.075, 0.170, 0.260);
	vec3 s2 = vec3(0.035, 0.085, 0.150);
	float d = -e;
	if (d < 200.0) return mix(s0, s1, d / 200.0);
	return mix(s1, s2, clamp((d - 200.0) / 4500.0, 0.0, 1.0));
}

vec3 heat(float t) {
	// rampa tipo "inferno" sobria
	vec3 a = vec3(0.05, 0.03, 0.12);
	vec3 b = vec3(0.45, 0.10, 0.45);
	vec3 c = vec3(0.90, 0.35, 0.20);
	vec3 d = vec3(0.99, 0.85, 0.35);
	if (t < 0.33) return mix(a, b, t / 0.33);
	if (t < 0.66) return mix(b, c, (t - 0.33) / 0.33);
	return mix(c, d, clamp((t - 0.66) / 0.34, 0.0, 1.0));
}

void fragment() {
	ivec2 sz = textureSize(TEXTURE, 0);
	vec2 tc = UV * vec2(sz);
	vec3 s = sample_bilinear(TEXTURE, tc, sz);
	float e = s.x;
	float land = smoothstep(0.35, 0.65, s.z);
	// gradiente per l'ombreggiatura
	float eL = sample_bilinear(TEXTURE, tc + vec2(-1.0, 0.0), sz).x;
	float eR = sample_bilinear(TEXTURE, tc + vec2(1.0, 0.0), sz).x;
	float eU = sample_bilinear(TEXTURE, tc + vec2(0.0, -1.0), sz).x;
	float eD = sample_bilinear(TEXTURE, tc + vec2(0.0, 1.0), sz).x;
	float scale = 1.0 / (2.0 * km_per_texel * 1000.0);
	vec3 n = normalize(vec3(-(eR - eL) * scale * 6.0 * relief, -(eD - eU) * scale * 6.0 * relief, 1.0));
	vec3 L = normalize(vec3(-0.55, -0.65, 0.75));
	float sh = clamp(dot(n, L), 0.0, 1.0);
	float popv = s.y * 255.0 / 50.0;  // log10(1+p)
	vec3 col;
	if (mode == 1) {
		vec3 base = mix(sea_color(min(e, -1.0)) * 0.6, vec3(0.10, 0.11, 0.13), land);
		float t = clamp(popv / 4.2, 0.0, 1.0);
		col = mix(base, heat(t), land * smoothstep(0.02, 0.15, t));
		col *= mix(1.0, 0.8 + 0.35 * sh, land);
	} else {
		vec3 lc = land_color(max(e, 0.0)) * (0.50 + 0.70 * sh);
		// aree urbane: tessuto grigio + luci calde nelle zone dense
		float urb = smoothstep(2.4, 3.6, popv);
		lc = mix(lc, vec3(0.42, 0.43, 0.46) * (0.75 + 0.3 * sh), urb * 0.75);
		lc += vec3(0.95, 0.65, 0.25) * smoothstep(3.3, 4.4, popv) * 0.35;
		vec3 sc = sea_color(min(e, 0.0));
		sc *= 0.92 + 0.16 * sh;
		col = mix(sc, lc, land);
		// linea di costa
		float coast = 1.0 - abs(s.z - 0.5) * 2.0;
		col = mix(col, vec3(0.30, 0.50, 0.58), smoothstep(0.55, 0.95, coast) * 0.35);
	}
	if (mode == 2) {
		col = mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 0.45) * 0.72;
	}
	COLOR = vec4(col * dim, 1.0);
}

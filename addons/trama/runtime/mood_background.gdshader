shader_type canvas_item;
// Trama procedural mood background.
// style:   0 fog, 1 gradient, 2 geometric, 3 waves, 4 aurora, 5 bokeh, 6 plasma,
//          7 cells, 8 tunnel, 9 ink, 10 hills, 11 city, 12 sky, 13 nebula,
//          14 forest
// overlay (two slots): 0 none, 1 rain, 2 snow, 3 stars, 4 fireflies, 5 dust,
//          6 embers, 7 bubbles, 8 petals, 9 lightning, 10 mist, 11 scanlines,
//          12 glitch, 13 sparkles, 14 heartbeat, 15 rays, 16 clouds, 17 smoke,
//          18 confetti, 19 leaves, 20 sand, 21 shooting_stars, 22 data,
//          23 ripples

uniform int style = 0;
uniform int overlay = 0;
uniform int overlay2 = 0;
uniform vec4 color_a : source_color = vec4(0.07, 0.16, 0.23, 1.0);
uniform vec4 color_b : source_color = vec4(0.18, 0.43, 0.48, 1.0);
uniform vec4 color_c : source_color = vec4(0.62, 0.83, 0.78, 1.0);
uniform float speed = 0.03;
uniform float scale = 2.5;
uniform float grain = 0.03;
uniform float vignette = 0.9;
uniform float overlay_amount = 0.0;
uniform float overlay2_amount = 0.0;
uniform float aspect = 1.777;
uniform float alpha = 1.0;
uniform float time_offset = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return vec2(hash(p), hash(p + vec2(19.19, 7.31)));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// ---------------------------------------------------------------- base styles

vec3 base_fog(vec2 p, float t) {
	vec2 warp = vec2(fbm(p + vec2(t, -t)), fbm(p + vec2(-t * 0.8, t * 0.6) + 5.2));
	float n = fbm(p + warp * 1.6 + vec2(t * 0.5, 0.0));
	vec3 col = mix(color_a.rgb, color_b.rgb, smoothstep(0.25, 0.75, n));
	float h = fbm(p * 1.7 - warp + vec2(0.0, t * 1.3));
	return mix(col, color_c.rgb, smoothstep(0.55, 0.9, h) * 0.55);
}

vec3 base_gradient(vec2 uv, vec2 p, float t) {
	float y = uv.y + 0.08 * sin(uv.x * 3.0 + t * 4.0) + (fbm(p * 0.6 + t) - 0.5) * 0.25;
	vec3 col = mix(color_c.rgb * 0.8, color_b.rgb, smoothstep(0.0, 0.5, y));
	return mix(col, color_a.rgb, smoothstep(0.45, 1.0, y));
}

vec3 base_geometric(vec2 uv, vec2 p, float t) {
	vec3 col = mix(color_a.rgb, color_b.rgb, uv.y);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float ang = t * (0.6 + fi * 0.3) * (mod(fi, 2.0) < 1.0 ? 1.0 : -1.0);
		mat2 r = mat2(vec2(cos(ang), -sin(ang)), vec2(sin(ang), cos(ang)));
		vec2 q = r * (p * (0.6 + fi * 0.45) + fi * 3.1);
		vec2 g = fract(q) - 0.5;
		vec2 id = floor(q);
		float d = abs(g.x) + abs(g.y);
		float size = 0.18 + 0.2 * hash(id + fi);
		float shape = smoothstep(size + 0.02, size - 0.02, d) - smoothstep(size - 0.03, size - 0.07, d) * 0.6;
		col = mix(col, color_c.rgb, shape * (0.25 + 0.1 * fi) * step(0.35, hash(id * 1.7 + fi)));
	}
	return col;
}

vec3 base_waves(vec2 uv, vec2 p, float t) {
	vec3 col = color_a.rgb;
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float y = 0.25 + fi * 0.16 + 0.06 * sin(uv.x * (2.0 + fi) * scale * 0.5 + t * (6.0 + fi * 2.0) + fi);
		float band = smoothstep(y + 0.002, y - 0.06, uv.y);
		col = mix(col, mix(color_b.rgb, color_c.rgb, fi / 5.0), band * 0.35);
	}
	return col;
}

vec3 base_aurora(vec2 uv, vec2 p, float t) {
	vec3 col = mix(color_a.rgb * 1.2, color_a.rgb * 0.5, uv.y);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float x = uv.x * aspect * scale * 0.4 + fi * 1.7;
		float wave = sin(x * 2.0 + t * 3.0 + fbm(vec2(x * 0.5, t + fi)) * 4.0) * 0.08;
		float center = 0.28 + fi * 0.09 + wave;
		float curtain = exp(-pow((uv.y - center) * 7.0, 2.0));
		float rays = 0.45 + 0.55 * fbm(vec2(x * 4.0, uv.y * 2.0 - t * 2.0));
		col += mix(color_b.rgb, color_c.rgb, fi / 2.0) * curtain * rays * 0.55;
	}
	return col;
}

vec3 base_bokeh(vec2 uv, vec2 p, float t) {
	vec3 col = mix(color_a.rgb, color_b.rgb * 0.7, uv.y);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		vec2 q = vec2(uv.x * aspect, uv.y) * (2.0 + fi * 1.5) + vec2(t * (0.5 + fi * 0.3), sin(t + fi) * 0.3);
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5;
		vec2 off = (hash2(id + fi * 3.0) - 0.5) * 0.6;
		float r = 0.12 + 0.18 * hash(id + 7.0 + fi);
		float d = length(f - off);
		float disc = smoothstep(r, r * 0.75, d) * step(0.45, hash(id + 2.0 + fi));
		col += mix(color_c.rgb, color_b.rgb, hash(id + 5.0)) * disc * (0.22 - fi * 0.05);
	}
	return col;
}

vec3 base_plasma(vec2 uv, vec2 p, float t) {
	float tt = t * 6.0;
	p *= 2.2;
	float v = sin(p.x * 1.3 + tt) + sin(p.y * 1.7 - tt * 0.7)
			+ sin((p.x + p.y) * 0.9 + tt * 0.5)
			+ sin(length(p - vec2(sin(tt * 0.3), cos(tt * 0.4)) * 2.0) * 1.5);
	v = v * 0.125 + 0.5;
	vec3 col = mix(color_a.rgb, color_b.rgb, smoothstep(0.1, 0.6, v));
	return mix(col, color_c.rgb, smoothstep(0.6, 0.95, v));
}

vec3 base_cells(vec2 uv, vec2 p, float t) {
	vec2 q = p * 1.2;
	vec2 id = floor(q);
	vec2 f = fract(q);
	float f1 = 8.0;
	float f2 = 8.0;
	vec2 best = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash2(id + g);
			o = 0.5 + 0.4 * sin(t * 4.0 + 6.2831 * o);
			float d = length(g + o - f);
			if (d < f1) {
				f2 = f1;
				f1 = d;
				best = id + g;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	vec3 cell = mix(color_a.rgb, color_b.rgb, hash(best));
	float edge = smoothstep(0.0, 0.08, f2 - f1);
	return mix(color_c.rgb * 0.8, cell, edge) + color_c.rgb * (1.0 - f1) * 0.08;
}

vec3 base_tunnel(vec2 uv, vec2 p, float t) {
	vec2 q = vec2((uv.x - 0.5) * aspect, uv.y - 0.5);
	float r = length(q);
	float ang = atan(q.y, q.x);
	float rings = sin(1.0 / (r + 0.06) * scale * 1.5 - t * 25.0);
	float spokes = sin(ang * 6.0 + t * 3.0);
	float v = 0.5 + 0.35 * rings + 0.15 * spokes * rings;
	vec3 col = mix(color_a.rgb, color_b.rgb, v);
	col += color_c.rgb * smoothstep(0.85, 1.0, v) * 0.35;
	col += color_c.rgb * exp(-r * 9.0) * 0.6;
	return col * smoothstep(1.2, 0.0, r);
}

vec3 base_ink(vec2 uv, vec2 p, float t) {
	float n = fbm(p * 0.7 + vec2(t * 0.6, t * 0.2) + fbm(p * 0.4 - t * 0.2) * 1.2);
	vec3 col = mix(color_a.rgb, color_b.rgb, smoothstep(0.42, 0.62, n));
	float edge = smoothstep(0.40, 0.44, n) - smoothstep(0.44, 0.52, n);
	col = mix(col, color_c.rgb, edge * 0.45);
	float n2 = fbm(p * 1.4 - vec2(t * 0.4, 0.0));
	col = mix(col, color_b.rgb * 0.6, smoothstep(0.6, 0.65, n2) * 0.4);
	return col * (0.92 + 0.08 * noise(uv * 400.0));
}

vec3 base_hills(vec2 uv, vec2 p, float t) {
	vec3 col = mix(color_c.rgb * 0.75, color_b.rgb, smoothstep(0.0, 0.6, uv.y));
	vec2 sun = vec2(0.72 * aspect, 0.32);
	float sd = length(vec2(uv.x * aspect, uv.y) - sun);
	col += color_c.rgb * (smoothstep(0.07, 0.06, sd) * 0.6 + exp(-sd * 6.0) * 0.25);
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		float x = uv.x * aspect * (1.2 + fi * 0.6) + t * (1.0 + fi * 2.0) + fi * 13.0;
		float h = 0.5 + fi * 0.11 + (fbm(vec2(x, fi)) - 0.5) * (0.22 - fi * 0.03);
		float hill = smoothstep(h - 0.003, h + 0.003, uv.y);
		vec3 hc = mix(color_b.rgb * 0.75, color_a.rgb * 0.6, (fi + 1.0) / 4.0);
		col = mix(col, hc, hill);
	}
	return col;
}

vec3 base_city(vec2 uv, vec2 p, float t) {
	vec3 col = mix(color_b.rgb * 0.8, color_a.rgb, smoothstep(0.7, 0.0, uv.y));
	col += vec3(step(0.997, hash(floor(uv * vec2(300.0 * aspect, 300.0))))) * 0.5 * smoothstep(0.5, 0.0, uv.y);
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		float density = 9.0 + fi * 6.0;
		float x = uv.x * aspect * density + t * (2.0 + fi * 4.0) + fi * 50.0;
		float colx = floor(x);
		float height = (0.25 + hash(vec2(colx, fi)) * 0.35) * (1.0 - fi * 0.25);
		float top = 1.0 - height;
		float inside = step(top, uv.y);
		vec3 bc = mix(color_a.rgb * 0.7, color_a.rgb * 0.35, fi);
		vec2 w = vec2(fract(x) * 5.0, (uv.y - top) * 70.0);
		vec2 wid = floor(w) + vec2(colx * 7.0, fi * 31.0);
		float win = step(0.3, fract(w.x)) * step(fract(w.x), 0.75) * step(0.3, fract(w.y)) * step(fract(w.y), 0.8);
		float lit = step(0.62, hash(wid)) * (0.75 + 0.25 * sin(t * 30.0 + hash(wid + 1.0) * 40.0));
		vec3 building = bc + color_c.rgb * win * lit * 0.8 * step(0.012, uv.y - top);
		col = mix(col, building, inside);
	}
	return col;
}

// open sky: deep colour above, horizon colour below, a sun (or moon) with a
// halo, soft cloud bands and a faint far horizon
vec3 base_sky(vec2 uv, vec2 p, float t) {
	vec3 col = mix(color_a.rgb, color_b.rgb, smoothstep(0.0, 0.85, uv.y));
	col = mix(col, color_c.rgb, smoothstep(0.55, 1.0, uv.y) * 0.55);
	vec2 sun = vec2(0.3 * aspect, 0.42);
	float sd = length(vec2(uv.x * aspect, uv.y) - sun);
	col += color_c.rgb * (smoothstep(0.075, 0.065, sd) * 0.7 + exp(-sd * 5.0) * 0.35);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float n = fbm(vec2(uv.x * aspect * (0.9 + fi * 0.5) - t * (1.5 + fi), uv.y * (5.0 + fi * 2.0) + fi * 7.0));
		float band = smoothstep(0.55, 0.8, n) * smoothstep(0.15 + fi * 0.2, 0.35 + fi * 0.2, uv.y)
				* smoothstep(0.95, 0.6 + fi * 0.1, uv.y);
		col = mix(col, mix(color_c.rgb, vec3(1.0), 0.4), band * (0.35 - fi * 0.08));
	}
	float horizon = 0.9 + (fbm(vec2(uv.x * aspect * 2.0, 3.0)) - 0.5) * 0.05;
	col = mix(col, color_a.rgb * 0.6, smoothstep(horizon - 0.004, horizon + 0.004, uv.y) * 0.8);
	return col;
}

// deep space: warped coloured gas clouds and two layers of fine stars
vec3 base_nebula(vec2 uv, vec2 p, float t) {
	vec2 q = p * 0.6;
	vec2 w = vec2(fbm(q + vec2(t, 0.0)), fbm(q + vec2(5.2, -t)));
	float n = fbm(q + w * 2.2);
	float n2 = fbm(q * 1.7 - w + vec2(t * 0.5, 2.0));
	vec3 col = color_a.rgb * 0.6;
	col = mix(col, color_b.rgb * 1.3, smoothstep(0.3, 0.7, n) * 0.9);
	col = mix(col, color_c.rgb, smoothstep(0.5, 0.8, n2) * smoothstep(0.35, 0.7, n) * 0.75);
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 cells = vec2((90.0 - fi * 50.0) * aspect, 90.0 - fi * 50.0);
		vec2 id = floor(uv * cells);
		vec2 f = fract(uv * cells) - 0.5 - (hash2(id + fi) - 0.5) * 0.6;
		float s = smoothstep(0.09 + fi * 0.05, 0.0, length(f)) * step(0.93 - fi * 0.03, hash(id + 3.0 + fi));
		col += vec3(s) * (0.7 + 0.3 * sin(t * 40.0 + hash(id) * 30.0));
	}
	return col;
}

// woods: a light sky and layers of pine silhouettes, the far ones veiled in haze
vec3 base_forest(vec2 uv, vec2 p, float t) {
	vec3 col = mix(color_c.rgb, color_b.rgb, smoothstep(0.1, 0.75, uv.y));
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		float density = 5.0 + fi * 3.0;
		float x = uv.x * aspect * density + t * (0.5 + fi * 1.2) + fi * 17.0;
		float id = floor(x);
		float f = fract(x) - 0.5 - (hash(vec2(id, fi)) - 0.5) * 0.4;
		float h = 0.3 + hash(vec2(id, fi + 3.0)) * 0.25 + fi * 0.08;
		float top = 1.0 - h - 0.1 + fi * 0.05;
		float below = uv.y - top;
		float tier = fract(below * (9.0 - fi));
		float width = below * (0.9 + 0.35 * tier) * (1.0 + fi * 0.2);
		float tree = step(0.0, below) * smoothstep(width + 0.02, width - 0.02, abs(f));
		float ground = smoothstep(0.86 + fi * 0.03, 0.9 + fi * 0.03, uv.y);
		vec3 tc = mix(mix(color_b.rgb, color_c.rgb, 0.35), color_a.rgb * 0.55, (fi + 1.0) / 4.0);
		col = mix(col, tc, max(tree, ground));
	}
	return col;
}

// ---------------------------------------------------------------- overlays

float particles(vec2 uv, vec2 cells, vec2 vel, float size, float t, float seed, float density) {
	vec2 p = uv * cells + vel * t;
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash(id + seed);
	vec2 off = vec2(hash(id + seed + 1.3), hash(id + seed + 2.7)) - 0.5;
	float d = length((f - off * 0.6) * vec2(1.0, cells.x / cells.y));
	return smoothstep(size, size * 0.2, d) * step(1.0 - density, h);
}

float rain(vec2 uv, float t) {
	float r = 0.0;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 q = vec2(uv.x * aspect + uv.y * 0.15, uv.y);
		vec2 p = q * vec2(70.0 + fi * 40.0, 3.0 + fi) + vec2(0.0, -t * (2.5 + fi));
		vec2 id = floor(p);
		vec2 f = fract(p);
		float h = hash(id + fi * 7.0);
		float streak = smoothstep(0.1, 0.0, abs(f.x - 0.5)) * smoothstep(0.0, 0.3, f.y) * smoothstep(1.0, 0.6, f.y);
		r += streak * step(0.8, h) * (1.0 - fi * 0.35);
	}
	return r;
}

float bubbles(vec2 uv, float t) {
	float b = 0.0;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 cells = vec2((7.0 + fi * 6.0) * aspect, 7.0 + fi * 6.0);
		vec2 q = uv * cells + vec2(sin(t * 1.3 + uv.y * 8.0) * 0.15, t * (0.8 + fi * 0.5));
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5;
		vec2 off = (hash2(id + fi) - 0.5) * 0.5;
		float r = 0.08 + 0.12 * hash(id + 3.0 + fi);
		float d = length(f - off);
		float ring = smoothstep(r, r * 0.8, d) - smoothstep(r * 0.75, r * 0.45, d) * 0.85;
		ring += smoothstep(r * 0.3, 0.0, length(f - off + vec2(r * 0.35, r * 0.35))) * 0.6;
		b += ring * step(0.55, hash(id + 9.0 + fi));
	}
	return b;
}

float petals(vec2 uv, float t) {
	float s = 0.0;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 cells = vec2((6.0 + fi * 5.0) * aspect, 6.0 + fi * 5.0);
		vec2 q = uv * cells + vec2(t * (0.6 + fi * 0.3) + sin(t + uv.y * 4.0) * 0.4, -t * (0.7 + fi * 0.4));
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5 - (hash2(id + fi) - 0.5) * 0.5;
		float a = t * (1.0 + hash(id) * 2.0) + hash(id + 4.0) * 6.28;
		f = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * f;
		float d = length(f * vec2(1.0, 2.4 + sin(a * 2.0)));
		s += smoothstep(0.12, 0.08, d) * step(0.5, hash(id + 6.0 + fi));
	}
	return s;
}

float sparkles(vec2 uv, float t) {
	vec2 cells = vec2(16.0 * aspect, 16.0);
	vec2 q = uv * cells;
	vec2 id = floor(q);
	vec2 f = fract(q) - 0.5 - (hash2(id) - 0.5) * 0.5;
	float tw = pow(max(0.0, sin(t * (1.5 + hash(id) * 3.0) + hash(id + 2.0) * 6.28)), 8.0);
	float cross = max(0.0, 1.0 - abs(f.x) * 28.0) * max(0.0, 1.0 - abs(f.y) * 3.2)
				+ max(0.0, 1.0 - abs(f.y) * 28.0) * max(0.0, 1.0 - abs(f.x) * 3.2);
	float core = smoothstep(0.12, 0.0, length(f));
	return (cross + core * 1.2) * tw * step(0.55, hash(id + 5.0));
}

float box_particles(vec2 uv, vec2 cells, vec2 vel, float t, float seed, out float hue) {
	vec2 q = uv * cells + vel * t + vec2(sin(t * 0.8 + uv.y * 5.0) * 0.3, 0.0);
	vec2 id = floor(q);
	vec2 f = fract(q) - 0.5 - (hash2(id + seed) - 0.5) * 0.5;
	float a = t * (2.0 + hash(id + seed) * 4.0) + hash(id + seed + 4.0) * 6.28;
	f = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * f;
	vec2 s = vec2(0.06, 0.03 + 0.03 * abs(sin(a)));
	vec2 dd = abs(f) - s;
	hue = hash(id + seed + 9.0);
	return smoothstep(0.015, 0.0, max(dd.x, dd.y)) * step(0.45, hash(id + seed + 6.0));
}

float leaves(vec2 uv, float t, out float tone) {
	float s = 0.0;
	tone = 0.0;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 cells = vec2((4.0 + fi * 3.0) * aspect, 4.0 + fi * 3.0);
		vec2 q = uv * cells + vec2(t * (1.4 + fi * 0.6) + sin(t * 0.9 + uv.y * 3.0) * 0.6, -t * (0.5 + fi * 0.3));
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5 - (hash2(id + fi + 2.0) - 0.5) * 0.4;
		float a = t * (1.5 + hash(id) * 3.0) + hash(id + 4.0) * 6.28;
		f = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * f;
		f.y *= 1.0 + 0.6 * abs(sin(a * 1.5));  // tumbling
		float d = length(f * vec2(1.0, 1.9));
		float leaf = smoothstep(0.16, 0.12, d) * step(0.5, hash(id + 6.0 + fi));
		leaf *= 1.0 - smoothstep(0.004, 0.0, abs(f.y)) * 0.4;  // the middle vein
		s += leaf;
		tone = max(tone, leaf * hash(id + 11.0 + fi));
	}
	return s;
}

float meteor(vec2 uv, float tt, float seed) {
	float slot = floor(tt * 0.45 + seed);
	float ph = fract(tt * 0.45 + seed);
	float on = step(0.45, hash(vec2(slot, seed * 13.0)));
	vec2 start = vec2(0.2 + hash(vec2(slot, 1.0 + seed)) * 0.9, 0.05 + hash(vec2(slot, 2.0 + seed)) * 0.35);
	vec2 dir = normalize(vec2(-0.75, 0.45));
	float life = smoothstep(0.0, 0.05, ph) * smoothstep(0.45, 0.2, ph);
	vec2 head = start + dir * ph * 1.4;
	vec2 q = vec2(uv.x * aspect, uv.y);
	vec2 h = vec2(head.x * aspect, head.y);
	vec2 tail = h - vec2(dir.x * aspect, dir.y) * 0.25;
	vec2 pa = q - tail;
	vec2 ba = h - tail;
	float k = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	float dist = length(pa - ba * k);
	return smoothstep(0.004, 0.0, dist) * k * k * life * on + exp(-length(q - h) * 120.0) * life * on;
}

float data_rain(vec2 uv, float tt) {
	vec2 cells = vec2(46.0 * aspect, 30.0);
	vec2 q = uv * cells;
	vec2 id = floor(q);
	vec2 f = fract(q);
	float spd = 0.25 + hash(vec2(id.x, 3.0)) * 0.5;
	float head = fract(tt * spd + hash(vec2(id.x, 7.0)));
	float y = uv.y;
	float trail = smoothstep(0.35, 0.0, head - y) * step(y, head);
	float glyph = step(0.45, hash(floor(f * vec2(3.0, 5.0)) + id * 7.0 + floor(tt * (2.0 + hash(id) * 6.0))));
	glyph *= step(0.15, f.x) * step(f.x, 0.85) * step(0.1, f.y) * step(f.y, 0.9);
	float lead = smoothstep(0.03, 0.0, abs(head - y));
	return glyph * (trail * 0.7 + lead * 1.2) * step(0.35, hash(vec2(id.x, 11.0)));
}

float ripples(vec2 uv, float tt) {
	float r = 0.0;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 cells = vec2((3.0 + fi * 2.0) * aspect, 3.0 + fi * 2.0);
		vec2 q = uv * cells;
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5;
		float ph = fract(tt * (0.25 + hash(id + fi) * 0.25) + hash(id + 2.0 + fi));
		vec2 c = (hash2(id + 5.0 + fi) - 0.5) * 0.5;
		float d = length(f - c);
		float rad = ph * 0.45;
		float ring = smoothstep(0.02, 0.0, abs(d - rad)) + smoothstep(0.02, 0.0, abs(d - rad * 0.6)) * 0.5;
		r += ring * (1.0 - ph) * step(0.3, hash(id + 8.0 + fi));
	}
	return r;
}

vec2 glitch_offset(vec2 uv, float tt, float amt) {
	float band = floor(uv.y * 28.0);
	float g = step(1.0 - amt * 0.22, hash(vec2(band, floor(tt * 9.0))));
	return vec2((hash(vec2(band, floor(tt * 17.0))) - 0.5) * 0.12 * g, 0.0);
}

vec3 apply_overlay(int which, float amt, vec3 col, vec2 uv, float tt, float d) {
	if (which == 0 || amt <= 0.0) return col;
	if (which == 1) {
		col += mix(color_c.rgb, vec3(0.8, 0.85, 0.9), 0.5) * clamp(rain(uv, tt), 0.0, 1.0) * amt * 0.9;
	} else if (which == 2) {
		vec2 sway = vec2(sin(tt * 0.7 + uv.y * 6.0) * 0.02, 0.0);
		float s = particles(uv + sway, vec2(18.0 * aspect, 18.0), vec2(0.0, -1.2), 0.18, tt, 1.0, 0.5)
				+ particles(uv + sway * 1.5, vec2(9.0 * aspect, 9.0), vec2(0.0, -0.8), 0.14, tt, 5.0, 0.4);
		col = mix(col, vec3(1.0), clamp(s, 0.0, 1.0) * amt * 0.8);
	} else if (which == 3) {
		vec2 cells = vec2(60.0 * aspect, 60.0);
		vec2 id = floor(uv * cells);
		float tw = 0.5 + 0.5 * sin(tt * (1.0 + hash(id) * 3.0) + hash(id + 3.0) * 6.28);
		col += vec3(particles(uv, cells, vec2(0.0), 0.12, 0.0, 9.0, 0.25) * tw) * amt;
	} else if (which == 4) {
		vec2 cells = vec2(6.0 * aspect, 6.0);
		vec2 q = uv * cells;
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5;
		vec2 pos = vec2(sin(tt * 0.5 + hash(id) * 6.28), cos(tt * 0.37 + hash(id + 1.0) * 6.28)) * 0.35;
		float dd = length(f - pos);
		float glow = exp(-dd * dd * 120.0) * (0.5 + 0.5 * sin(tt * 2.0 + hash(id) * 9.0)) * step(0.4, hash(id + 4.0));
		col += color_c.rgb * glow * amt * 1.5;
	} else if (which == 5) {
		float s = particles(uv, vec2(40.0 * aspect, 40.0), vec2(0.15, 0.25), 0.1, tt, 3.0, 0.2)
				+ particles(uv, vec2(22.0 * aspect, 22.0), vec2(-0.1, 0.15), 0.08, tt, 8.0, 0.15);
		col = mix(col, color_c.rgb, clamp(s, 0.0, 1.0) * amt * 0.5);
	} else if (which == 6) {
		vec2 sway = vec2(sin(tt * 2.0 + uv.y * 10.0) * 0.01, 0.0);
		float e = particles(uv + sway, vec2(22.0 * aspect, 22.0), vec2(0.2, 1.4), 0.22, tt, 11.0, 0.35)
				+ particles(uv - sway, vec2(12.0 * aspect, 12.0), vec2(-0.1, 0.9), 0.18, tt, 17.0, 0.3);
		float flick = 0.6 + 0.4 * sin(tt * 13.0 + uv.x * 40.0);
		col += vec3(1.0, 0.5, 0.15) * clamp(e, 0.0, 1.0) * flick * amt * 1.8 * (0.45 + 0.55 * uv.y);
	} else if (which == 7) {
		col += mix(color_c.rgb, vec3(0.85, 0.95, 1.0), 0.6) * clamp(bubbles(uv, tt), 0.0, 1.0) * amt * 0.6;
	} else if (which == 8) {
		col = mix(col, mix(color_c.rgb, vec3(1.0, 0.72, 0.82), 0.6), clamp(petals(uv, tt), 0.0, 1.0) * amt * 0.85);
	} else if (which == 9) {
		float slot = floor(tt * 1.3);
		float strike = step(0.82, hash(vec2(slot, 3.0)));
		float ph = fract(tt * 1.3);
		float flash = strike * (exp(-ph * 14.0) + 0.6 * exp(-abs(ph - 0.12) * 40.0));
		col += mix(vec3(0.85, 0.9, 1.0), color_c.rgb, 0.3) * flash * amt * (1.2 - uv.y * 0.6);
	} else if (which == 10) {
		float m = fbm(vec2(uv.x * aspect * 1.5 + tt * 0.05, uv.y * 3.0 - tt * 0.02));
		m = smoothstep(0.3, 0.65, m) * smoothstep(0.15, 0.9, uv.y);
		col = mix(col, color_c.rgb * 0.7 + 0.2, m * amt);
	} else if (which == 11) {
		col *= 1.0 - amt * 0.3 * (0.5 + 0.5 * sin(uv.y * 900.0));
		col *= 1.0 - amt * 0.06 * hash(vec2(floor(tt * 30.0), 1.0));
		col += vec3(0.0, 0.03, 0.02) * amt;
	} else if (which == 12) {
		float band = floor(uv.y * 28.0);
		float g = step(1.0 - amt * 0.22, hash(vec2(band, floor(tt * 9.0))));
		col = mix(col, col.gbr * 1.1, g * 0.45);
		col += vec3(g * step(0.7, hash(vec2(band, floor(tt * 23.0))))) * 0.05;
	} else if (which == 13) {
		col += mix(color_c.rgb, vec3(1.0), 0.6) * sparkles(uv, tt) * amt;
	} else if (which == 14) {
		float beat = pow(max(0.0, sin(tt * 3.6)), 14.0) + 0.6 * pow(max(0.0, sin(tt * 3.6 - 0.55)), 14.0);
		col *= 1.0 - amt * beat * clamp(d * 2.2, 0.0, 1.0) * 0.7;
		col = mix(col, col * vec3(1.25, 0.8, 0.8), amt * beat * 0.4);
	} else if (which == 15) {
		// rays: slow diagonal shafts of light from the top
		float s = uv.x * aspect * 0.8 + uv.y * 0.55;
		float shafts = pow(noise(vec2(s * 7.0, tt * 0.08)), 2.5) * 1.4 + pow(noise(vec2(s * 17.0 + 3.0, tt * 0.12)), 4.0) * 0.6;
		float fade = smoothstep(1.0, 0.0, uv.y) * (0.75 + 0.25 * sin(tt * 0.4));
		col += mix(color_c.rgb, vec3(1.0, 0.95, 0.8), 0.5) * shafts * fade * amt * 0.45;
	} else if (which == 16) {
		// clouds: large soft shapes drifting sideways, in the upper part
		float m = fbm(vec2(uv.x * aspect * 0.9 - tt * 0.025, uv.y * 2.4 + 1.3));
		m = smoothstep(0.48, 0.75, m) * smoothstep(0.9, 0.25, uv.y);
		col = mix(col, mix(color_c.rgb, vec3(1.0), 0.55), m * amt * 0.85);
	} else if (which == 17) {
		// smoke: dark plumes rising and curling
		vec2 q = vec2(uv.x * aspect * 1.6 + sin(uv.y * 3.0 + tt * 0.3) * 0.3, uv.y * 1.4 + tt * 0.12);
		float m = fbm(q + fbm(q * 1.3 - tt * 0.05));
		m = smoothstep(0.45, 0.8, m) * smoothstep(0.0, 0.8, uv.y);
		col = mix(col, color_a.rgb * 0.35 + vec3(0.04), m * amt * 0.85);
	} else if (which == 18) {
		// confetti: many-coloured paper tumbling down
		float hue1;
		float hue2;
		float c1 = box_particles(uv, vec2(10.0 * aspect, 10.0), vec2(0.0, -1.1), tt, 1.0, hue1);
		float c2 = box_particles(uv, vec2(6.0 * aspect, 6.0), vec2(0.0, -0.8), tt, 7.0, hue2);
		vec3 k1 = 0.6 + 0.4 * cos(6.2831 * (hue1 + vec3(0.0, 0.33, 0.67)));
		vec3 k2 = 0.6 + 0.4 * cos(6.2831 * (hue2 + vec3(0.0, 0.33, 0.67)));
		col = mix(col, k1, c1 * amt);
		col = mix(col, k2, c2 * amt);
	} else if (which == 19) {
		// leaves: orange, red and brown leaves blown across
		float tone;
		float l = clamp(leaves(uv, tt, tone), 0.0, 1.0);
		vec3 lc = mix(vec3(0.85, 0.42, 0.1), vec3(0.55, 0.2, 0.07), tone);
		lc = mix(lc, vec3(0.8, 0.65, 0.15), step(0.75, tone));
		col = mix(col, mix(lc, color_c.rgb, 0.15), l * amt * 0.9);
	} else if (which == 20) {
		// sand: fast horizontal streaks in gusts
		float gust = 0.6 + 0.4 * sin(tt * 0.7) * sin(tt * 0.31);
		vec2 q = vec2(uv.x * aspect * 3.0 - tt * (2.5 + gust * 2.0), uv.y * 120.0);
		float row = floor(q.y);
		float streak = step(0.75, hash(vec2(row, 3.0))) * smoothstep(0.45, 0.9, noise(vec2(q.x * (1.5 + hash(vec2(row, 1.0)) * 2.0), row)));
		float grains = particles(uv, vec2(70.0 * aspect, 70.0), vec2(-4.0 - gust * 2.0, 0.3), 0.14, tt, 21.0, 0.35);
		vec3 sc = mix(color_c.rgb, vec3(0.92, 0.76, 0.5), 0.6);
		col = mix(col, sc, clamp(streak * 0.55 + grains, 0.0, 1.0) * amt * (0.5 + gust * 0.5) * smoothstep(0.05, 0.6, uv.y));
	} else if (which == 21) {
		// shooting stars: now and then a meteor with a tail
		float m = meteor(uv, tt, 0.0) + meteor(uv, tt, 0.37) + meteor(uv, tt, 0.71);
		col += mix(vec3(1.0), color_c.rgb, 0.25) * clamp(m, 0.0, 1.5) * amt;
	} else if (which == 22) {
		// data: falling columns of glyphs
		col += mix(color_c.rgb, vec3(0.5, 1.0, 0.8), 0.3) * data_rain(uv, tt) * amt * 0.8;
	} else if (which == 23) {
		// ripples: rings spreading on a surface
		col += mix(color_c.rgb, vec3(1.0), 0.4) * clamp(ripples(uv, tt), 0.0, 1.0) * amt * 0.5;
	}
	return col;
}

void fragment() {
	vec2 uv = UV;
	float tt = TIME + time_offset;
	if (overlay == 12) uv += glitch_offset(uv, tt, overlay_amount);
	if (overlay2 == 12) uv += glitch_offset(uv, tt, overlay2_amount);
	vec2 p = vec2(uv.x * aspect, uv.y) * scale;
	float t = tt * speed;
	vec3 col;
	if (style == 1) col = base_gradient(uv, p, t);
	else if (style == 2) col = base_geometric(uv, p, t);
	else if (style == 3) col = base_waves(uv, p, t);
	else if (style == 4) col = base_aurora(uv, p, t);
	else if (style == 5) col = base_bokeh(uv, p, t);
	else if (style == 6) col = base_plasma(uv, p, t);
	else if (style == 7) col = base_cells(uv, p, t);
	else if (style == 8) col = base_tunnel(uv, p, t);
	else if (style == 9) col = base_ink(uv, p, t);
	else if (style == 10) col = base_hills(uv, p, t);
	else if (style == 11) col = base_city(uv, p, t);
	else if (style == 12) col = base_sky(uv, p, t);
	else if (style == 13) col = base_nebula(uv, p, t);
	else if (style == 14) col = base_forest(uv, p, t);
	else col = base_fog(p, t);

	float d = distance(UV, vec2(0.5));
	col = apply_overlay(overlay, overlay_amount, col, UV, tt, d);
	col = apply_overlay(overlay2, overlay2_amount, col, UV, tt, d);
	col *= 1.0 - vignette * d * d * 1.2;
	col += (hash(UV * 813.0 + fract(TIME) * 37.0) - 0.5) * grain;
	COLOR = vec4(col, alpha);
}

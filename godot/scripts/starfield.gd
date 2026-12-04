# "Universe" themes: a 3D starfield (about 50,000 stars in 12 depth layers, two per cell) that flies toward the
# viewer, twinkles and gathers into star groups, with faint nebula clouds. A mouse click opens a hole for ~1.6 s:
# Dark Universe = black hole (pulls the stars in), Light Universe = white hole (pushes them out).
# Everything is drawn by one shader on the GPU, so it costs the same with 5k or 50k stars.
extends Control

const BG_SHADER := """
shader_type canvas_item;
uniform bool light = false;
uniform vec2 res = vec2(1280.0, 720.0);
uniform vec2 hole = vec2(-10.0);   // pixels
uniform float hole_age = 99.0;     // seconds since the click
uniform float speed = 0.035;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
vec2 h22(vec2 p) { float n = h21(p); return vec2(n, h21(p + n)); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) { float v = 0.0, a = 0.5; for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; } return v; }

void fragment() {
	vec2 px = UV * res;
	float aspect = res.x / res.y;
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	// hole: gravitational lens around the click point
	vec2 hp = (hole / res - 0.5) * vec2(aspect, 1.0);
	float life = clamp(1.0 - hole_age / 1.6, 0.0, 1.0);
	float grow = smoothstep(0.0, 0.25, hole_age);
	vec2 d = p - hp;
	float r = length(d) + 1e-4;
	float pull = life * grow * 0.035 / (r + 0.02);
	p += (light ? 1.0 : -1.0) * normalize(d) * min(pull, r * 0.9);
	// slow rotation of the whole sky
	float a = TIME * 0.01;
	p = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * p;

	vec3 col = light ? mix(vec3(0.96, 0.97, 1.0), vec3(0.86, 0.90, 0.99), length(p) * 0.8)
	                 : mix(vec3(0.004, 0.006, 0.02), vec3(0.02, 0.03, 0.07), 1.0 - length(p) * 0.9);
	// nebula clouds (star group regions)
	float neb = fbm(p * 1.6 + vec2(TIME * 0.004, 0.0));
	float neb2 = fbm(p * 3.1 - vec2(0.0, TIME * 0.006) + 7.0);
	vec3 nebc = light ? mix(vec3(0.62, 0.70, 0.98), vec3(0.98, 0.72, 0.86), neb2) : mix(vec3(0.10, 0.18, 0.45), vec3(0.42, 0.10, 0.40), neb2);
	col = mix(col, nebc, smoothstep(0.48, 0.85, neb) * (light ? 0.28 : 0.35));

	// stars: 12 depth layers flying toward the viewer, 2 stars per cell
	for (int i = 0; i < 12; i++) {
		float fi = float(i);
		float depth = fract(fi / 12.0 + TIME * speed);
		float scale = mix(70.0, 2.5, depth);
		float fade = smoothstep(0.0, 0.25, depth) * smoothstep(1.0, 0.82, depth);
		vec2 q = p * scale + fi * 17.13;
		vec2 cell = floor(q);
		vec2 f = fract(q) - 0.5;
		// star groups: more stars where the low-frequency noise is high
		float group = smoothstep(0.35, 0.8, fbm(cell / scale * 2.2 + fi));
		for (int k = 0; k < 2; k++) {
			vec2 c = cell + float(k) * 91.7;
			float present = step(1.0 - (0.35 + 0.6 * group), h21(c + 3.1));
			vec2 off = (h22(c) - 0.5) * 0.6;
			float size = mix(0.015, 0.09, h21(c + 9.7)) * mix(0.5, 1.6, depth);
			float dist = length(f - off);
			float tw = 0.55 + 0.45 * sin(TIME * mix(1.5, 5.0, h21(c + 1.3)) + h21(c) * 6.283);
			float s = smoothstep(size, 0.0, dist) * present * fade * tw;
			s += smoothstep(size * 4.0, 0.0, dist) * present * fade * 0.12;   // glow
			float hue = h21(c + 5.5);
			vec3 sc = light ? mix(vec3(0.10, 0.14, 0.38), vec3(0.45, 0.12, 0.40), hue)
			                : mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.92, 0.75), hue);
			col = light ? mix(col, sc, clamp(s, 0.0, 1.0)) : col + sc * s;
		}
	}
	// the hole itself: dark core + bright ring (black hole), or bright core + soft ring (white hole)
	float rr = length((px - hole) / res.y);
	float rad = 0.055 * grow * life;
	float ring = smoothstep(rad * 1.6, rad, rr) * smoothstep(rad * 0.75, rad, rr);
	if (light) {
		col = mix(col, vec3(1.0), smoothstep(rad, rad * 0.2, rr) * life);
		col += vec3(0.55, 0.65, 1.0) * ring * 0.6 * life;
	} else {
		col = mix(col, vec3(0.0), smoothstep(rad, rad * 0.6, rr) * life);
		col += mix(vec3(1.0, 0.55, 0.15), vec3(0.4, 0.6, 1.0), 0.5 + 0.5 * sin(atan(px.y - hole.y, px.x - hole.x) * 3.0 + TIME * 6.0)) * ring * life;
	}
	COLOR = vec4(col, 1.0);
}
"""

# Drawn above the UI for a moment so the hole is visible even when the click lands on a panel.
const FX_SHADER := """
shader_type canvas_item;
uniform bool light = false;
uniform vec2 res = vec2(1280.0, 720.0);
uniform vec2 hole = vec2(-10.0);
uniform float hole_age = 99.0;
void fragment() {
	vec2 px = UV * res;
	float life = clamp(1.0 - hole_age / 0.9, 0.0, 1.0);
	float rr = length((px - hole) / res.y);
	float rad = mix(0.01, 0.09, clamp(hole_age / 0.9, 0.0, 1.0));
	float ring = smoothstep(rad + 0.012, rad, rr) * smoothstep(rad - 0.02, rad, rr);
	float core = smoothstep(0.03, 0.0, rr) * life;
	vec3 c = light ? vec3(1.0) : vec3(0.0);
	vec3 rc = light ? vec3(0.6, 0.75, 1.0) : vec3(1.0, 0.6, 0.2);
	COLOR = vec4(mix(rc, c, core), max(ring * life * 0.9, core * 0.85));
}
"""

var light := false
var _bg: ColorRect
var _fx: ColorRect
var _bg_mat: ShaderMaterial
var _fx_mat: ShaderMaterial
var _age := 99.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg = ColorRect.new()
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_mat = ShaderMaterial.new()
	var s := Shader.new()
	s.code = BG_SHADER
	_bg_mat.shader = s
	_bg.material = _bg_mat
	add_child(_bg)
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_fx = ColorRect.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx_mat = ShaderMaterial.new()
	var s2 := Shader.new()
	s2.code = FX_SHADER
	_fx_mat.shader = s2
	_fx.material = _fx_mat
	layer.add_child(_fx)
	for m in [_bg_mat, _fx_mat]:
		m.set_shader_parameter("light", light)


func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_age = 0.0
		for m in [_bg_mat, _fx_mat]:
			m.set_shader_parameter("hole", mb.position)


func _process(delta: float) -> void:
	_age += delta
	var r := get_viewport_rect().size
	for m in [_bg_mat, _fx_mat]:
		m.set_shader_parameter("res", r)
		m.set_shader_parameter("hole_age", _age)
	_fx.visible = _age < 1.0

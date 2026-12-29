shader_type canvas_item;

uniform float surface_y = 700.0;
uniform float world_height = 12000.0;

varying vec4 v_custom;
varying vec2 v_local;
varying float v_world_y;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	v_local = VERTEX;
	v_world_y = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).y;
}

void fragment() {
	float variant = v_custom.r;
	float state = v_custom.g;

	// Subtle organic angular perturbation per grain variant (8-12 pebble feel)
	float ang = atan(v_local.y, v_local.x);
	float lobes = 1.0 + 0.06 * sin(ang * 3.0 + variant * 25.13) + 0.04 * cos(ang * 5.0 - variant * 17.4);
	float r2 = dot(v_local, v_local) / (lobes * lobes);
	if (r2 > 1.0) {
		discard;
	}

	float nz = sqrt(max(0.0, 1.0 - r2));
	vec3 n = normalize(vec3(v_local.x, v_local.y, nz));

	// Warm top-left light source
	vec3 light_dir = normalize(vec3(-0.32, -0.76, 0.57));
	float ndotl = clamp(dot(n, light_dir), 0.0, 1.0);

	// Rich warm sand palette (amber quartz -> golden ochre -> toasted sienna)
	vec3 c_light = vec3(0.93, 0.80, 0.56);
	vec3 c_mid   = vec3(0.80, 0.64, 0.42);
	vec3 c_dark  = vec3(0.62, 0.47, 0.30);
	vec3 base_col = variant < 0.5
		? mix(c_dark, c_mid, variant * 2.0)
		: mix(c_mid, c_light, (variant - 0.5) * 2.0);

	// Depth darkening as the player descends into the shaft
	float depth_t = clamp((v_world_y - surface_y) / max(1.0, world_height - surface_y), 0.0, 1.0);
	base_col *= mix(1.0, 0.58, depth_t * 0.85);

	// Soft contact shadow around grain perimeter + warm quartz glint
	float ao = smoothstep(1.0, 0.70, r2);
	float spec = pow(clamp(dot(reflect(-light_dir, n), vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 12.0) * 0.18;
	vec3 col = base_col * (0.52 + 0.58 * ndotl) * (0.76 + 0.24 * ao) + vec3(1.0, 0.94, 0.80) * spec;

	// Highlight grain currently held
	if (state > 1.5) {
		col = mix(col, vec3(1.0, 0.89, 0.52), 0.45);
	}

	float alpha = smoothstep(1.0, 0.88, r2);
	COLOR = vec4(col, alpha);
}

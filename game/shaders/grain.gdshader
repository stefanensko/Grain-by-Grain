shader_type canvas_item;

uniform float surface_y = 1000.0;
uniform float world_height = 12600.0;

varying vec4 v_custom;
varying vec2 v_local;
varying float v_world_y;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	// QuadMesh spans [-1, 1] in local space
	v_local = VERTEX;
	v_world_y = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).y;
}

void fragment() {
	float r2 = dot(v_local, v_local);
	if (r2 > 1.0) {
		discard;
	}

	float variant = v_custom.r;
	float state = v_custom.g;

	// Pseudo-3D spherical normal for 2.5D tactile pebble/grain look
	float nz = sqrt(max(0.0, 1.0 - r2));
	vec3 n = normalize(vec3(v_local.x, v_local.y, nz));

	// Warm top-left light source
	vec3 light_dir = normalize(vec3(-0.35, -0.75, 0.56));
	float ndotl = clamp(dot(n, light_dir), 0.0, 1.0);

	// Natural sand palette (warm ochre -> golden quartz -> dusty sienna)
	vec3 c_light = vec3(0.89, 0.77, 0.56);
	vec3 c_mid   = vec3(0.76, 0.61, 0.41);
	vec3 c_dark  = vec3(0.58, 0.45, 0.30);
	vec3 base_col = variant < 0.5
		? mix(c_dark, c_mid, variant * 2.0)
		: mix(c_mid, c_light, (variant - 0.5) * 2.0);

	// Subtle darkening with depth into the shaft
	float depth_t = clamp((v_world_y - surface_y) / max(1.0, world_height - surface_y), 0.0, 1.0);
	base_col *= mix(1.0, 0.62, depth_t * 0.85);

	// Diffuse + warm rim/specular + soft ambient occlusion at grain edge
	float ao = smoothstep(1.0, 0.68, r2);
	float spec = pow(clamp(dot(reflect(-light_dir, n), vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 10.0) * 0.16;
	vec3 col = base_col * (0.48 + 0.62 * ndotl) * (0.72 + 0.28 * ao) + vec3(1.0, 0.94, 0.82) * spec;

	// Highlight grain currently held by the finger
	if (state > 1.5) {
		col = mix(col, vec3(1.0, 0.88, 0.55), 0.45);
	}

	// Crisp anti-aliased edge
	float alpha = smoothstep(1.0, 0.82, r2);
	COLOR = vec4(col, alpha);
}

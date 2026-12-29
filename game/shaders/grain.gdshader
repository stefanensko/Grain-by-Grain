shader_type canvas_item;

uniform float surface_y = 700.0;
uniform float world_height = 12000.0;

varying vec4 v_custom;
varying vec2 v_local;
varying vec2 v_world_pos;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	v_local = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float variant = v_custom.r;
	float state = v_custom.g;

	float ang = atan(v_local.y, v_local.x);
	float lobes = 1.0 + 0.05 * sin(ang * 3.0 + variant * 25.13) + 0.03 * cos(ang * 5.0 - variant * 17.4);
	float r2 = dot(v_local, v_local) / (lobes * lobes);
	if (r2 > 1.0) {
		discard;
	}

	float nz = sqrt(max(0.0, 1.0 - r2));
	vec3 n = normalize(vec3(v_local.x, v_local.y, nz));
	vec3 light_dir = normalize(vec3(-0.32, -0.76, 0.57));
	float ndotl = clamp(dot(n, light_dir), 0.0, 1.0);

	// Crisp wavy geological boundaries dividing the 5 hardness strata
	float pile_h = max(1.0, world_height - surface_y);
	float wave = sin(v_world_pos.x * 0.016) * 28.0 + cos(v_world_pos.x * 0.039 + 1.1) * 12.0;
	float d = clamp((v_world_pos.y - surface_y + wave) / pile_h, 0.0, 1.0);

	// 5 clearly divided strata matching layer1_economy.json (with darker seam at each boundary)
	vec3 c0 = vec3(0.93, 0.82, 0.58); // 0.00-0.16: Sabbia dorata
	vec3 c1 = vec3(0.84, 0.61, 0.32); // 0.16-0.36: Ocra compatta
	vec3 c2 = vec3(0.77, 0.42, 0.26); // 0.36-0.56: Arenaria rossa
	vec3 c3 = vec3(0.73, 0.45, 0.42); // 0.56-0.78: Terracotta rosa
	vec3 c4 = vec3(0.45, 0.30, 0.21); // 0.78-1.00: Basalto profondo

	vec3 strata_col = c0;
	float seam_dist = 1.0;
	if (d < 0.16) {
		strata_col = c0;
		seam_dist = abs(d - 0.16);
	} else if (d < 0.36) {
		strata_col = c1;
		seam_dist = min(abs(d - 0.16), abs(d - 0.36));
	} else if (d < 0.56) {
		strata_col = c2;
		seam_dist = min(abs(d - 0.36), abs(d - 0.56));
	} else if (d < 0.78) {
		strata_col = c3;
		seam_dist = min(abs(d - 0.56), abs(d - 0.78));
	} else {
		strata_col = c4;
		seam_dist = abs(d - 0.78);
	}

	// Crisp darker sedimentary dividing seam between strata + fine internal bedding
	float seam = smoothstep(0.0, 0.008, seam_dist);
	float micro_bed = 0.94 + 0.06 * sin(d * 180.0 + variant * 2.0);
	vec3 base_col = strata_col * (0.86 + 0.26 * variant) * micro_bed * mix(0.62, 1.0, seam);

	float ao = smoothstep(1.0, 0.72, r2);
	float spec = pow(clamp(dot(reflect(-light_dir, n), vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 12.0) * 0.18;
	vec3 col = base_col * (0.56 + 0.54 * ndotl) * (0.78 + 0.22 * ao) + vec3(1.0, 0.94, 0.80) * spec;

	// Golden mineral flecks (more frequent in deeper harder strata!)
	float fleck_thresh = mix(0.988, 0.968, d);
	if (variant > fleck_thresh) {
		col = mix(col, vec3(1.0, 0.88, 0.42), 0.72) + vec3(0.24, 0.18, 0.05) * ndotl;
	}

	if (state > 1.5) {
		col = mix(col, vec3(1.0, 0.89, 0.52), 0.45);
	}

	float alpha = smoothstep(1.0, 0.88, r2);
	COLOR = vec4(col, alpha);
}

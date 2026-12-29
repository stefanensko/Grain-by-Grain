shader_type canvas_item;

uniform float surface_y = 700.0;
uniform float world_height = 12000.0;

varying vec4 v_custom;
varying vec2 v_local;
varying vec2 v_world_pos;

vec3 strata_palette(float band) {
	// 7 rich natural desert/canyon sand strata colors that cycle organically with depth
	float idx = mod(band, 7.0);
	vec3 c0 = vec3(0.92, 0.80, 0.56); // sunlit golden quartz
	vec3 c1 = vec3(0.84, 0.63, 0.35); // warm honey ochre
	vec3 c2 = vec3(0.77, 0.45, 0.27); // terracotta sienna
	vec3 c3 = vec3(0.78, 0.52, 0.47); // rose sandstone
	vec3 c4 = vec3(0.89, 0.81, 0.66); // cream limestone vein
	vec3 c5 = vec3(0.68, 0.38, 0.24); // deep desert copper
	vec3 c6 = vec3(0.56, 0.40, 0.28); // warm volcanic umber

	if (idx < 1.0) return mix(c0, c1, smoothstep(0.0, 1.0, idx));
	if (idx < 2.0) return mix(c1, c2, smoothstep(0.0, 1.0, idx - 1.0));
	if (idx < 3.0) return mix(c2, c3, smoothstep(0.0, 1.0, idx - 2.0));
	if (idx < 4.0) return mix(c3, c4, smoothstep(0.0, 1.0, idx - 3.0));
	if (idx < 5.0) return mix(c4, c5, smoothstep(0.0, 1.0, idx - 4.0));
	if (idx < 6.0) return mix(c5, c6, smoothstep(0.0, 1.0, idx - 5.0));
	return mix(c6, c0, smoothstep(0.0, 1.0, idx - 6.0));
}

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	v_local = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float variant = v_custom.r;
	float state = v_custom.g;

	// Subtle organic pebble silhouette per grain
	float ang = atan(v_local.y, v_local.x);
	float lobes = 1.0 + 0.05 * sin(ang * 3.0 + variant * 25.13) + 0.03 * cos(ang * 5.0 - variant * 17.4);
	float r2 = dot(v_local, v_local) / (lobes * lobes);
	if (r2 > 1.0) {
		discard;
	}

	float nz = sqrt(max(0.0, 1.0 - r2));
	vec3 n = normalize(vec3(v_local.x, v_local.y, nz));

	// Warm top-left light source
	vec3 light_dir = normalize(vec3(-0.32, -0.76, 0.57));
	float ndotl = clamp(dot(n, light_dir), 0.0, 1.0);

	// Wavy geological strata bands (visible immediately and evolving richly down the shaft)
	float wave = sin(v_world_pos.x * 0.017) * 26.0 + cos(v_world_pos.x * 0.043 + 1.2) * 11.0;
	float rel_y = max(0.0, (v_world_pos.y - surface_y) + wave);
	float band = rel_y / 145.0;
	vec3 strata_col = strata_palette(band);

	// Natural per-grain tonal variation around the stratum color
	vec3 base_col = strata_col * (0.84 + 0.30 * variant);

	// Subtle darkening with overall depth into the shaft
	float depth_t = clamp((v_world_pos.y - surface_y) / max(1.0, world_height - surface_y), 0.0, 1.0);
	base_col *= mix(1.0, 0.68, depth_t * 0.85);

	// Soft contact shadow + quartz specular glint
	float ao = smoothstep(1.0, 0.72, r2);
	float spec = pow(clamp(dot(reflect(-light_dir, n), vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 12.0) * 0.18;
	vec3 col = base_col * (0.56 + 0.54 * ndotl) * (0.78 + 0.22 * ao) + vec3(1.0, 0.94, 0.80) * spec;

	// Occasional tiny golden mineral fleck glint (~1.5% of grains)
	if (variant > 0.984) {
		col = mix(col, vec3(1.0, 0.88, 0.44), 0.65) + vec3(0.22, 0.18, 0.05) * ndotl;
	}

	// Highlight grain currently held
	if (state > 1.5) {
		col = mix(col, vec3(1.0, 0.89, 0.52), 0.45);
	}

	float alpha = smoothstep(1.0, 0.88, r2);
	COLOR = vec4(col, alpha);
}

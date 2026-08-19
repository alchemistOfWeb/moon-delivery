shader_type sky;
// Procedural space background: gradient + hashed starfield + a sun disc/glow
// that automatically tracks the scene's DirectionalLight3D (the "Sun" node
// already present in every planet scene) - no external texture asset
// needed, and every knob below stays editable in the Inspector.

uniform vec3 sky_top_color : source_color = vec3(0.02, 0.02, 0.06);
uniform vec3 sky_horizon_color : source_color = vec3(0.05, 0.05, 0.1);
uniform vec3 ground_color : source_color = vec3(0.01, 0.01, 0.03);

uniform float star_density : hint_range(0.0, 0.05) = 0.012;
uniform float star_brightness : hint_range(0.0, 5.0) = 1.4;

uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform float sun_size : hint_range(0.001, 0.2) = 0.015;
uniform float sun_glow_size : hint_range(0.0, 0.4) = 0.08;
uniform float sun_glow_strength : hint_range(0.0, 2.0) = 0.4;

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

void sky() {
	vec3 dir = normalize(EYEDIR);

	vec3 base;
	if (dir.y >= 0.0) {
		base = mix(sky_horizon_color, sky_top_color, pow(dir.y, 0.6));
	} else {
		base = mix(sky_horizon_color, ground_color, pow(-dir.y, 0.6));
	}

	// Procedural stars: hash a fine grid over the view direction. Not a
	// physically even distribution, but a cheap, asset-free way to get a
	// convincing scattering of points that doesn't repeat visibly.
	vec3 cell = floor(dir * 500.0);
	float star_n = hash13(cell);
	float star_mask = step(1.0 - star_density, star_n);
	float twinkle = 0.6 + 0.4 * hash13(cell + 7.0);
	base += vec3(star_mask * star_brightness * twinkle);

	// Sun disc + soft glow, aligned with the scene's DirectionalLight3D.
	float sun_amount = dot(dir, LIGHT0_DIRECTION);
	float disc = smoothstep(1.0 - sun_size, 1.0 - sun_size * 0.3, sun_amount);
	float glow = smoothstep(1.0 - sun_glow_size, 1.0, sun_amount) * sun_glow_strength;
	base += sun_color * (disc * 4.0 + glow);

	COLOR = base;
}

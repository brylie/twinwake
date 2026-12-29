// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Three impressions per stamp. The two angled halves correspond to
// Trail's 36 paired steel cleats. Filter them into a single track at range.
void fragment() {
	float edge = abs(UV.x-0.5)*2.0;
	float phase = UV.y*3.0-edge*0.81;
	float footprint = fwidth(phase);
	float band = abs(fract(phase+0.5)-0.5);
	float bevel = 1.0-smoothstep(0.11,0.24,band);
	float tread = mix(bevel,0.37,smoothstep(0.09,0.6,footprint));
	float rim = smoothstep(0.74,0.91,edge);
	float weight = 1.0-smoothstep(0.91,1.0,edge);
	ALBEDO = mix(vec3(0.076,0.063,0.059),vec3(0.38,0.37,0.4),rim);
	ALPHA = weight*(0.13+0.37*tread)*(1.0-smoothstep(0.75,2.1,footprint));
}

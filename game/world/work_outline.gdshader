// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_never;

// A depth-tested projection on the work surface. The outline disappears
// behind a glove or a suit just like the equipment it identifies.
uniform vec3 tint : source_color;
uniform bool hover;

void fragment() {
	vec2 edge = min(UV, 1.0-UV) / max(fwidth(UV), vec2(0.00001));
	float d = min(edge.x,edge.y);
	float corner = max(edge.x,edge.y);
	float ink = smoothstep(0.0,0.95,d) * (1.0-smoothstep(2.1,3.2,d));
	float shade = 1.0-smoothstep(3.0,4.0,d);
	float intensity = hover ? 1.0 : 0.81*(1.0-smoothstep(9.0,13.0,corner));
	ALBEDO = mix(tint*0.05,tint,ink);
	ALPHA = mix(hover ? 0.052 : 0.0,0.97,shade)*intensity;
	if (d>4.0) ALBEDO = tint;
}

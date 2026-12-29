// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float gravity;
uniform float clock;
varying float strength;
varying float value;

void vertex() {
	float age = max(0.0,clock-INSTANCE_CUSTOM.w);
	vec3 velocity = INSTANCE_CUSTOM.xyz;
	vec3 offset = (velocity-vec3(0,0.5*gravity*age,0))*age;
	float dt = 2.0*max(velocity.y,0.01)/gravity;
	value = fract(float(INSTANCE_ID)*0.618034);
	strength = (1.0-smoothstep(0.77,1.0,age/dt))*smoothstep(0.0,0.055,age);
	vec4 view = MODELVIEW_MATRIX*vec4(offset,1.0);
	view.xy += VERTEX.xy*(0.008+0.032*value);
	POSITION = PROJECTION_MATRIX*view;
}

void fragment() {
	vec2 r = UV*2.0-1.0;
	ALBEDO = mix(vec3(0.171,0.142,0.125),vec3(0.871,0.843,0.798),value);
	ALPHA = strength*0.73*max(0.0,1.0-dot(r,r));
}

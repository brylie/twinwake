// SPDX-License-Identifier: Apache-2.0
shader_type particles;
render_mode disable_force;

// Both streams originate on a ring. Fragments peel outwards from the lip
// of the shield. The plume widens as the surrounding air thins.
uniform bool fragments = false;
uniform float lip = 1.0;
uniform float reach = 6.0;
uniform float vacuum = 0.0;

float random01(float seed) {
	vec3 v = fract(vec3(seed)*vec3(0.1031,0.1030,0.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}

void start() {
	float seed = float((NUMBER + RANDOM_SEED) % 49157u);
	float angle = random01(seed)*TAU;
	float r = random01(seed+17.0);
	float speed = random01(seed+37.0);
	float size = random01(seed+7.0);
	vec3 radial = vec3(cos(angle),0,sin(angle));
	float width = fragments ? lip + mix(-0.012,0.083,r) : mix(0.185,0.525,sqrt(r));
	float scale = fragments ? mix(0.20,1.30,size) : mix(0.37,1.14,size);
	TRANSFORM = mat4(1.0);
	TRANSFORM[0].x = scale;
	TRANSFORM[1].y = scale;
	TRANSFORM[2].z = scale;
	TRANSFORM[3].xyz = radial*width + vec3(0,(random01(seed+44.0)-0.5)*0.086,0);
	float axial = fragments ? mix(5.2,17.4,speed) : -reach*mix(2.28,3.25,speed);
	float opening = fragments ? 0.22 : mix(0.119,0.254,vacuum);
	VELOCITY = vec3(0,axial,0)+radial*(abs(axial)*opening*(0.14+0.86*r));
	CUSTOM = vec4(angle,0.0,speed,1.0);
	COLOR = vec4(1.0);
}

void process() {
	CUSTOM.y += DELTA/LIFETIME;
	if (fragments) {
		VELOCITY.y += 2.7*DELTA;
	} else {
		float curl = 2.45*sin(CUSTOM.x*13.0+CUSTOM.y*4.6);
		VELOCITY.xz += DELTA*curl*vec2(-sin(CUSTOM.x),cos(CUSTOM.x));
	}
	if (CUSTOM.y >= 1.0) { ACTIVE = false; }
}

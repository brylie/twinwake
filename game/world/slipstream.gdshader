// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, depth_draw_never, blend_mix, cull_disabled;
uniform sampler3D vapor : filter_linear, repeat_enable;
uniform float time;
uniform float load;
uniform float height;
uniform float radius;
uniform int profile = 0;
varying vec3 seed;
varying float strength;

// Independent, short-lived wisps follow the curved fairing and peel off
// at its shoulder. There is no enclosing mesh, silhouette or common rim.
vec3 position_at(float along, float a, vec3 id) {
	float t = clamp(along,0.0,1.0);
	float ogive = sqrt(1.0-pow(1.0-t,1.52))*(0.66+0.34*smoothstep(0.0,1.0,t));
	if (profile < 0) ogive = sqrt(1.0-pow(1.0-t,2.4));
	if (profile > 0) ogive = t*(1.16-0.16*t);
	float drift = smoothstep(0.40,2.4,along);
	float r = radius*(ogive+0.021+0.14*id.x+drift*(0.17+id.y*0.41));
	a += drift*0.091*sin(a*7.0+time*3.4);
	return vec3(r*sin(a),-along*height,r*cos(a));
}

void vertex() {
	seed = INSTANCE_CUSTOM.xyz;
	float age = fract(time*(1.17+seed.z*0.63)+INSTANCE_CUSTOM.w);
	float x = 0.04+0.55*seed.x+age*(1.11+1.29*seed.y);
	float a = TAU*seed.z+0.14*sin(time*2.7+seed.x*48.0);
	vec3 at = position_at(x,a,seed);
	vec3 axis = normalize(position_at(x+0.022,a,seed)-at);
	vec3 view = (MODELVIEW_MATRIX*vec4(at,1.0)).xyz;
	vec2 direction = (MODELVIEW_MATRIX*vec4(axis,0.0)).xy;
	float foreshorten = length(direction);
	vec2 forward = direction/max(0.0001,foreshorten);
	vec2 across = vec2(-forward.y,forward.x);
	float width = (0.075+0.20*seed.x+age*0.11)*radius;
	float length_m = height*(0.18+0.53*seed.y+0.55*age)*max(0.19,foreshorten);
	view.xy += across*VERTEX.x*width + forward*VERTEX.y*length_m;
	POSITION = PROJECTION_MATRIX*vec4(view,1.0);
	float limb = 1.0-abs(dot(normalize(view),normalize((MODELVIEW_MATRIX*vec4(sin(a),0,cos(a),0)).xyz)));
	strength = load*(0.27+limb*0.87)*smoothstep(0.0,0.17,age)*(1.0-smoothstep(0.29,1.0,age));
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	vec3 uvw = vec3(UV.x*0.027,UV.y*0.055+time*0.23,seed.x+time*0.018);
	float n = textureLod(vapor,uvw,0.0).r;
	float threads = textureLod(vapor,uvw*vec3(3.1,1.45,1.0)+seed.y,0.0).g;
	p.x += (n-0.5)*0.43;
	float feather = max(0.0,1.0-dot(p,p));
	ALBEDO = vec3(0.89,0.96,1.0);
	ALPHA = strength*feather*feather*0.44*(0.36+0.68*n+0.71*threads);
}

// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform vec3 sun;
uniform float time;
uniform float touchdown;
uniform float altitude;
uniform bool platform = false;
uniform sampler3D turbulence : filter_linear, repeat_enable;
varying vec3 local;

// Each wave adds its height and the analytic gradient of its surface.
// Long swells survive in the distance as small ripples become sub-pixel.
vec3 wave(vec2 p, vec2 k, float amplitude, float speed, float footprint) {
	float frequency = length(k);
	float phase = dot(p,k) + time * speed;
	float filter_width = 1.0 - smoothstep(0.65, 3.0, frequency * footprint);
	return vec3(sin(phase), k*cos(phase)) * amplitude * filter_width;
}

vec3 swell(vec2 p, float footprint) {
	vec3 v = wave(p,vec2(0.221,0.114),0.051,0.66,footprint);
	v += wave(p,vec2(-0.183,0.34),0.036,-0.83,footprint);
	v += wave(p,vec2(0.546,0.145),0.041,0.96,footprint);
	v += wave(p,vec2(0.762,-0.179),0.032,1.11,footprint);
	v += wave(p,vec2(-0.913,0.52),0.023,-1.28,footprint);
	v += wave(p,vec2(1.183,0.56),0.019,1.46,footprint);
	return v;
}

void vertex() {
	// Concentrate geometry around the pad or capsule, with a much coarser
	// grid where the sea meets the mathematical horizon.
	vec2 p = VERTEX.xz;
	VERTEX.xz *= 0.012 + 0.988 * pow(abs(p)/1300.0,vec2(2.0));
	VERTEX.y += swell(VERTEX.xz,0.0).x;
	local = VERTEX;
}

void fragment() {
	vec2 p = local.xz;
	vec3 ray = normalize((INV_VIEW_MATRIX * vec4(-VIEW,0.0)).xyz);
	float distance_away = length(p);
	float px = length(fwidth(p));
	// Wind lanes and intersecting wave packets. Each octave samples a
	// different oblique slice of noise so no orthogonal tile survives.
	vec3 sea = vec3(p.x*0.91-p.y*0.39,p.y*0.86+p.x*0.48,p.y*0.43-p.x*0.76);
	vec2 basin = textureLod(turbulence, (sea*0.0093+vec3(3.41,12.81,time*0.018))/64.0,0.0).rg-0.5;
	vec2 gust = textureLod(turbulence, (sea.yzx*0.046+basin.y*1.6+time*0.052)/64.0,0.0).rg-0.5;
	vec2 drift = textureLod(turbulence, (sea.zxy*0.194+gust.x*0.87+time*0.19)/64.0,0.0).rg-0.5;
	vec2 chop = textureLod(turbulence, (sea*1.35+drift.x*1.6+time*0.84)/64.0,0.0).rg-0.5;
	float wind = clamp(0.74+0.82*basin.y+0.63*gust.x+0.29*drift.y,0.18,1.29);
	vec3 v = swell(p+basin*33.0+gust*11.8+drift*2.7,px) * wind;
	vec2 q = p + v.yz*3.1 + drift + chop*0.25 + gust*3.1;
	v += wave(q,vec2(-2.01,2.52),0.017,2.12,px);
	v += wave(q,vec2(-1.1,-3.45),0.012,-2.61,px);
	v += wave(q + v.yz,vec2(5.62,2.98),0.0071,3.54,px);
	v += wave(q + v.zy,vec2(8.12,-6.29),0.0034,4.0,px);
	v += wave(q + v.yz,vec2(11.62,8.52),0.002,4.71,px);
	float near = 1.0-smoothstep(0.01,2.2,px);
	float offshore = 1.0-smoothstep(0.45,7.3,px);
	vec2 tilt = v.yz + chop*(0.092+wind*0.12)*near + 0.11*drift*offshore + gust*0.069*(1.0-smoothstep(3.0,26.0,px));
	tilt += basin*0.044;
	vec3 normal = normalize(vec3(-tilt.x,1.0,-tilt.y));
	float day = smoothstep(-0.15,0.15,sun.y);
	float fresnel = pow(1.0-clamp(dot(normal,-ray),0.0,1.0),3.7);
	float glitter = pow(max(0.0,dot(reflect(ray,normal),sun)),mix(35.0,206.0,near));
	vec3 ocean = mix(vec3(0.014,0.035,0.08), vec3(0.013,0.217,0.33), day);
	vec3 sky = mix(vec3(0.089,0.176,0.26),vec3(0.62,0.83,0.97), day);
	ocean += vec3(0.016,0.075,0.066)*(basin.x+gust.y*0.53);
	vec3 water = mix(ocean + vec3(0.029,0.29,0.32)*(v.x + 0.12*gust.y), sky, fresnel * 0.82);
	water += vec3(1.0,0.83,0.61)*glitter * day;
	float whitecaps = smoothstep(0.092,0.189,v.x+0.12*v.z+0.084*chop.y+0.038*drift.x);
	water += vec3(0.39,0.48,0.49)*whitecaps*wind*near;
	water = mix(water,sky,0.39*smoothstep(90.0,990.0,distance_away));
	float wake = distance_away - 0.89 - 2.25*touchdown;
	float foam = exp(-abs(wake + 2.6*v.x + chop.x)*1.6) * exp(-touchdown*0.50);
	if (touchdown >= 0.0) {
		water += vec3(0.69,0.84,0.95)*(foam + 0.38*exp(-abs(distance_away-0.8)*5.0));
	}
	if (platform) {
		// Darken the footprint of the floating platform. Wave crests break
		// against its rim even while the mission clock is held at zero.
		water *= 0.65 + 0.35*smoothstep(7.5,10.5,length(p+sun.xz*1.6));
		water += vec3(0.55,0.71,0.76) * exp(-abs(distance_away-7.7+v.x*3.1)*1.2) * near;
	}
	float shadow = 1.0 - 0.54 * (1.0-smoothstep(0.0,2.1,distance_away)) * (1.0 - smoothstep(0.0,5.0,altitude));
	ALBEDO = water*shadow;
	ALPHA = (1.0-smoothstep(350.0,1200.0,distance_away)) * (1.0-smoothstep(75.0,180.0,altitude));
}

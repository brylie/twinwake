// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded;
#include "res://game/world/weather.gdshaderinc"
#include "res://game/world/terrain.gdshaderinc"
uniform vec3 moon;
uniform vec3 tint : source_color;
uniform float daylight = 1.0;
uniform bool companion;
uniform sampler2D crewmate : filter_linear, repeat_disable;
uniform mat3 to_lens;
uniform float focal;

#include "res://game/world/reflection.gdshaderinc"

void fragment() {
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL), 0.0)).xyz);
	float pixel = min(0.2,length(fwidth(v))*0.5);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	vec3 sky = vec3(0.014,0.024,0.044)+vec3(0.064,0.069,0.074)*max(v.y,0.0);
	sky = body_reflection(v,sky,length(home)<length(moon) ? moon : home,length(home)<length(moon),pixel);
	sky = body_reflection(v,sky,length(home)<length(moon) ? home : moon,length(home)>=length(moon),pixel);
	// A gold or blue-green coating sits over the dark pressure visor.
	vec3 mirror = sky*(0.34+0.85*tint)+tint*(0.061+0.157*pow(max(v.z,0.0),5.0));
	if (companion) {
		// Project the reflected world ray through a second, suit-only camera
		// at this helmet. The probes exclude the glass to avoid feedback.
		vec3 ray = to_lens*v;
		vec2 uv = vec2(0.5) + vec2(1.0,-1.0)*focal*ray.xy/max(-ray.z,0.0001);
		vec2 step_uv = clamp(fwidth(uv)*0.20,vec2(0.0),vec2(0.013));
		if (ray.z < 0.0 && all(greaterThan(uv,vec2(0.0))) && all(lessThan(uv,vec2(1.0)))) {
			vec2 skew = vec2(step_uv.x,-step_uv.y);
			vec4 suit = (texture(crewmate,uv+step_uv)+texture(crewmate,uv-step_uv)
				+texture(crewmate,uv+skew)+texture(crewmate,uv-skew))*0.25;
			vec3 silver = suit.rgb * mix(vec3(0.99),tint,0.21);
			mirror = mirror*(1.0-suit.a*0.95)+silver*0.97;
		}
	}
	float spec = max(0.0,dot(v,sunlight));
	mirror += vec3(1.0,0.97,0.81)*(daylight*(1.32*pow(spec,420.0)+0.26*pow(spec,38.0))+0.24*fresnel);
	ALBEDO = mirror;
}

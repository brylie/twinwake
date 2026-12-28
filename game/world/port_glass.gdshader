// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded;
#include "res://game/world/weather.gdshaderinc"
#include "res://game/world/terrain.gdshaderinc"
#include "res://game/world/reflection.gdshaderinc"
uniform vec3 moon;
uniform float daylight = 1.0;
varying vec2 pane;

void vertex() {
	// The outer pressure pane has a shallow continuous bow. Never blend
	// the steep normals of the seal into the centre of a reflective face.
	pane = VERTEX.xy;
	NORMAL = normalize(vec3(pane * vec2(0.26, 0.21), 1.0));
}

void fragment() {
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL), 0.0)).xyz);
	float fresnel = pow(1.0-clamp(dot(VIEW,NORMAL),0.0,1.0),3.0);
	float pixel = min(0.15,length(fwidth(v))*0.6);
	vec3 sky = vec3(0.018,0.038,0.079);
	if (length(home)>0.5) {
		sky = body_reflection(v,sky,length(home)<length(moon) ? moon : home,length(home)<length(moon),pixel);
		sky = body_reflection(v,sky,length(home)<length(moon) ? home : moon,length(home)>=length(moon),pixel);
	} else {
		// In the assembly hall, reflect the overhead strip lighting.
		sky += vec3(0.18,0.23,0.29)*smoothstep(0.28,0.6,v.y);
		sky += vec3(0.28)*exp(-45.0*abs(v.y+pane.x*0.16-0.32));
	}
	float spec = max(0.0,dot(v,sunlight));
	vec3 reflection = sky*vec3(0.52,0.73,0.91)*(0.50+fresnel*0.48);
	vec3 depth = vec3(0.009,0.025,0.040)*(0.78+pane.y);
	float seal = 1.0-smoothstep(0.136,0.184,abs(pane.y));
	vec3 colour = (depth+reflection)*(0.70+0.30*seal)+fresnel*vec3(0.06,0.091,0.12);
	ALBEDO = colour+vec3(1.0,0.95,0.84)*daylight*(1.9*pow(spec,1450.0)+0.085*pow(spec,48.0));
}

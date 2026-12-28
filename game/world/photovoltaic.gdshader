// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec2 cells = vec2(8.0,12.0);
uniform vec2 span = vec2(1.0,1.0);
varying vec2 tile;

void vertex() {
	tile = (VERTEX.xy/span+0.5)*cells;
}

float rib(float p,float width) {
	float delta = max(0.001,fwidth(p));
	return (1.0-smoothstep(width-delta*0.5,width+delta*0.5,abs(fract(p+0.5)-0.5)))
		*(1.0-smoothstep(0.45,0.87,delta));
}

void fragment() {
	vec2 f = abs(fract(tile)-0.5);
	float variation = fract(sin(dot(floor(tile),vec2(3.47,11.98)))*43.18);
	float cover = clamp(max(rib(tile.x,0.018),rib(tile.y,0.024)),0.0,1.0);
	float trace = 0.19*rib(tile.x*4.0,0.03) + 0.58*rib(tile.y/4.0,0.012);
	float bevel = smoothstep(0.87,0.92+fwidth(f.x),f.x+f.y);
	float fresnel = 1.0-max(0.0,dot(NORMAL,VIEW));
	vec3 silicon = mix(vec3(0.013,0.043,0.16),vec3(0.08,0.15,0.34),variation*0.46+fresnel*0.54);
	silicon += vec3(0.038,0.0,0.068)*sin(tile.y*0.47+fresnel*3.5);
	float metal = clamp(cover*0.8+trace+bevel*0.55,0.0,1.0);
	ALBEDO = mix(silicon,vec3(0.41,0.45,0.52),metal);
	ROUGHNESS = 0.26+metal*0.17+variation*0.04;
	METALLIC = 0.44 + 0.26*metal;
	SPECULAR = 0.78;
	CLEARCOAT = 0.35;
	CLEARCOAT_ROUGHNESS = 0.17;
	EMISSION = silicon * 0.15;
}

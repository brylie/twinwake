// SPDX-License-Identifier: Apache-2.0
shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Keep the chart legible even on the night side. Both globes use the
// flight renderer's geography. Only the survey instrument resolves reefs.
#include "res://game/world/weather.gdshaderinc"
#include "res://game/world/terrain.gdshaderinc"
#include "res://game/world/craters.gdshaderinc"
uniform bool lunar = false;
uniform float span = 1.055;
uniform vec4 map_window = vec4(0.0,0.0,1.0,1.0);

vec3 chart_land(vec3 n, float level) {
	Terrain t = terrain_at(n,0.008);
	vec3 sea = mix(vec3(0.048,0.176,0.308),vec3(0.064,0.307,0.455),1.0-smoothstep(0.08,0.29,t.depth));
	sea = mix(sea,vec3(0.093,0.5,0.587),0.84*t.shelf);
	vec3 lowland = mix(vec3(0.29,0.475,0.345),vec3(0.122,0.33,0.267),t.forest);
	lowland = mix(lowland,vec3(0.65,0.518,0.309),0.78*t.dry);
	vec3 land = mix(lowland,vec3(0.50,0.483,0.369),smoothstep(0.06,0.75,t.peaks));
	land = mix(land,vec3(0.778,0.854,0.83),t.frost);
	float slope = clamp((dFdx(t.elevation)+dFdy(t.elevation))*130.0,-0.25,0.25);
	vec3 ground = mix(sea,land*(0.90+0.21*t.ridgelet+slope),t.land);
	ground = mix(ground,vec3(0.72,0.827,0.871),smoothstep(0.90,0.95,abs(n.z)+0.114*t.detail));
	vec3 high = normalize(n+vec3(0.0,0.0,0.02));
	float cover = column_water(high,storm_axis(high),0.65,epoch);
	ground = mix(ground,vec3(0.737,0.851,0.935),smoothstep(0.49,0.776,cover)*0.45);
	ground += vec3(0.07,0.13,0.2)*pow(1.0-level,2.4);
	return ground;
}

vec3 chart_rock(vec3 n) {
	vec2 uv = vec2(atan(n.y,n.x),asin(clamp(n.z,-1.0,1.0)))/TAU;
	float basin = fbm(n*4.1+12.0);
	float rock = fbm(n*25.0);
	vec2 a = craters(uv,13.0,4.1);
	vec2 b = craters(uv,41.0,2.2);
	vec3 ground = mix(vec3(0.277,0.256,0.321),vec3(0.749,0.677,0.591),smoothstep(0.38,0.54,basin+rock*0.09));
	float h = 0.008*basin+0.0033*rock+0.0065*a.x+0.0026*b.x;
	return ground*(0.81+0.34*rock+clamp(115.0*(dFdx(h)+dFdy(h)),-0.28,0.21))+a.y+0.76*b.y;
}

void fragment() {
	vec2 xy = (map_window.xy+UV*map_window.zw-0.5)*vec2(2.0,-2.0)*span;
	float r = length(xy);
	float edge = sqrt(max(0.0,1.0-r*r));
	vec3 n = normalize(to_space*vec3(xy,edge));
	float light = dot(n,sunlight);
	vec3 ground = lunar ? chart_rock(n) : chart_land(n,edge);
	vec3 sun = vec3(0.986,0.977,0.978)*sqrt(max(0.0,light));
	vec3 night = vec3(0.29,0.373,0.457);
	vec3 color = ground*(night+sun*0.69)+vec3(0.016,0.034,0.055);
	// A subtle graticule shows the projected pole when the chart is tilted.
	vec2 grid = vec2(atan(n.y,n.x),asin(clamp(n.z,-1.0,1.0)))*vec2(6.0,6.0)/PI;
	vec2 line = abs(fract(grid+0.5)-0.5)/max(fwidth(grid),vec2(0.001));
	color += (1.0-smoothstep(0.0,0.88,min(line.x,line.y)))*0.062*smoothstep(0.0,0.34,edge);
	float rim = smoothstep(0.90,1.0,r);
	color = mix(color,vec3(0.321,0.708,0.935),rim*(lunar ? 0.04 : 0.35));
	float limb = max(0.00001,fwidth(r));
	float air = smoothstep(1.0-limb,1.0+limb,r);
	float alpha = 1.0-air;
	if (!lunar) {
		color = mix(color,vec3(0.286,0.702,0.943),air);
		alpha += air*0.37*(1.0-smoothstep(1.0,span,r));
	}
	COLOR = vec4(color,alpha);
}

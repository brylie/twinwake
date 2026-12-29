// SPDX-License-Identifier: Apache-2.0
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D relief_map : filter_nearest, repeat_enable;
uniform sampler2D charted : filter_nearest, repeat_enable;
uniform vec2 pixel_span;
uniform vec2 origin;
uniform float interval;
uniform vec3 footprint;
uniform float sweep;
uniform bool ready;
uniform vec3 palette[13];

float tick(float distance_px, float stroke) {
	return 1.0 - smoothstep(stroke * 0.4, stroke * 1.35, abs(distance_px));
}

vec3 paint(vec2 p) {
	vec3 data = texture(relief_map, p).rgb;
	int region = clamp(int(round(data.r * (255.0 / 16.0))),0,12);
	vec3 dye = palette[region];
	float level = data.g * data.g;
	float lines = abs(fract(level * 24.0 + 0.5) - 0.5);
	float contour = (1.0 - smoothstep(0.01,0.075,lines)) * 0.086;
	if (region < 3) {
		dye = mix(mix(vec3(0.10,0.77,0.75), vec3(0.035,0.36,0.58), smoothstep(0.01,0.13,level)),
			vec3(0.018,0.094,0.225),smoothstep(0.10,0.42,level));
	} else if (region != 3 && region != 12) {
		dye = mix(dye, vec3(0.95,0.91,0.77),0.50*smoothstep(0.08,0.80,level));
	}
	return dye * (0.50+data.b*0.91-contour);
}

void fragment() {
	vec2 p = origin + (UV-vec2(0.5))*pixel_span;
	bool valid = p.y >= 0.0 && p.y < 1.0;
	vec2 step_px = max(fwidth(p),vec2(0.000001));
	vec2 angular = (p - vec2(0.5)) * vec2(TAU,-PI);
	float hatch = fract((FRAGCOORD.x + FRAGCOORD.y) / 11.0);
	vec3 color = vec3(0.040,0.087,0.145) + vec3(0.014,0.019,0.026) * (1.0-smoothstep(0.0,0.18,hatch));
	float shown = ready && valid ? texture(charted,p).r : 0.0;
	if (shown > 0.1) {
		color = paint(p);
		// Four taps when zoomed out keep thin reefs and headlands legible.
		if (step_px.x > 0.00032) {
			vec2 d = step_px * 0.23;
			color = 0.25 * (paint(p+d) + paint(p-d) + paint(p+vec2(d.x,-d.y)) + paint(p-vec2(d.x,-d.y)));
		}
	}
	vec2 grid = angular / interval;
	vec2 line = abs(fract(grid + 0.5) - 0.5) / max(fwidth(grid),vec2(0.0001));
	vec2 detail = abs(fract(grid*3.0+0.5)-0.5) / max(fwidth(grid)*3.0,vec2(0.0001));
	float major = tick(min(line.x,line.y),0.8);
	float minor = tick(min(detail.x,detail.y),0.58);
	float crosshair = tick(max(line.x,line.y),3.7) * major;
	color += vec3(0.43,0.65,0.77) * (major*0.15 + minor*0.055 + crosshair*0.29);
	color += vec3(0.18,0.33,0.40) * tick(angular.y / (step_px.y*PI),0.86);
	if (footprint.z > 0.0) {
		float offset = acos(clamp(sin(angular.y)*sin(footprint.y)
			+ cos(angular.y)*cos(footprint.y)*cos(angular.x-footprint.x), -1.0,1.0));
		float distance_px = (offset - footprint.z) / (step_px.x * TAU);
		float ring = tick(distance_px,1.65);
		float ping = tick((offset - footprint.z*sweep)/(step_px.x*TAU),2.6)*(1.0-sweep);
		color += vec3(0.17,0.60,0.48)*(0.12*(1.0-step(0.0,distance_px))+ring+ping);
	}
	COLOR = vec4(valid ? color : vec3(0.018,0.043,0.084),1.0);
}

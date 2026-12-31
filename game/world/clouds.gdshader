// SPDX-License-Identifier: Apache-2.0
shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://game/world/weather.gdshaderinc"
uniform mat3 view;
uniform vec2 lens;
uniform bool storms = true;

float lightning(vec3 p, vec3 axis) {
	vec3 d = p - axis;
	if (!storms || dot(d,d) > 0.038) { return 0.0; }
	float interval = epoch * 0.31 + dot(axis,vec3(3.0,13.4,6.1));
	float cycle = floor(interval);
	float phase = fract(interval);
	float pulse = smoothstep(0.04,0.079,phase) * (1.0 - smoothstep(0.079,0.182,phase));
	if (pulse < 0.001) { return 0.0; }
	float bearing = TAU * hash(vec3(floor(axis.z*105.0), 6.21, cycle));
	vec3 east = normalize(cross(vec3(0,0,1), axis));
	vec3 cell = east*cos(bearing) + cross(axis,east)*sin(bearing);
	vec3 arc = d - 0.069*cell - axis*0.018;
	float corona = exp(-dot(arc,arc)*1280.0);
	float core = exp(-dot(arc,arc)*8550.0);
	return pulse*(1.42*corona + 1.21*core);
}

vec4 clouds(vec3 ray, vec3 center, vec2 pixel, float pixel_angle) {
	float projected = dot(ray, center);
	float c2 = dot(center,center);
	float q = projected * projected - c2;
	float chord2 = q + 1.035 * 1.035;
	if (chord2 < 0.0) { return vec4(0.0); }
	float depth = sqrt(chord2);
	float first = max(0.0, projected - depth);
	float last = projected + depth;
	if (projected > 0.0 && q >= -1.0) { last = min(last, projected - sqrt(q + 1.0)); }
	// Trim the empty region below the condensation level, including views
	// from the pad and flights through a cloud deck.
	float clear2 = q + 1.004 * 1.004;
	if (clear2 > 0.0) {
		float low = sqrt(clear2);
		if (c2 < 1.004*1.004) {
			first = max(first, projected + low);
		} else if (projected > 0.0 && q >= -1.0) {
			last = min(last,projected - low);
		}
	}
	float path = last - first;
	if (path < 0.00001) { return vec4(0.0); }
	vec3 origin = to_space * -center;
	vec3 dir = to_space * ray;
	vec3 sun = to_space * sunlight;
	vec3 ref = normalize(origin + dir * (first + path*0.5));
	vec3 axis = storm_axis(ref);
	float elevation = dot(ref,sun);
	float daylight = smoothstep(-0.15,0.20,elevation);
	float rim = exp(-12.0 * abs(elevation));
	float forward = pow(max(0.0,dot(dir,sun)),10.0);
	vec3 scattered = vec3(0.0);
	float transmittance = 1.0;
	// A fractional last step keeps all preceding samples continuous as
	// the view turns. Within a deck, spend more steps on nearby wisps
	// than on distant air. Vary a small offset along the ray as well as
	// across it to keep neighbouring pixels from forming a visible grid.
	float steps = clamp(21.0 + path*193.0,22.0,96.0);
	float near_bias = 0.73*(1.0-smoothstep(0.0,0.091,first))*smoothstep(0.036,0.16,path);
	float jitter = hash(vec3(floor(pixel),19.7));
	float start = first;
	for (int i = 0; i < 96; i++) {
		if (float(i) >= steps || transmittance < 0.022) { break; }
		float fraction = min(1.0,(float(i)+1.0)/steps);
		float end = first + path*fraction*(1.0-near_bias*(1.0-fraction));
		float step_length = end - start;
		float offset = 0.41 + 0.18*fract(jitter + float(i)*0.618034);
		float depth_at = start + step_length*offset;
		vec3 pos = origin + dir * depth_at;
		start = end;
		// Detail smaller than the angular footprint would twinkle when
		// seen from deep space. Up close, retain eddies on cloud edges.
		float footprint = depth_at * pixel_angle;
		float density = cloud_sample(pos,axis,max(footprint,0.71*step_length));
		if (density > 0.012) {
			float h = clamp((length(pos)-1.004)/0.031,0.0,1.0);
			// A tower can see the star before the water underneath. Sample
			// its own angular horizon rather than a single day/night mask.
			float local_elevation = dot(pos,sun);
			float horizon = local_elevation + sqrt(max(0.0,dot(pos,pos) - 1.0));
			float local_day = smoothstep(-0.12,0.25,local_elevation);
			float direct_day = smoothstep(-0.026,0.13,horizon);
			float warm_rim = exp(-7.3 * abs(local_elevation + 0.073));
			vec3 warm = mix(vec3(1.02,0.995,0.985),vec3(1.51,0.49,0.15),warm_rim);
			float occlusion = vapor_density(pos + sun * 0.0031,axis);
			occlusion += 0.62 * vapor_density(pos + sun * 0.0092,axis);
			float lit = exp(-2.44 * occlusion) * (0.61+0.48*h);
			vec3 indirect = mix(vec3(0.033,0.051,0.102), vec3(0.32,0.445,0.61),local_day) * (0.79+0.35*h);
			vec3 direct = (0.78 + 0.34*forward) * warm * lit * direct_day;
			direct += vec3(1.0,0.54,0.18) * 0.39 * warm_rim * h * (0.4+forward);
			vec3 flash = vec3(0.59,0.72,1.0) * lightning(pos,axis) * (1.0 - 0.79*local_day);
			float extinction = 1.0 - exp(-step_length * 182.0 * density);
			scattered += transmittance * extinction * (indirect + direct + flash);
			transmittance *= 1.0 - extinction;
		}
	}
	float haze = smoothstep(0.015,0.46,first) * (0.50 + 0.28 * daylight);
	vec3 limb = mix(vec3(0.018,0.046,0.124),vec3(0.38,0.70,0.96),daylight);
	limb += vec3(0.97,0.39,0.13)*rim;
	float shine = exp(-12.0 * length(dir-sun)) * smoothstep(-0.35,0.025,elevation);
	vec3 flare = vec3(1.0,0.51,0.19) * shine * (1.0-transmittance);
	vec3 rgb = flare + mix(scattered, limb * (1.0-transmittance), haze * 0.68);
	// The color buffer is eight-bit. Reserve headroom for sunlit vapor
	// and blue-white flashes before filtering at full resolution.
	return vec4(min(vec3(1.0), rgb * 0.65), 1.0 - transmittance);
}


void fragment() {
	vec3 d = normalize(view * vec3((UV - vec2(0.5)) * lens, -1.0));
	COLOR = clouds(d, home, FRAGCOORD.xy, abs(lens.y) * SCREEN_PIXEL_SIZE.y);
}

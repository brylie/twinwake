// SPDX-License-Identifier: Apache-2.0
shader_type sky;

// Eye-relative, radius-scaled spheres keep the near ground and distant moon
// precise even though the foreground meshes are built in single metres.
#include "res://game/world/weather.gdshaderinc"
uniform vec3 moon;
uniform float atmosphere;
uniform sampler2D weather_map : filter_linear, repeat_disable;
uniform float sun_radius = 0.015;
#include "res://game/world/terrain.gdshaderinc"

float stars(vec3 p, float threshold) {
	float n = hash(floor(p));
	return smoothstep(threshold, 1.0, n) * (1.0 - smoothstep(0.09, 0.51, length(fract(p) - 0.5)));
}

vec3 cosmos(vec3 dir, float angle) {
	float ribbon = abs(dot(dir, normalize(vec3(0.53, -0.62, 0.45))));
	float dust = fbm(dir * 5.2);
	float vein = noise_at(dir * 35.0);
	float belt = exp(-7.3 * ribbon) * smoothstep(0.17, 0.79, dust + 0.17 * vein);
	float pin = stars(dir * 273.0, 0.992) + 0.52 * stars(dir * 473.0, 0.988 - belt * 0.05);
	vec3 sky = vec3(0.004, 0.009, 0.027) + vec3(0.022, 0.037, 0.09) * dust * dust;
	sky += mix(vec3(0.08,0.12,0.23), vec3(0.26,0.13,0.16), vein) * belt;
	sky += mix(vec3(0.68,0.83,1.0), vec3(1.0,0.84,0.67), dust) * pin * 1.8;
	float core = 1.0 - smoothstep(sun_radius - 0.0007, sun_radius + 0.0007, angle);
	float glow = 0.46 * exp(-angle * 8.0) + 1.9 * exp(-angle * 38.0);
	return sky + vec3(1.0,0.69,0.37) * glow + vec3(1.0,0.99,0.87) * core * 3.2;
}

vec3 air_sky(vec3 d, vec3 night, float angle) {
	float day = smoothstep(-0.24, 0.15, sunlight.y);
	float twilight = 1.0 - smoothstep(0.02, 0.35, abs(sunlight.y));
	float up = smoothstep(-0.10, 0.71, d.y);
	vec3 horizon = mix(vec3(0.032,0.055,0.12), vec3(0.76,0.88,0.97), day);
	horizon = mix(horizon, vec3(1.0,0.42,0.18), twilight * (0.25 + 0.74 * exp(-angle * 1.6)));
	vec3 zenith = mix(vec3(0.013,0.026,0.092), vec3(0.055,0.34,0.72), day);
	vec3 sky = mix(horizon, zenith, pow(up, 0.53));
	sky += vec3(1.0,0.71,0.37) * exp(-angle * 4.0) * 0.36;
	float extinction = clamp(atmosphere * (0.83 + 0.45 * (1.0 - up)), 0.0, 1.0);
	return mix(night, sky + night * (1.0 - smoothstep(0.02, 0.23, angle)), extinction);
}

// Derivatives of the displaced surface provide consistent slopes and rim
// shadows at any camera roll without a latitude-dependent tangent basis.
vec3 relief_normal(vec3 n, float relief) {
	vec3 q = n * (1.0 + relief);
	vec3 v = cross(dFdx(q), dFdy(q));
	float magnitude = length(v);
	vec3 slope = v / max(magnitude, 1.0e-15);
	slope *= sign(dot(slope, n));
	return normalize(mix(n, slope, 0.84 * smoothstep(1.0e-13, 1.0e-10, magnitude)));
}

#include "res://game/world/craters.gdshaderinc"

vec3 oru(vec3 n, vec3 sun, float edge) {
	vec2 uv = vec2(atan(n.y, n.x) / TAU, asin(clamp(n.z,-1.0,1.0)) / TAU);
	float basin = fbm(n * 4.1 + 12.0);
	float rock = fbm(n * 25.0);
	float grain = noise_at(n * 342.0);
	vec2 a = craters(uv, 13.0, 4.1);
	vec2 b = craters(uv, 41.0, 2.2);
	vec2 c = craters(uv, 116.0, 5.4);
	float h = 0.008 * basin + 0.0033 * rock + 0.00047 * grain + dot(vec3(a.x,b.x,c.x), vec3(0.0065,0.0026,0.00067));
	vec3 normal = relief_normal(n, h);
	float light = max(0.0, dot(normal,sun));
	float shadow = smoothstep(-0.09,0.09,dot(n,sun));
	vec3 mare = mix(vec3(0.21,0.19,0.26), vec3(0.43,0.39,0.45), rock);
	vec3 upland = mix(vec3(0.47,0.45,0.51), vec3(0.91,0.82,0.71), rock);
	vec3 ground = mix(mare, upland, smoothstep(0.38,0.54,basin + rock * 0.09));
	ground += vec3(0.95,0.88,0.76) * (a.y + b.y * 0.76 + c.y * 0.47 + (grain - 0.5) * 0.11);
	vec3 planet_dir = normalize(to_space * (home * 100.0 - moon * 14.0));
	float bounce = max(0.0,dot(planet_dir,normal)) * (0.5+0.5*dot(-planet_dir,sun));
	vec3 penumbra = vec3(0.134,0.146,0.214) + bounce * vec3(0.16,0.24,0.36);
	return ground * (penumbra + shadow * (0.10 + 0.95 * pow(light,0.7))) + vec3(0.05,0.05,0.09) * pow(1.0-edge,5.0);
}

float cloud_shadow(vec3 n, vec3 sun) {
	float solar_alt = dot(n,sun);
	if (solar_alt < -0.03) { return 1.0; }
	vec3 axis = storm_axis(n);
	vec3 step_up = sun / max(0.19,solar_alt);
	float density = 0.7 * vapor_density(n + step_up * 0.007,axis);
	density += 0.81 * vapor_density(n + step_up * 0.016,axis);
	density += 0.42 * vapor_density(n + step_up * 0.024,axis);
	return 0.40 + 0.60 * exp(-2.2 * density);
}

// A 2x2 screen derivative of the full height field flashes as the ridges
// move between pixel quads. Evaluate the broad folds on the planet itself.
// The small-scale colour variation in the ground never displaces a normal.
float ridge_height(vec3 p, float detail, float fine, float mountains) {
	vec3 strata = SPIN * p * 28.0 + (detail-0.5)*vec3(3.2,1.4,-2.7);
	vec2 fold = density_noise(strata);
	float spur = density_noise(SPIN * strata * 3.1 + fold.y*1.6).x;
	float ridge = 1.0 - abs(2.0*fold.x - 1.0);
	float ridgelet = 1.0 - abs(2.0*spur - 1.0);
	float crest = 0.0098 * ridge * (0.66*ridge + 0.34*mix(0.5,ridgelet,fine));
	vec2 rolling = density_noise(SPIN * strata * 5.2 + 0.73*fold.x);
	float hill = 0.00115 * rolling.x + 0.00072 * fine * density_noise(SPIN * p.yzx * 274.0 + 1.42*rolling.y).y;
	return mountains*crest + (0.45 + 0.88*mountains)*hill;
}

vec3 ardin_normal(vec3 n, Terrain field, float footprint) {
	float weight = field.land * (1.0-smoothstep(0.001,0.0045,footprint));
	if (weight < 0.001) { return n; }
	// A symmetric sample radius in body units follows the pixel footprint
	// at grazing angles. It stays fixed as the camera rolls or zooms in.
	vec3 east = normalize(cross(abs(n.z)<0.98 ? vec3(0,0,1) : vec3(0,1,0),n));
	vec3 north = cross(n,east);
	float step_size = max(0.00145,1.6*footprint);
	float fine = 1.0-smoothstep(0.0004,0.0024,footprint);
	float dx = ridge_height(n+east*step_size,field.detail,fine,field.mountains) - ridge_height(n-east*step_size,field.detail,fine,field.mountains);
	float dy = ridge_height(n+north*step_size,field.detail,fine,field.mountains) - ridge_height(n-north*step_size,field.detail,fine,field.mountains);
	return normalize(n - (dx*east + dy*north) * (0.43*weight/step_size));
}

vec3 ardin(vec3 n, vec3 sun, vec3 d, float edge, float footprint) {
	Terrain field = terrain_at(n, footprint);
	vec3 normal = ardin_normal(n, field, footprint);
	float day = smoothstep(-0.14,0.10,dot(n,sun));
	float diffuse = max(0.0, dot(normal,sun));
	vec3 water = mix(vec3(0.006,0.021,0.115),vec3(0.015,0.30,0.58),exp(-field.depth*6.4));
	water = mix(water, vec3(0.02,0.65,0.68), field.shelf*field.shelf);
	water = mix(water,vec3(0.43,0.91,0.72), field.reef);
	water += vec3(0.006,0.094,0.12) * (field.shoals.x-0.5) * field.shelf * field.terrain_detail;
	water += vec3(0.03,0.095,0.07)*(field.scree.x-0.5)*field.shelf;
	water += vec3(0.26,0.22,0.14) * (1.0-smoothstep(0.0,0.006,field.depth));
	float glint = pow(max(0.0, dot(reflect(d,n), sun)), 98.0);
	water += vec3(1.0,0.81,0.59) * glint * (0.19 + 0.52 * field.fine + 0.79 * field.scree.y);
	if (footprint < 0.00072) {
		// Blend uncorrelated scales on skew slices. An axis-aligned sample
		// alone repeats visibly while looking back at the launch platform.
		vec3 oblique = SPIN*SPIN*n;
		vec2 gust = density_noise(oblique*379.0+vec3(3.43,epoch*0.021,1.53));
		vec2 wind = density_noise(SPIN*n*1933.0 + vec3(epoch*0.033,0.0,0.0)+gust.x*2.7);
		vec2 ripples = density_noise(oblique.yzx*12641.0 + vec3(0.0,epoch*0.193,0.0) + wind.x*1.74+gust.y*3.1);
		float swell = (gust.y-0.5)*0.033+(wind.x-0.5)*0.069*(1.0-smoothstep(0.20,0.92,1933.0*footprint));
		swell += (ripples.x-0.5)*(0.078+0.099*gust.x)*(1.0-smoothstep(0.20,0.92,12641.0*footprint));
		water += vec3(0.31,0.84,0.96)*swell*(1.0-smoothstep(0.00019,0.00072,footprint));
	}
	vec3 terrain = mix(vec3(0.065,0.28,0.20), vec3(0.42,0.57,0.29), smoothstep(0.26,0.64,field.detail));
	vec3 desert = mix(vec3(0.72,0.37,0.19),vec3(0.96,0.76,0.44), field.detail);
	terrain = mix(terrain,vec3(0.045,0.22,0.13) + 0.10*field.fine,field.forest);
	terrain = mix(terrain,desert,field.dry);
	terrain = mix(terrain, vec3(0.14,0.39,0.25), field.wetland);
	terrain = mix(terrain,vec3(0.32,0.37,0.23),smoothstep(0.58,0.86,abs(n.z)));
	terrain = mix(vec3(0.84,0.75,0.52), terrain, smoothstep(0.0,0.009,field.height));
	terrain = mix(terrain,vec3(0.44,0.37,0.31), smoothstep(0.12,0.84,field.peaks) * 0.88);
	terrain *= 0.93+0.16*field.ridgelet - 0.26*field.mountains*(1.0 - field.ridge);
	terrain *= 0.82 + 0.22*field.fine + 0.14*field.scree.y + 0.08*(density_noise(SPIN*n*2821.0).x-0.5)*field.local;
	vec3 color = mix(water, mix(terrain,vec3(0.91,0.94,1.0),field.frost), field.land);
	color *= 1.0 - 0.4*field.land*field.mountains*min(1.0,2.4*(1.0-max(0.0,dot(n,normal))));
	color = mix(color, vec3(0.85,0.92,1.0), smoothstep(0.86,0.975,abs(n.z) + 0.13*field.detail));
	color *= vec3(0.045,0.074,0.16) + day * (0.19 + 0.93 * pow(diffuse,0.58));
	color *= cloud_shadow(n,sun);
	float limb = pow(1.0 - edge, 2.3);
	color = mix(color, vec3(0.22,0.59,0.99), (0.05 + limb * 0.79) * (0.08 + 0.92 * day));
	color += vec3(1.0,0.36,0.13) * 0.53 * exp(-abs(dot(n,sun))*13.0) * (0.20 + limb);
	return color;
}

// Sample glowing curtains above the weather. The magnetic axis is tilted
// so the two ovals sometimes reach the horizon of an equatorial orbit.
vec3 aurora(vec3 ray, vec3 center, float projected, float line2, float ground) {
	if (line2 > 1.18 || projected < -0.5) { return vec3(0.0); }
	float far_edge = sqrt(1.18-line2);
	float a = max(0.0, projected - far_edge);
	float b = min(ground, projected + far_edge);
	if (line2 < 1.088) {
		float depth = sqrt(1.088 - line2);
		if (dot(center,center) < 1.088) {
			a = max(a,projected + depth);
		} else if (projected > 0.0) {
			b = min(b,projected-depth);
		}
	}
	if (b <= a) { return vec3(0.0); }
	vec3 pos = to_space * (ray * a - center);
	vec3 d = to_space * ray;
	vec3 sun = to_space * sunlight;
	vec3 pole = normalize(vec3(0.51,0.42,0.74));
	if (dot(pos,sun) > 0.09 || abs(dot(pos,pole)) + (b-a) < 0.73) { return vec3(0.0); }
	float step_size = (b-a) / 13.0;
	pos += d * step_size * 0.5;
	vec3 color = vec3(0.0);
	for (int i = 0; i < 13; i++) {
		vec3 n = normalize(pos);
		float h = clamp((length(pos)-1.043)/0.043,0.0,1.0);
		vec2 folds = density_noise(n * 18.0 + vec3(0.0,epoch*0.004,0.0));
		float arc = abs(dot(n,pole))-0.825+0.11*(folds.x-0.5)+0.029*(folds.y-0.5);
		float sheet = exp(-91.0*abs(arc)) + 0.45*exp(-116.0*abs(arc+0.034));
		float rays = 0.24+0.76*density_noise(n*273.0 + folds.x*2.7 + epoch*0.019).y;
		float glow = smoothstep(0.0,0.16,h)*(1.0-smoothstep(0.25,1.0,h));
		vec3 tint = mix(vec3(0.058,0.98,0.6),vec3(0.62,0.19,0.87),smoothstep(0.24,0.84,h));
		color += tint * glow * rays * sheet * smoothstep(0.09,0.37,-dot(n,sun)) * step_size * 12.0;
		pos += d*step_size;
	}
	return color;
}

vec3 body(vec3 ray, vec3 center, vec3 bg, bool lunar, vec2 uv) {
	float projected = dot(ray, center);
	vec3 to_line = ray * projected - center;
	float distance2 = dot(to_line, to_line);
	// Compute pixel coverage before branching. The derivative of the
	// projected ray stays well conditioned at the limb, where the sea
	// intersection itself can move kilometres in a single pixel.
	float footprint = length(vec2(length(dFdx(ray)),length(dFdy(ray))));
	float spread = length(vec2(dFdx(projected),dFdy(projected)));
	float aa = max(1e-7,1.35*spread*(2.0*abs(projected)+spread));
	float coverage = 1.0-smoothstep(1.0-aa,1.0+aa,distance2);
	float ground = 100000.0;
	vec3 result = bg;
	if (projected > 0.0 && distance2 <= 1.0 + aa) {
		float edge = sqrt(max(1.0 - distance2, 0.0));
		ground = max(0.0, projected - edge);
		vec3 n = normalize(to_space * (to_line - ray * edge));
		vec3 sun = to_space * sunlight;
		if (lunar) {
			result = mix(bg, oru(n, sun, edge), coverage);
		} else {
			result = ardin(n, sun, to_space * ray, edge, footprint * ground / max(sqrt(aa),edge));
		}
	}
	if (lunar) { return result; }
	// The horizon is a continuous optical path. Inside the atmosphere
	// there is air along upward rays too, including just above horizontal.
	float tangent = sqrt(distance2);
	float inner = 1.0 - smoothstep(0.93,1.0,tangent);
	float air_length = max(0.0,projected + sqrt(max(1.13*1.13 - distance2,0.0)));
	float altitude = max(0.0, tangent - 1.0);
	float optical = exp(-altitude*79.0) + 0.19*exp(-altitude*22.0);
	optical *= smoothstep(0.0,0.34,air_length) * (1.0-smoothstep(1.082,1.13,tangent));
	float lit = dot(normalize(to_line + vec3(1e-7)),sunlight);
	float sunset = exp(-abs(lit) * 11.0);
	vec3 scattering = mix(vec3(0.016,0.046,0.125), vec3(0.22,0.59,1.0), smoothstep(-0.24,0.19,lit));
	scattering += vec3(1.0,0.31,0.04) * sunset;
	vec3 halo = scattering * optical * (1.0-atmosphere) * smoothstep(-0.08,0.09,projected);
	if (ground < 99999.0) {
		float local_haze = 1.0 - exp(-ground*10.0);
		vec3 fog = air_sky(ray, scattering, length(ray-sunlight));
		result = mix(result, fog, local_haze*atmosphere*0.86);
		result = mix(result, scattering, (1.0-inner)*(1.0-atmosphere)*0.55);
		float grazing = exp(-sqrt(max(0.0,1.0-distance2))*16.0);
		result += grazing * vec3(0.97,0.31,0.11) * exp(-length(ray-sunlight)*4.5);
		// Near the tangent, surface detail disappears into the same
		// scattering as the sky just above it. Keep stars behind the limb.
		float through_air = smoothstep(0.0,0.003+0.006*atmosphere,1.0-distance2);
		result = mix(halo+air_sky(ray,vec3(0.0),length(ray-sunlight)),result,through_air);
		result = mix(bg + halo, result, coverage);
	} else {
		result += halo;
	}
	vec4 weather = textureLod(weather_map, uv, 0.0);
	// Reconstruct filtered cloud radiance and extinction together.
	float rim_blend = 1.0-smoothstep(0.0,aa*6.0,abs(1.0-distance2));
	if (weather.a > 0.0 || rim_blend > 0.0) {
		vec2 pixel = mix(0.65,0.94,rim_blend)/vec2(textureSize(weather_map,0));
		vec4 taps = textureLod(weather_map,uv + pixel,0.0) + textureLod(weather_map,uv - pixel,0.0);
		pixel.x *= -1.0;
		taps += textureLod(weather_map,uv + pixel,0.0) + textureLod(weather_map,uv - pixel,0.0);
		weather = mix(weather,taps*0.25,mix(0.44,0.77,rim_blend));
	}
	vec3 curtains = aurora(ray, center, projected, distance2, ground);
	float rise = exp(-abs(1.0-tangent) * 100.0 - 8.0 * length(ray-sunlight));
	vec3 haze = vec3(0.88,0.34,0.083) * rise * smoothstep(0.05,0.3,projected);
	return result * (1.0 - weather.a) + weather.rgb * (1.0/0.65) + curtains * (1.0 - weather.a*atmosphere) + haze;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float angle = length(d - sunlight);
	vec3 bg = air_sky(d, cosmos(to_space * d, angle), angle);
	vec2 pixel = SCREEN_UV;
	if (AT_CUBEMAP_PASS) {
		// Low-frequency planetary reflection for the rough metal hull.
		// The cloud buffer belongs to the pilot's lens, so sample the
		// world-space weather field directly on the six cube faces.
		float ahead = dot(home,d);
		vec3 miss = home-d*ahead;
		float r2 = dot(miss, miss);
		if (ahead > 0.0 && r2 < 1.06) {
			vec3 n = normalize(to_space*(-miss-d*sqrt(max(0.0,1.0-r2))));
			float light = smoothstep(-0.15,0.35,dot(n,to_space*sunlight));
			float cloud = smoothstep(0.32,0.74,column_water(n,storm_axis(n),0.38,epoch));
			vec3 earth = mix(vec3(0.08,0.31,0.56),vec3(0.79,0.86,0.96),cloud);
			bg = mix(bg,earth*(0.13+0.87*light),1.0-smoothstep(0.98,1.06,r2));
		}
	} else {
		if (length(home) * 100.0 < length(moon) * 14.0) {
			bg = body(d, moon, bg, true, pixel);
			bg = body(d, home, bg, false, pixel);
		} else {
			bg = body(d, home, bg, false, pixel);
			bg = body(d, moon, bg, true, pixel);
		}
		// A fixed sub-code-value offset breaks up 8-bit sky contours
		// without crawling as the ship translates or turns.
		vec2 sample_pixel = floor(pixel*vec2(textureSize(weather_map,0))*2.0);
		bg += (hash(vec3(sample_pixel,0.732))-0.5)/255.0;
	}
	COLOR = bg;
}

// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 pigment : source_color;
uniform float metal;
uniform float rough;
uniform int pattern;
uniform float temperature;
uniform float charred;
uniform vec2 extent;
uniform sampler3D grain_map : filter_linear, repeat_enable;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

float line_aa(float d, float half_width, float aa) {
	return 1.0-smoothstep(half_width-aa,half_width+aa,abs(d));
}

float cell_noise(vec2 id) {
	vec3 p = fract(id.xyx * vec3(0.1031,0.1030,0.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

vec2 grain(vec3 p) {
	return textureLod(grain_map,p/64.0,0.0).rg - 0.5;
}

void fragment() {
	vec3 p = local_point;
	vec2 metric = UV*extent;
	vec2 aa = max(fwidth(metric)*0.68,vec2(0.00015));
	float width = max(aa.x,aa.y);
	vec2 cloud = grain(p*9.5+3.1);
	vec2 grainy = grain(p*124.0)* (1.0-smoothstep(0.003,0.023,width));
	vec2 brush = grain(vec3(p.x*7.0,p.y*493.0,p.z*7.0))*(1.0-smoothstep(0.002,0.011,width));
	vec3 dye = pigment.rgb;
	float nickel = metal;
	float polish = rough;
	float occlusion = 1.0;
	vec2 micro = grainy*0.027 + vec2(0,brush.x)*0.092*metal;
	float stain = 0.065*cloud.x + 0.035*grainy.x + 0.105*brush.y*metal;
	if (pattern == 1 || pattern == 2 || pattern == 5 || pattern == 6) {
		// Formed panels, recessed joints and paired fastener rows. Filter
		// the smallest features instead of letting them sparkle at distance.
		vec2 repeat_count = vec2(pattern == 6 ? 34.0 : (pattern == 5 ? 21.0 : 10.0),
			max(1.0,round(extent.y/(pattern == 6 ? 0.113 : (pattern == 5 ? 0.197 : 0.68)))));
		vec2 cell = UV*repeat_count;
		vec2 unit = extent/repeat_count;
		vec2 seam = (fract(cell+0.5)-0.5)*unit;
		vec2 gap = abs(seam);
		float joint = max(line_aa(gap.x,0.00155,aa.x),line_aa(gap.y,0.00185,aa.y));
		joint *= 1.0-smoothstep(0.009,0.062,width);
		vec2 lip = sign(seam)*(1.0-smoothstep(vec2(0.001),vec2(0.007)+aa,gap));
		micro += lip * 0.20 * (1.0-smoothstep(0.004,0.029,width));
		stain += (cell_noise(floor(cell))-0.5) * (pattern == 5 ? 0.28 : 0.067);
		occlusion *= 1.0 - 0.60*joint;
		polish += 0.23*joint;
		if (pattern == 1 || pattern == 2) {
			vec2 bolt = vec2(gap.x-0.017,(fract(metric.y/0.061)-0.5)*0.061);
			float pin = line_aa(length(bolt),0.0039,width)*(1.0-smoothstep(0.005,0.019,width));
			occlusion *= 1.0-0.61*pin;
			micro += pin*bolt*30.0;
			float grime = 1.0-smoothstep(0.0,0.041,min(gap.x,gap.y));
			stain -= (0.079 + cloud.y*0.091 + grainy.y*0.083)*grime;
			if (pattern == 2) {
				float track = abs(fract(UV.x*4.0+0.5)-0.5);
				float datum = 1.0-smoothstep(0.19,0.20,track);
				float chevron = step(0.5,fract(UV.x*8.0+0.5));
				float rim = 1.0-smoothstep(0.056,0.061,abs(UV.y-0.114));
				dye = mix(dye,vec3(0.043,0.065,0.085),rim*(0.62*datum+0.38*chevron));
				float redline = line_aa(metric.y-extent.y*0.84,0.014,aa.y);
				dye = mix(dye,vec3(0.65,0.17,0.064),redline);
			}
		}
		if (pattern == 5) {
			micro += (grain(p*58.0)+0.58*grain(p*141.0))*0.73;
			stain += 0.24*cloud.y;
		}
	}
	if (pattern == 3) {
		// Milled cooling channels, dark lip and a heat-tempered throat.
		float bands = sin(UV.x*TAU*108.0)*(1.0-smoothstep(0.008,0.039,aa.x));
		micro.x += 0.10*bands;
		stain += 0.074*bands;
		float blue = exp(-pow(abs(UV.y-0.76+cloud.x*0.028)*10.0,2.0));
		dye *= mix(vec3(1.0,0.89,0.74),vec3(0.55,0.66,1.04),blue);
		occlusion *= 0.65+0.35*smoothstep(0.0,0.40,UV.y);
	}
	if (pattern == 4) {
		float r = length(p.xz);
		float weld = line_aa(fract(r/0.142)-0.5,0.019,max(0.002,fwidth(r)/0.142));
		stain += 0.075*cloud.y - 0.15*weld;
		micro.y += sin(r*185.0)*0.07;
	}
	ALBEDO = max(vec3(0.001),dye*(1.0+stain)*occlusion);
	ROUGHNESS = clamp(polish+0.092*cloud.y+0.055*brush.x+0.062*grainy.y,0.11,0.95);
	METALLIC = nickel;
	AO = occlusion;
	NORMAL = normalize(NORMAL+TANGENT*micro.x+BINORMAL*micro.y);
	// Broad, subdued studio bounce for polished parts in the unlit bay.
	vec3 ref = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL),0.0)).xyz);
	float ribbon = exp(-abs(ref.y+0.18)*7.0) + 0.26*max(0.0,-ref.y);
	EMISSION = dye*nickel*vec3(0.19,0.235,0.31)*(0.12 + ribbon)*occlusion;
	if (pattern == 6) {
		ALBEDO *= 1.0-charred*0.68;
		EMISSION += temperature*vec3(1.0,0.24,0.041)*(0.72+0.55*cloud.x+0.29*grainy.x)*(1.36-occlusion*0.47);
	}
}

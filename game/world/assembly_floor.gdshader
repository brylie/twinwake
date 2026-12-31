// SPDX-License-Identifier: Apache-2.0
shader_type spatial;
render_mode unshaded;

// The grid is a single continuous plane. Resolve fine graduations only
// where a screen pixel is narrower than a division.
varying vec2 point;
uniform vec2 axle = vec2(0.90, 1.04);
uniform bool fitted = false;
uniform bool turntable = true;
uniform vec4 backdrop : source_color;

void vertex() {
	point = VERTEX.xz;
}

float grid(vec2 p) {
	vec2 width = max(fwidth(p),vec2(0.0001));
	vec2 line = abs(fract(p+0.5)-0.5)/width;
	vec2 weight = (1.0-smoothstep(vec2(0.12),vec2(0.90),line))*(1.0-smoothstep(vec2(0.12),vec2(0.5),width));
	return max(weight.x,weight.y);
}

float circle(float d, float r) {
	float px = max(fwidth(d)*0.7,0.0002);
	return 1.0-smoothstep(r-px,r+px,d);
}

void fragment() {
	vec2 p = point;
	float d = length(p);
	float fade = 1.0-smoothstep(2.0,6.2,d);
	vec3 base = backdrop.rgb + vec3(0.004,0.015,0.026)*fade;
	vec2 marks = turntable ? p : 2.0*p;
	float minor = grid(turntable ? 4.0*p : 10.0*p);
	base += (minor*0.065+grid(marks)*0.095)*fade*vec3(0.24,0.63,1.0);
	vec3 deck = mix(vec3(0.018,0.050,0.078),vec3(0.033,0.078,0.118),smoothstep(-2.2,2.2,p.y-p.x*0.25));
	deck += vec3(0.03,0.083,0.117)*(circle(d,2.25)-circle(d,2.24));
	float shade = 0.63*exp(-dot(p*p,vec2(1.34,0.84)));
	if (fitted) {
		vec2 foot = abs(p)-axle;
		shade += 0.82*exp(-dot(foot*foot,vec2(41.0,18.0)));
	}
	deck *= 1.0-min(0.93,shade);
	if (turntable) {
		base = mix(base,vec3(0.005,0.012,0.021),circle(d,2.405));
		base = mix(base,vec3(0.044,0.40,0.41),circle(d,2.365));
		base = mix(base,deck,circle(d,2.343));
	}
	ALBEDO = base;
}

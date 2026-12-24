shader_type canvas_item;
render_mode unshaded;

uniform sampler2D deity : source_color, filter_linear, repeat_disable;
uniform sampler2D grass : source_color, filter_linear, repeat_disable;
// Position and width on the 1280 x 720 stage. The original sprite is 2:1.
uniform vec3 resting_place = vec3(356.0, 121.0, 878.0);
uniform vec2 coverage = vec2(1.0);
uniform float archive_focus : hint_range(0,1) = 0.0;
uniform float pulse = 0.0;
uniform float entry : hint_range(0,1) = 0.0;
uniform bool after_sync = false;

float halo(vec2 p, vec2 center, vec2 spread) {
	vec2 d = (p - center) / spread;
	return 1.0 / (1.0 + dot(d, d));
}

// The stars belong to the projected sky. Sample in world coordinates so they
// stay behind the giant when the camera follows Xiao Yi towards the door.
float star_field(vec2 p) {
	vec2 tile = floor(p/34.0);
	vec3 v = fract(vec3(tile.xyx) * vec3(0.1031,0.11369,0.13787));
	v += dot(v,v.yzx+19.19);
	vec3 random = fract((v.xxy+v.yzz)*v.zyx);
	vec2 delta = mod(p,34.0) - (random.xy*28.0+3.0);
	float star = 1.0 - smoothstep(0.12,0.75+random.z*0.82,length(delta));
	float twinkle = 0.82+0.18*sin(1.3*TIME+random.x*43.0);
	return star * twinkle * smoothstep(0.35,1.0,random.z);
}

vec3 night_sky(vec2 p, float cloud) {
	float h = clamp(p.y/475.0,0.0,1.0);
	vec3 sky = mix(vec3(0.045,0.071,0.147),vec3(0.24,0.315,0.485),pow(h,1.35));
	sky += vec3(0.16,0.12,0.11)*smoothstep(0.56,1.0,h);
	float glow = halo(p,vec2(1178.0,383.0),vec2(366.0,170.0));
	sky += glow*vec3(0.20,0.245,0.23) + cloud*vec3(0.062,0.068,0.078);
	// A quiet, slowly changing wash of colour above the eastern ridge.
	float wave = p.y+0.39*p.x + 26.0*sin(p.x*0.014+TIME*0.15);
	float veil = exp(-abs(wave-543.0)*0.013) * smoothstep(420.0,1210.0,p.x);
	sky += veil * mix(vec3(0.117,0.058,0.156),vec3(0.06,0.22,0.23),smoothstep(750.0,1200.0,p.x));
	float visible = after_sync ? smoothstep(0.28,1.0,length((p-vec2(754.0,151.0))/vec2(166.0,71.0))) : 1.0;
	sky += vec3(0.74,0.85,1.0) * star_field(p) * visible * (1.0-smoothstep(82.0,365.0,p.y)) * (1.0-cloud*0.75);
	return sky;
}

// A narrow opening in the clouds. Light spreads as it descends towards Xiao Yi.
float shaft(vec2 p) {
	float fall = max(0.0, p.y-152.0);
	float x = (p.x-754.0+0.405*fall)/(52.0+0.175*fall);
	float main_beam = exp(-x*x*1.7);
	float fine = exp(-pow(abs(x+0.77)*6.0,2.0)) + 0.65*exp(-pow(abs(x-0.91)*8.0,2.0));
	return (main_beam+0.25*fine)*smoothstep(133.0,184.0,p.y);
}

vec3 lit_clouds(vec2 p, vec3 sky, float cloud, float opening) {
	float glow = halo(p,vec2(754.0,151.0),vec2(141.0,46.0));
	float gap = halo(p,vec2(754.0,151.0),vec2(82.0,18.0));
	float beam = shaft(p);
	sky += vec3(0.34,0.188,0.082)*glow + vec3(0.16,0.085,0.027)*beam;
	sky += vec3(0.85,0.55,0.215)*gap*(0.19+opening*0.81)*(1.0-cloud*0.67);
	sky += vec3(0.18,0.132,0.084)*cloud*glow;
	return sky;
}

void fragment() {
	vec2 uv = (UV - 0.5) * coverage + 0.5;
	vec2 p = uv * vec2(1280.0,720.0);
	vec3 art = texture(TEXTURE, uv).rgb;
	vec2 outside = (abs(uv - 0.5) - 0.5) * vec2(1280.0,720.0);
	float margin = max(outside.x,outside.y);
	if (margin > 0.0) {
		float axis = outside.x > 0.0 ? uv.y : uv.x;
		float edge = (1.0-smoothstep(0.3,1.1,abs(margin-5.0))) * sin(axis*3.14159);
		art = vec3(0.012,0.026,0.055) + vec3(0.024,0.055,0.091)*exp(-margin*0.02)
			+ edge * vec3(0.53,0.39,0.22);
	} else {
		vec2 q = (p - resting_place.xy) / (resting_place.z * vec2(1.0,0.5));
		// The original night sky and horizon remain visible after the ending.
		float hills = smoothstep(423.0,433.0,p.y)*(1.0-smoothstep(0.408,0.448,art.g));
		hills = max(hills,smoothstep(459.0,478.0,p.y));
		float cloud = smoothstep(0.0,0.14,art.g-(0.308+0.00030*p.y));
		vec3 sky = night_sky(p,cloud);
		vec3 hills_color = art*vec3(0.57,0.62,0.77);
		float land = smoothstep(485.0,511.0,p.y);
		vec3 soil = art*vec3(0.945,0.83,0.788);
		soil += vec3(0.16,0.15,0.14)*halo(p,vec2(1010.0,549.0),vec2(410.0,71.0));
		soil += vec3(0.30,0.195,0.085)*halo(p,vec2(563.0,603.0),vec2(64.0,12.0));
		if (after_sync) {
			vec2 high_uv = vec2(1.0-uv.x*0.405,min(0.59,uv.y*0.74+0.149));
			float wisp = texture(TEXTURE,high_uv).g - (0.36+0.00022*p.y);
			float layer = smoothstep(0.01,0.13,wisp)*(1.0-smoothstep(230.0,392.0,p.y));
			// Let the painted cloud contours break up the warm light.
			vec2 cloud_uv = vec2(0.946,0.548)+(p-vec2(754.0,151.0))*vec2(0.00049,0.00132);
			float opening = smoothstep(0.45,0.92,texture(TEXTURE,clamp(cloud_uv,vec2(0.0),vec2(0.999))).r);
			opening *= (1.0-smoothstep(0.964,0.999,cloud_uv.x))*(1.0-smoothstep(0.59,0.67,cloud_uv.y));
			sky = lit_clouds(p,sky,layer,opening);
			float pool = halo(p,vec2(572.0,594.0),vec2(184.0,30.0));
			soil += vec3(0.25,0.164,0.071)*pool;
			soil += vec3(0.113,0.066,0.022)*shaft(p);
		}
		art = mix(mix(sky,hills_color,hills),soil,land);
		// Long ground shadow into the lee of the machine, and a darker contact edge.
		float foot = 0.901 + (q.x-0.5) * 0.011;
		float dx = (q.x - 0.435) / 0.60;
		float dy = (q.y - foot - 0.008) / 0.055;
		float shade = 1.0 - smoothstep(0.5,1.13, dx*dx + dy*dy);
		float contact = (1.0 - smoothstep(0.455,0.5,abs(q.x-0.5))) *
			(1.0 - smoothstep(0.002,0.036,abs(q.y-foot)));
		vec3 ground = art;
		art *= 1.0 - (after_sync ? 0.43 : 0.3)*shade - 0.29*contact;

		if (q.x >= 0.0 && q.x < 1.0 && q.y >= 0.0 && q.y < 1.0) {
			vec4 steel = texture(deity, q);
			// Distance softens the black sprite outline and the reflections in the metal.
			vec3 metal = mix(steel.rgb * vec3(0.80,0.82,0.85),vec3(0.31,0.39,0.47),0.26);
			metal *= 1.0 - 0.31*smoothstep(0.77,0.92,q.y);
			vec2 direction = after_sync ? vec2(-0.003,-0.006) : vec2(0.003,-0.004);
			float rim = 1.0 - texture(deity,q+direction).a;
			float core = halo(q,vec2(0.591,0.536),vec2(0.049,0.088));
			if (after_sync) {
				metal *= vec3(0.979,1.0,1.014);
				metal += vec3(0.68,0.45,0.18)*rim*halo(p,vec2(738.0,242.0),vec2(340.0,220.0));
				metal += vec3(0.13,0.071,0.023)*shaft(p)*(0.48+steel.g);
				metal += vec3(0.16,0.111,0.043)*core;
			} else {
				metal *= vec3(0.802,0.926,1.016);
				metal += vec3(0.40,0.58,0.75)*rim*smoothstep(0.16,0.84,q.x);
				metal += vec3(0.087,0.32,0.44)*core*(1.0+0.22*pulse+0.42*archive_focus);
			}
			metal += vec3(0.02,0.73,0.94) * halo(q,vec2(0.637,0.28),vec2(0.008,0.026))
				* (0.12 + 0.06*pulse);
			if (entry > 0.0) {
				// Existing tunnel strips wake from the outer arch inwards.
				float blue = smoothstep(0.05,0.35,steel.b-steel.r);
				float arc = halo(q,vec2(0.345,0.71),vec2(0.046,0.066));
				metal += vec3(0.08,0.78,0.95)*arc*(blue+0.16)*smoothstep(0.0,0.32,entry-(q.x-0.315)*7.0);
				// A shallow ramp recedes into the dark, on the same line as the footsteps.
				float depth = (0.89-q.y)/0.067;
				float side = abs(q.x-(0.344+0.012*depth));
				float width = 0.029-0.014*depth;
				float floor_mask = (1.0-smoothstep(width-0.001,width+0.001,side))
					* step(0.0,depth)*(1.0-smoothstep(0.1,1.0,depth));
				float strip = smoothstep(width-0.003,width-0.001,side);
				metal += vec3(0.08,0.26,0.30) * floor_mask * entry * (0.45+strip);
			}
			// A slightly uneven berm hides the sprite's straight bottom edge.
			float x = floor(p.x/3.0);
			float ridge = foot - 0.012 + 0.009*sin(x*0.14) + 0.006*cos(x*0.49)
				+ 0.004*sin(x*2.4) + 0.023*(1.0-smoothstep(0.04,0.08,abs(q.x-0.344)));
			art = mix(art,metal,steel.a * (1.0-smoothstep(ridge,ridge+0.005,q.y)));
		}

		// Reuse the intro's grass in sparse clumps at the base, leaving the passage clear.
		if (q.y > 0.827 && q.y < 0.95 && q.x > -0.06 && q.x < 1.04) {
			float clump = smoothstep(0.08,0.24,abs(q.x-0.349)) *
				smoothstep(-0.06,0.06,q.x) * (1.0-smoothstep(0.96,1.04,q.x));
			float height = 0.105 + 0.034*sin(q.x*42.0) + 0.026*sin(q.x*17.0);
			float v = (q.y - foot - 0.024)/height + 1.0;
			float gust = sin(TIME*1.7 + q.x*19.0) * max(0.0,1.0-v);
			vec4 blades = texture(grass,vec2((q.x+0.06)/1.1 + 0.002*gust,v));
			art = mix(art,blades.rgb * vec3(0.70,0.76,0.79) + ground*0.18,
				clump * blades.a * (1.0-smoothstep(0.71,1.0,v)));
		}
		art += vec3(0.06,0.39,0.48)*entry*halo(q,vec2(0.345,0.886),vec2(0.037,0.018));
		art += (after_sync ? vec3(0.22,0.096,0.012) : vec3(0.052,0.091,0.119)) * halo(p,vec2(1240.0,395.0),vec2(130.0,83.0));
		if (after_sync) {
			art += vec3(0.105,0.074,0.033)*shaft(p)*(1.0-smoothstep(519.0,637.0,p.y));
		}
		float veil = (1.0-smoothstep(205.0,540.0,p.x)) * (0.19+0.4*smoothstep(120.0,395.0,p.y));
		art = mix(art,vec3(0.022,0.06,0.108),veil);
		art *= 1.0 - 0.39*smoothstep(573.0,748.0,p.y);
		art *= 1.0 - 0.53*smoothstep(625.0,699.0,p.y)*smoothstep(850.0,985.0,p.x);
	}
	COLOR = vec4(art,1.0);
}

#version 450

// Retro Perceptual CRT, last step: the tube.
// Beam spot (scanlines; the light comes from the previous pass, already through the tube gamma), phosphors and white of each TV, and the phosphor mask drawn in whole pixels of
// your screen (the "hypothetical TVs" of Retro Perceptual: 3 pixels per triad, so the mask never beats against the
// pixel grid, at any resolution). Values from the Retro Perceptual research (see README.md).

layout(push_constant) uniform Push
{
	vec4 SourceSize;
	vec4 DecodedSize;
	vec4 OriginalSize;
	vec4 OutputSize;
	uint FrameCount;
	float RP_TV;
	float RP_WIRES;
	float RP_MASK;
	float RP_PHOSPHOR;
	float RP_MASKSIZE;
	float RP_ABL;
} params;

#pragma parameter RP_TV "TV: 0 dots CT-100 | 1 slots 1084S | 2 grille Trinitron" 2.0 0.0 2.0 1.0
#pragma parameter RP_WIRES "Trinitron damper wires" 1.0 0.0 1.0 1.0
#pragma parameter RP_MASK "Phosphor mask" 1.0 0.0 1.0 1.0
#pragma parameter RP_PHOSPHOR "Phosphors: 0 TV's own | 1 CT-100 (1954) | 2 SMPTE C 9300K" 0.0 0.0 2.0 1.0
#pragma parameter RP_MASKSIZE "Mask size: 0 auto | 1 triad 3 px | 2 triad 6 px (4K)" 0.0 0.0 2.0 1.0
#pragma parameter RP_ABL "Beam current limiter (ABL)" 1.0 0.0 1.0 1.0

layout(std140, set = 0, binding = 0) uniform UBO
{
	mat4 MVP;
} global;

#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;

void main()
{
	gl_Position = global.MVP * Position;
	vTexCoord = TexCoord;
}

#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 2) uniform sampler2D Source;   // the beam current limiter's mean light (1 x 1)
layout(set = 0, binding = 3) uniform sampler2D Decoded;  // the decoded picture, in light

// One row of the decoded picture at a horizontal position, with the GPU's bilinear filter. An aliased pass is handed to
// the others with the filter of the pass right after it (RetroArch's Vulkan and GL3 drivers: pass_outputs[i] takes
// passes[i + 1]'s source filter), so the presets set the limiter's first pass, which reads by texel, to linear.
vec3 dec(float x, int row)
{
	return textureLod(Decoded, vec2(x, (float(row) + 0.5) * params.DecodedSize.w), 0.0).rgb;
}

// Tube phosphors and white to the sRGB primaries of your screen, without chromatic adaptation (a 9300 K white looks
// bluish, as it did in front of that TV), scaled so that no channel of the white goes over 1. Rows of the matrix.
//  CT-100: early P22 (zinc phosphate, willemite, zinc sulfide; RCA TPM-1508A, 1961), illuminant C white
//  1084S and Trinitron: SMPTE C primaries, 9300 K + 27 MPCD white
const mat3 TUBE_CT100 = mat3(1.314055, -0.032564, -0.022650,  -0.349636, 0.931982, -0.048884,  -0.008425, -0.013476, 1.071534);
const mat3 TUBE_9300  = mat3(0.544083, 0.010294, -0.000939,   0.043044, 0.828585, -0.003750,   0.010259, 0.016410, 1.004689);

// Beam spot of a TV gun, measured at 5 % of peak on a 27" tube (RCA, EP0443582): 2.30 x 3.49 mm. As a Gaussian, in
// spacings between the lines of a 240-line field: sigma 0.26 wide, 0.394 tall.
const float SPOT_H = 0.26;
const float SPOT_V = 0.394;

float srgb(float x) { return x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1.0 / 2.4) - 0.055; }

// fraction of [a, a+1] that falls inside [lo, hi] repeated every P
float cov(float a, float lo, float hi, float P)
{
	float s = 0.0;
	for (int j = -1; j <= 1; j++) s += max(0.0, min(a + 1.0, hi + float(j) * P) - max(a, lo + float(j) * P));
	return s;
}

void main()
{
	int tv = int(params.RP_TV + 0.5);
	float lines = params.DecodedSize.y;
	float field = lines > 300.0 ? lines * 0.5 : lines;          // 480i: two fields share the same tube lines
	float sV = SPOT_V * lines / field;                           // spot height in source rows
	float sH = SPOT_H / field * 0.75;                            // spot width as a fraction of the picture width (4:3)

	// beam: light of the nearby lines, each with its Gaussian profile. The previous pass already gives light (drive ^ 2.4).
	// The spot size grows with the current of each gun (light ^ 3/8: space charge; Morrell, RCA 1974), down to 35 %
	// of its size in white (lens aberrations), as in Retro Perceptual: dark lines are thin, bright lines are full.
	// Each spot keeps its energy (its profile is divided by its own width).
	// Lines taken: 4 in 240p (the largest spot, 0.46 rows, weighs under 1e-4 of its peak 2 rows away); 6 in 480i,
	// where the spot spans two rows of the frame.
	// Beam current limiter (as in Retro Perceptual): the TV measures the mean beam current and, past its limit, lowers the
	// drive of the whole picture: g = min(1, 0.467 / mean light), 0.467 = 1.4 mA / (4 mA at white x 0.75 of the time with
	// picture) (RCA patent US 5,313,294; 3.5 to 4 mA peak in TV tubes). The mean comes from the two previous passes, with
	// a 55 ms time filter (Sony patent US 3,980,822). The lower current also makes the spot smaller.
	float gA = params.RP_ABL > 0.5 ? min(1.0, 0.467 / max(texelFetch(Source, ivec2(0), 0).r, 1e-4)) : 1.0;
	float yr = vTexCoord.y * lines - 0.5, l0 = floor(yr);
	int lo = lines > 300.0 ? -2 : -1, hi = lines > 300.0 ? 3 : 2;
	vec3 light = vec3(0.0);
	for (int l = lo; l <= hi; l++)
	{
		float row = l0 + float(l), dy = yr - row;
		int ri = int(row);
		vec3 Lc = gA * dec(vTexCoord.x, ri);
		vec3 g = max(pow(min(Lc, vec3(1.5)), vec3(0.375)), vec3(0.35));
		float gx = max(max(g.r, g.g), g.b), dx = sH * gx;
		// horizontal profile: Gaussian taps at -2..2 spot widths (weights exp(-i^2/2), normalized)
		vec3 acc = 0.4026199 * Lc + gA * (
			  0.2442013 * (dec(vTexCoord.x - dx, ri) + dec(vTexCoord.x + dx, ri))
			+ 0.0544887 * (dec(vTexCoord.x - 2.0 * dx, ri) + dec(vTexCoord.x + 2.0 * dx, ri)));
		vec3 sv = sV * g;
		light += exp(-dy * dy / (2.0 * sv * sv)) / (sv * 2.5066283) * acc;
	}

	// phosphors and white: each TV's own, or those of another TV (the mask and the decoder stay the TV's own)
	int ph = int(params.RP_PHOSPHOR + 0.5);
	bool ct100 = ph == 1 || (ph == 0 && tv == 0);
	vec3 c = max((ct100 ? TUBE_CT100 : TUBE_9300) * light, 0.0);

	if (params.RP_MASK > 0.5)
	{
		// whole pixels of your screen. Mask size 2 draws each mask pixel as 2 x 2 (a 6-pixel triad), so the mask keeps
		// a tube's size on dense screens; auto uses it from 1800 lines up (4K), where 3 pixels would be too fine to see.
		int ms = int(params.RP_MASKSIZE + 0.5);
		float sc = (ms == 2 || (ms == 0 && params.OutputSize.y >= 1800.0)) ? 2.0 : 1.0;
		vec2 p = floor(floor(vTexCoord * params.OutputSize.xy) / sc);
		vec3 h; float v = 1.0, norm, peak;
		if (tv == 0)
		{
			// dots: 2 x 2 squares of one color, rotating red, blue and green along the row; each row shifted half a dot
			float D = 2.0, kr = floor((p.y + 0.5) / D), odd = kr - 2.0 * floor(kr / 2.0);
			float n = floor((p.x + 0.5 - odd * D * 0.5) / D), col = n - odd; col -= 3.0 * floor(col / 3.0);
			h = col < 0.5 ? vec3(1, 0, 0) : col < 1.5 ? vec3(0, 0, 1) : vec3(0, 1, 0);
			norm = 1.0 / 3.0; peak = 3.0;
		}
		else
		{
			// stripes: triad of 3 pixels, phosphor on 60 % of each third (3:2 in the makers' patents)
			float P = 3.0, n = floor(p.x / P), a = p.x - n * P, hw = 0.1 * P;
			h = vec3(cov(a, P / 6.0 - hw, P / 6.0 + hw, P), cov(a, P / 2.0 - hw, P / 2.0 + hw, P), cov(a, 5.0 * P / 6.0 - hw, 5.0 * P / 6.0 + hw, P));
			norm = 0.2; peak = 3.0;
			if (tv == 1)
			{
				// slots: bridges every 6 rows taking 20 % of the height, shifted half a slot on odd triads
				float Pv = 6.0, yy = p.y - (n - 2.0 * floor(n / 2.0)) * Pv * 0.5;
				v = 1.0 - cov(yy - floor(yy / Pv) * Pv, 0.0, 0.2 * Pv, Pv);
				norm = 0.16; peak = 0.6 / 0.16;
			}
		}
		// The mask concentrates the light: its average is the light without a mask. Where the concentrated light would
		// not fit in your screen's maximum, the mask loses contrast instead of clipping (in pure white it disappears).
		float mx = max(max(c.r, max(c.g, c.b)), 1e-6);
		float d = clamp((1.0 / mx - 1.0) / (peak - 1.0), 0.0, 1.0);
		c *= (1.0 - d + d * h * v / norm);
	}

	if (tv == 2 && params.RP_WIRES > 0.5)
	{
		// damper wires of the aperture grille: two horizontal wires at 1/3 and 2/3 of the height, 25 um thick on a 27"
		// tube (Sony CTV-25 service manual; US5382871): a hair's shadow, about a tenth of a pixel at 1600 lines
		float row = floor(vTexCoord.y * params.OutputSize.y), wpx = 0.025 * params.OutputSize.y / (0.6 * 25.4 * 27.0);
		float shade = 0.0;
		for (int k = 1; k <= 2; k++)
		{
			float y0 = params.OutputSize.y * float(k) / 3.0;
			shade += max(0.0, min(row + 1.0, y0 + 0.5 * wpx) - max(row, y0 - 0.5 * wpx));
		}
		c *= 1.0 - shade;
	}

	c = clamp(c, 0.0, 1.0);
	FragColor = vec4(srgb(c.r), srgb(c.g), srgb(c.b), 1.0);
}

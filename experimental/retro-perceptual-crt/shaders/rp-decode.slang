#version 450

// Retro Perceptual CRT, step 4 of 5: filters and decoder.
// Presets leave out the steps their cable does not use.
// Brightness through 4.2 MHz; color through 0.8 MHz on consumer TVs, and on the RCA CT-100 along the I and Q axes of
// the 1953 standard (I up to 1.5 MHz, Q up to 0.5 MHz). Then each TV's decoder matrix gives the voltages of the guns, and the tube's gamma
// (2.4) turns them into light.
// RGB: each channel through its own 4.2 MHz path, no decoder.
// The output is light, not voltage: the tube pass blends and spreads it without raising anything to a power.

layout(push_constant) uniform Push
{
	vec4 SourceSize;
	vec4 OriginalSize;
	vec4 OutputSize;
	uint FrameCount;
	float RP_TV;
	float RP_CABLE;
	float RP_SNOW;
} params;

#pragma parameter RP_TV "TV: 0 dots CT-100 | 1 slots 1084S | 2 grille Trinitron" 2.0 0.0 2.0 1.0
#pragma parameter RP_CABLE "Cable: 0 RGB | 1 S-Video | 2 composite | 3 RF" 2.0 0.0 3.0 1.0
#pragma parameter RP_SNOW "RF snow: 0 good (35 dB) | 1 noticeable (29) | 2 distant (25)" 0.0 0.0 2.0 1.0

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
layout(set = 0, binding = 2) uniform sampler2D Source;

const float FS = 14.31818;      // samples per us (MHz): 4 x the color subcarrier, so a subcarrier cycle is 4 samples
const float FSC = 3.579545;     // NTSC color subcarrier
const float TAU = 6.2831853;
const int R = 24;               // kernel half width in samples

// Gaussian filter with -3 dB at f MHz: sigma = 0.1325 / f us (the same approximation the app uses), in samples
float sigmaFor(float f) { return 0.1325 / f * FS; }
float gauss(float j, float s) { return exp(-j * j / (2.0 * s * s)); }
// Filter kernels (49 taps, -24 to +24 samples), precomputed because they never change, from the formulas in the
// comments of each pass. Gaussian with -3 dB at f MHz: sigma = 0.1325 / f us; each low-pass sums to 1.
const float K42[49] = float[49](0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2.11098481e-27, 7.99421472e-18, 2.25194337e-10, 4.71878375e-05, 0.073551857, 0.85280191, 0.073551857, 4.71878375e-05, 2.25194337e-10, 7.99421472e-18, 2.11098481e-27, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
const float K08[49] = float[49](9.66381907e-24, 6.30858577e-22, 3.44738999e-20, 1.57697207e-18, 6.03855142e-17, 1.93560493e-15, 5.19368793e-14, 1.16656828e-12, 2.1934092e-11, 3.4522667e-10, 4.5484581e-09, 5.0164818e-08, 4.63136986e-07, 3.57927339e-06, 2.31555691e-05, 0.000125398179, 0.000568462974, 0.0021571896, 0.0068525093, 0.0182215842, 0.0405599876, 0.0755761346, 0.11788179, 0.153916064, 0.168227254, 0.153916064, 0.11788179, 0.0755761346, 0.0405599876, 0.0182215842, 0.0068525093, 0.0021571896, 0.000568462974, 0.000125398179, 2.31555691e-05, 3.57927339e-06, 4.63136986e-07, 5.0164818e-08, 4.5484581e-09, 3.4522667e-10, 2.1934092e-11, 1.16656828e-12, 5.19368793e-14, 1.93560493e-15, 6.03855142e-17, 1.57697207e-18, 3.44738999e-20, 6.30858577e-22, 9.66381907e-24);
const float K15[49] = float[49](0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 7.80790595e-28, 3.61157661e-24, 8.94057783e-21, 1.18451576e-17, 8.39890368e-15, 3.1872113e-12, 6.47300006e-10, 7.03569274e-08, 4.09274436e-06, 0.000127417439, 0.00212299819, 0.0189311448, 0.0903463533, 0.230754872, 0.315426102, 0.230754872, 0.0903463533, 0.0189311448, 0.00212299819, 0.000127417439, 4.09274436e-06, 7.03569274e-08, 6.47300006e-10, 3.1872113e-12, 8.39890368e-15, 1.18451576e-17, 8.94057783e-21, 3.61157661e-24, 7.80790595e-28, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
const float K05[49] = float[49](2.15766669e-10, 1.10378389e-09, 5.26766082e-09, 2.34523091e-08, 9.74063955e-08, 3.77418679e-07, 1.36424812e-06, 4.60041905e-06, 1.44722307e-05, 4.24724797e-05, 0.000116282353, 0.000296998368, 0.000707666064, 0.00157302901, 0.00326196389, 0.00631038159, 0.0113884901, 0.0191739122, 0.0301154511, 0.0441267628, 0.0603182618, 0.0769182906, 0.0915049283, 0.101553151, 0.105142034, 0.101553151, 0.0915049283, 0.0769182906, 0.0603182618, 0.0441267628, 0.0301154511, 0.0191739122, 0.0113884901, 0.00631038159, 0.00326196389, 0.00157302901, 0.000707666064, 0.000296998368, 0.000116282353, 4.24724797e-05, 1.44722307e-05, 4.60041905e-06, 1.36424812e-06, 3.77418679e-07, 9.74063955e-08, 2.34523091e-08, 5.26766082e-09, 1.10378389e-09, 2.15766669e-10);
// chroma take-off: Gaussian of +/-1 MHz centred on 3 MHz, gain 1 at the subcarrier
const float KTAKE[49] = float[49](0, 0, -2.29933527e-30, -9.46197495e-28, 1.27152597e-25, 7.78855021e-23, 1.79772749e-21, -1.60233842e-18, -1.01729374e-16, 7.84402659e-15, 6.45753048e-13, -4.92779411e-12, -9.65699774e-10, -7.9851799e-09, 3.61661494e-07, 4.61678712e-06, -2.90908025e-05, -0.000511126075, -0.000142676952, 0.0140072391, 0.0269030124, -0.0935225389, -0.236742313, 0.103452673, 0.472482902, 0.103452673, -0.236742313, -0.0935225389, 0.0269030124, 0.0140072391, -0.000142676952, -0.000511126075, -2.90908025e-05, 4.61678712e-06, 3.61661494e-07, -7.9851799e-09, -9.65699774e-10, -4.92779411e-12, 6.45753048e-13, 7.84402659e-15, -1.01729374e-16, -1.60233842e-18, 1.79772749e-21, 7.78855021e-23, 1.27152597e-25, -9.46197495e-28, -2.29933527e-30, 0, 0);
// luma trap: Gaussian of +/-0.31 MHz at the subcarrier, gain 1 there (subtracted from the signal)
const float KTRAP[49] = float[49](5.96537053e-05, -3.55800935e-19, -0.000203724716, -1.77407695e-19, 0.00062526895, -3.09384317e-18, -0.00172467333, -2.02376905e-18, 0.00427527126, -1.74273641e-17, -0.00952439389, -1.33892311e-17, 0.0190689976, -6.35082324e-17, -0.0343111459, 2.4367927e-17, 0.0554829349, -2.90540541e-17, -0.080630708, 2.85909228e-17, 0.105307272, -2.12395708e-17, -0.123604163, 7.87784874e-18, 0.130384113, 7.87784874e-18, -0.123604163, -2.12395708e-17, 0.105307272, 2.85909228e-17, -0.080630708, -2.90540541e-17, 0.0554829349, 2.4367927e-17, -0.0343111459, -6.35082324e-17, 0.0190689976, -1.33892311e-17, -0.00952439389, -1.74273641e-17, 0.00427527126, -2.02376905e-18, -0.00172467333, -3.09384317e-18, 0.00062526895, -1.77407695e-19, -0.000203724716, -3.55800935e-19, 5.96537053e-05);
// RF noise per sample, so that after the 4.2 MHz channel its rms is the chosen one: sum(k) / sqrt(sum(k^2))
const float NOISE_SCALE = 1.16397885;
// Reach of each kernel: 5 standard deviations of its Gaussian (what lies beyond weighs under 3e-7 of the total,
// invisible), so each loop reads only the samples that count. The trap needs the full 24.
const int R42 = 3, RTAKE = 10, R08 = 12, R15 = 7, R05 = 19, RTRAP = 24;

int N() { return int(params.OutputSize.x + 0.5); }
int ROWS() { return int(params.SourceSize.y + 0.5); }
// a sample of the previous pass (same width of 753), clamped at the ends of the line
vec4 at(int k, int row) { return texelFetch(Source, ivec2(clamp(k, 0, N() - 1), clamp(row, 0, ROWS() - 1)), 0); }

// Phase of the color subcarrier, in cycles, at sample k of a row. The shader cannot know which console is running,
// so it uses the NTSC standard (assumption): 227.5 cycles per line, so the phase flips on each line of a field, and
// on each frame (the dots of the edges crawl). In 480i (more than 300 rows) the rows alternate fields: the second
// field starts 262.5 lines later, 0.75 of a cycle.
float phase(int k, int row)
{
	bool il = params.SourceSize.y > 300.0;
	float fl = il ? floor(float(row) * 0.5) : float(row);
	float f = 0.25 * float(k) + 0.5 * fl + 0.5 * float(params.FrameCount & 1u);
	if (il && (row & 1) == 1) f += 0.75;
	return fract(f);
}

void main()
{
	int k = int(floor(vTexCoord.x * params.OutputSize.x));
	int row = int(floor(vTexCoord.y * params.SourceSize.y));
	int tv = int(params.RP_TV + 0.5), cable = int(params.RP_CABLE + 0.5);
	bool iq = tv == 0;
	// I at 123 deg and Q at 33 deg of the (U, V) plane
	vec2 eI = vec2(-0.544639, 0.838671), eQ = vec2(0.838671, 0.544639);
	vec3 acc = vec3(0.0);
	int rd = cable == 0 ? R42 : (iq ? R05 : R08);                    // the widest kernel this cable uses
	for (int j = -rd; j <= rd; j++)
	{
		float gY = K42[j + R], g1 = iq ? K15[j + R] : K08[j + R], g2 = iq ? K05[j + R] : K08[j + R];
		vec3 s = at(k + j, row).xyz;
		if (cable == 0) { acc += gY * s; continue; }
		vec2 uv = s.yz;
		acc.x += gY * s.x;
		if (iq) { acc.y += g1 * dot(uv, eI); acc.z += g2 * dot(uv, eQ); }
		else { acc.y += g1 * uv.x; acc.z += g2 * uv.y; }
	}
	// the tube: voltage -> light (gamma 2.4), done here once per sample instead of in every tap of the tube pass
	if (cable == 0) { FragColor = vec4(pow(clamp(acc, 0.0, 1.5), vec3(2.4)), 1.0); return; }
	float luma = acc.x, U = acc.y, V = acc.z;
	if (iq) { float I = U, Q = V; U = I * eI.x + Q * eQ.x; V = I * eI.y + Q * eQ.y; }
	vec3 rgb;
	if (tv == 2)
	{
		// Sony CXA2025AS, US axis: R-Y at 112 deg x 0.83, G-Y at 252 deg x 0.30 (datasheet), B-Y at 0 deg x 1
		rgb = vec3(luma - 0.631796 * U + 1.563751 * V, luma - 0.188377 * U - 0.579764 * V, luma + 2.032 * U);
	}
	else
	{
		// standard axes (Commodore 1084S: Philips TDA4570; RCA CT-100: the 1953 matrix)
		rgb = vec3(luma + 1.140 * V, luma - 0.395 * U - 0.581 * V, luma + 2.032 * U);
	}
	FragColor = vec4(pow(clamp(rgb, 0.0, 1.5), vec3(2.4)), 1.0);
}

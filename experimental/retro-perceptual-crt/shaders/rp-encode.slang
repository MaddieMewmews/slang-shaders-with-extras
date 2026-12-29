#version 450

// Retro Perceptual CRT, step 1 of 5: the console encodes the signal.
// Presets leave out the steps their cable does not use.
// Each line becomes 753 samples (4 x the subcarrier over the 52.6 us of active video), so blur, dots and snow keep
// their physical size whatever the game's resolution. RGB: the three channels. S-Video: Y and the color (U, V)
// on separate wires. Composite and RF: one signal, Y + U sin(phase) + V cos(phase), the color riding on the
// subcarrier. RF also adds the receiver's white noise (snow), new every frame; the next pass filters it with the channel.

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

uint hash(uint x)
{
	x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16;
	return x;
}
float gaussNoise(int k, int line, uint frame)
{
	uint h = hash(uint(k + 4096) * 1973u ^ uint(line) * 9277u ^ frame * 26699u);
	uint h2 = hash(h ^ 0x9E3779B9u);
	float u1 = (float(h >> 8) + 0.5) / 16777216.0;
	float u2 = float(h2 >> 8) / 16777216.0;
	return sqrt(-2.0 * log(u1)) * cos(TAU * u2);
}

void main()
{
	int cable = int(params.RP_CABLE + 0.5);
	int k = int(floor(vTexCoord.x * params.OutputSize.x));
	int row = int(floor(vTexCoord.y * params.SourceSize.y));
	// the console's picture, nearest pixel
	ivec2 osz = textureSize(Source, 0);
	ivec2 op = ivec2(min(int((float(k) + 0.5) * params.OutputSize.z * float(osz.x)), osz.x - 1), min(row, osz.y - 1));
	vec3 c = texelFetch(Source, op, 0).rgb;
	if (cable == 0) { FragColor = vec4(c, 1.0); return; }
	// NTSC YUV of the console's (gamma-encoded) RGB, as the console's encoder forms it
	float Y = dot(c, vec3(0.299, 0.587, 0.114));
	float U = 0.492111 * (c.b - Y), V = 0.877283 * (c.r - Y);
	if (cable == 1) { FragColor = vec4(Y, U, V, 1.0); return; }
	float ph = TAU * phase(k, row);
	float s = Y + U * sin(ph) + V * cos(ph);
	if (cable == 3)
	{
		// TASO grades used by the app: video S/N = RF C/N - 4 dB; 35 dB -> 0.028 of white, 29 dB -> 0.056,
		// 25 dB -> 0.089 (rms after the channel). Per sample, the noise is scaled so that after the channel filter
		// of the next pass it has that rms.
		int q = int(params.RP_SNOW + 0.5);
		float rms = q == 0 ? 0.028 : (q == 1 ? 0.056 : 0.089);
		s += rms * NOISE_SCALE * gaussNoise(k, row, params.FrameCount);
	}
	FragColor = vec4(s, 0.0, 0.0, 1.0);
}

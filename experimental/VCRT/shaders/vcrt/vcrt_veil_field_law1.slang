#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// pkg179 (2026-12-05): ring quadrature reads box-prefiltered copies of the veil texture (VeilL1..L3, vcrt_veil_box2.slang) matched to the tap spacing: removes the angular aliasing of the old point taps (root cause of the non-monotonic glow bands under a bright line, see ringsum). Kernel, ring tables and weights unchanged.
// pkg128 (2026-11-28, geometry only; LAW1 chain): the 405 mm screen height that was hard-coded here is now the parameter VCRT_SCRH (mm, default 405.0 = MS9-29 / MS-2931, T1: 540.8 x 405.6 mm useful screen), declared in the Chroma, VeilField and Output passes of the LAW1 chain.
//   Default 405.0: every expression is unchanged (measured pkg127 vs pkg128, donna 1080p: Astro and Aero 0 differing pixels; Blast 1 of 1,555,200 pixels by 1/255, a constant-divide rewrite; the A presets run other passes and never read this). The Sony preset sets 487.7 (KV-32XBR48: 32 in viewable 4:3, Sony operating instructions; 4:3 height = 32 x 0.6 in, T1/T2 derived).
//   Scaled with it: mm per output px (mask lattice, dot grain), mm per veil texel (stray-light kernel radii in mm). NOT scaled: the dome constants (MS9-29 mask data, 540.8 x 405.6 mm), the ABL window fraction A_W (cathode pass).
#pragma format R32G32B32A32_SFLOAT
// STANDINS item 3: 32-bit float output. The mask thermal state h (alpha) is integrated over thousands of frames with an increment of (q - h) / 2700 per frame; in the 16-bit float of float_framebuffer an increment below half an ulp (h > ~0.3) is rounded away and the state stalls (measured: WIN180 h 0.28 at 3000 frames instead of 0.62).
// V40 veil kernel (candidate "veilfix"): the glass veil as a physical radial kernel instead of two mip boxes.
// Input = VeilPass (vcrt_veil_down: the beam picture box-averaged to 1/32 viewport, about 6 mm of glass per texel at 2160p, linear light).
// Output = the picture convolved with the faceplate halo kernel, one bilinear read per panel pixel in deconvergence.slang.
// Kernel = Monte Carlo of the faceplate (tools/glass_halo_mc.py, 2e6 rays): Lambertian emitter on the inner face, glass n = 1.52 with the 41.1 degree escape cone (US4310784),
// tint absorption exp(-a t / cos) with a fixed from the MS9-29 manual transmission 39 % at t = 13.3 mm, Fresnel at the outer face, diffuse phosphor-side reflectance rho 0.5, up to 60 bounces.
// Ring table = share of the halo flux per radial bin (radius = flux-weighted mean radius of the bin, weights sum to 1). Radii scale linearly with faceplate thickness t.
// ASSUMED: t = 13.3 mm (27 inch tube example, US4590404; the 29 inch and 32 inch faceplate thickness is not sourced), rho 0.5 (0.3 to 0.7 changes only the total, not the shape).
// Total veil fraction stays VCRT_VEILP in deconvergence.slang (energy conserving mix). Picture height 405 mm = viewport height (same convention as the old veil).
// LAW1 STRAY-LIGHT VERSION (agent STRAY 2026-11-19; used by the *_LAW1_OURS presets only, vcrt_veil_field.slang itself is untouched): the veil is now the faceplate halo (above) PLUS the
// ELECTRON REBOUND halo of the shadow mask / aperture grille (M1): electrons backscattered from the phosphor screen fly through the field-free mask gap q, hit the mask (82 % of them), are backscattered again and
// re-land on the screen at a lateral offset ~ q tan(theta), where they excite phosphor. Kernel and amplitude from tools/rebound_mc.py (Monte Carlo, inputs tier-tagged in the script and in REPORT_STRAY.md):
//   T3 derived: q = P L / (3 S) = 0.72 mm * 236.7 mm / (3 * 6 mm) = 9.5 mm (P trio pitch T1 NanaoMS929 2-6-2, L = 338 mm / tan 55 deg from the T1 tube drawing M68JUA068X, S beam spacing 5-6.5 mm T2 US6624558);
//   screen backscatter eta 0.27 (ZnS, NIST/Z interpolation) at one half of the primary energy (T2 US4339687), mask transparency 18 % (T2 US4884004), iron mask eta 0.28 with energy ratio 0.47 (13 % of the beam POWER, T2 US4339687; the
//   MS9-29 tube is an iron mask, T1 NanaoMS929 2-6-1), Arnal angular law for oblique incidence, Bethe energy loss in a 0.15 um Al film. Rebound light / primary light F = 1.6 % (T3; MC range 0.9 .. 2.9 % over the sourced input ranges, geometric centre 1.62 %).
//   The amplitude is expressed as a share of the DELIVERED light (the white calibration already contains the rebound light of a window): f = F / (1 + F) = 1.57 %. Median radius 16 mm, 90 % within 44 mm.
// Output = the mixture (fv * glass kernel + f * rebound kernel) / (fv + f); the output pass mixes it back with weight (fv + f) and removes (fv + f) from the direct light (energy conserving: flat fields keep their level).
// F_REB must equal F_REB in vcrt_output.slang / vcrt_output_nolut.slang.
layout(push_constant) uniform Push
{
	vec4 SourceSize;
	vec4 OriginalSize;
	vec4 OutputSize;
	uint FrameCount;
	float VCRT_GLASS_T;
	float VCRT_VEILP;
	float VCRT_MTYPE;

	float VCRT_SCRH;
} params;
layout(std140, set = 0, binding = 0) uniform UBO {
    mat4 MVP;
    float FIELD_HZ;
#ifdef _HAS_FRAMETIME_UNIFORMS
    float OriginalFPS;
#endif
} global;
#pragma parameter FIELD_HZ "Field rate Hz (0 = core fps if known, else 59.94)" 0.0 0.0 75.0 0.01
// pkg194 THE STEP OF THE MODEL.  u = 60 / f_step = the length of one shader step in units of the 1/60 s the frame-denominated constants of this chain were written at (u = 1 at 60.00 Hz exactly: the locked
// values are unchanged there).  f_step = the field rate the content runs at: FIELD_HZ if set by hand, else the rate the core reports (OriginalFPS, RetroArch >= 1.20 / librashader), else 59.94.  The content step is
// the right clock for every process below, NOT the presentation delta (FrameTimeDelta): a 50 Hz game on a 60 Hz panel is presented in 16.7 / 33.3 ms pairs, a real tube would have shown it every 20 ms.
float s194_u() {
    float fps = global.FIELD_HZ;
#ifdef _HAS_FRAMETIME_UNIFORMS
    if (fps < 1.0) fps = global.OriginalFPS;
#endif
    fps = (fps > 20.0 && fps < 130.0) ? fps : 59.94;
    return 60.0 / fps;
}
#pragma parameter VCRT_GLASS_T "          V40 Glass Faceplate Thickness mm" 13.3 6.0 25.0 0.1
#pragma parameter VCRT_VEILP "          V40 Glass Veil Percent" 0.66 0.0 5.0 0.05
#pragma parameter VCRT_MTYPE "          V40 Mask 0Delta 1Slot 2Grille" 1.0 0.0 2.0 1.0
#pragma parameter VCRT_SCRH "          V40 Screen Height mm (405 = MS9-29 / MS-2931)" 405.0 200.0 700.0 0.1
#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;
void main() { gl_Position = global.MVP * Position; vTexCoord = TexCoord; }
#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 4) uniform sampler2D VeilPass;   // pkg179: the 1/32 veil texture (alias of pass 14). Source of this pass is now the last box pass, so the level 0 read goes through the alias
layout(set = 0, binding = 5) uniform sampler2D VeilL1;     // pkg179: VeilPass box-averaged 2 x 2 (1/64 viewport), vcrt_veil_box2.slang
layout(set = 0, binding = 6) uniform sampler2D VeilL2;     // 4 x 4 (1/128)
layout(set = 0, binding = 7) uniform sampler2D VeilL3;     // 8 x 8 (1/256)
layout(set = 0, binding = 3) uniform sampler2D VeilFieldFeedback;   // STANDINS item 3 (mask doming): this pass's own previous output; .a = thermal state of the shadow mask (feedback15 = true in the preset)
const int NR = 14;
const vec2 RING[NR] = vec2[NR](
	vec2(3.97, 0.01180),
	vec2(9.30, 0.03213),
	vec2(15.48, 0.07007),
	vec2(20.16, 0.09729),
	vec2(24.08, 0.14375),
	vec2(28.00, 0.16448),
	vec2(31.93, 0.15049),
	vec2(35.86, 0.10893),
	vec2(40.71, 0.10091),
	vec2(46.71, 0.05506),
	vec2(53.46, 0.03614),
	vec2(62.19, 0.01824),
	vec2(75.27, 0.00948),
	vec2(100.65, 0.00127));

// M1 electron-rebound kernel (rebound_mc.py, N = 3e6, q = 9.5 mm): radius = flux-weighted mean radius of the bin, share of the rebound light (sum 1).
#define F_REB ((0.0157))   // T3: F / (1 + F), F = 1.6 % rebound light / primary light, MC range 0.9 .. 2.9 % (see header). One constant, no knob.
// pkg148: LONG-RANGE SCATTER.  T2 NIDL-class measurement, Spekowius, J Digit Imaging 12(3) 1999, Fig 8 (three colour CRTs + four mono): the centre of a black window in a white field keeps 0.40 - 0.50 % of the white
//   luminance for windows of 300 - 500 px (100 - 160 mm), colour and mono alike (also Roehrig 1990, 0.35 - 1.36 %).  The glass halo of this file ends at 100 mm, so the model gave 0.03 % there (3 - 10 times too low).
//   Fit (least squares in log space on the mm-matched curve, rebound fixed at the T3 value): glass 1.15 -> 0.66 %, long tail 0.49 %.  TOTAL scatter unchanged (1.15 + 1.57 = 0.66 + 0.49 + 1.57 = 2.72 %).
//   Shape of the tail is T4 (funnel / inner-shield returned light, spread over the screen); since pkg183 a smooth monotone falloff (LNG_ block below), before it four rings 110 / 150 / 200 / 260 mm, weights .2 .3 .3 .2.  Must equal F_LONG in vcrt_output.slang.
#define F_LONG ((0.0049))
// pkg176: the rebound share depends on how much of the backscattered current the mask INTERCEPTS (the MC above: 82 % hit, shadow mask 18 % transparent, T2 US4884004). An aperture grille cuts off only about 25 % of the beam
//   (T4: Wikipedia 'Trinitron', RCA shadow mask 85 % cut-off vs grille 25 %, [citation needed]; no Sony figure for the A80JYV50X grille is held), so with the grille (VCRT_MTYPE 2) the rebound light scales with the
//   hit fraction, first order: x 0.25 / 0.82. Kernel shape unchanged (T4: grille-to-screen gap not sourced). F_REB must equal the value in vcrt_output.slang.
#define F_GRILLE_HIT ((0.25 / 0.82))
// pkg183 (2026-12-05): LONG-RANGE KERNEL SMOOTHED.  The four delta-width rings (110 / 150 / 200 / 260 mm, .2 .3 .3 .2) left NO light inside 94 mm and then jumped to 5.8e-3 per mm of radius: a planar point-spread function that RISES with
//   distance at 94 mm, while the glass halo and the rebound light are 1e-4 times lower there.  Under a wide bright line the stray light then rises about 15 - 28 % around 90 - 110 mm below the line (analytic line-source profile of the whole
//   kernel; 1.156 per 5 mm step at 90 - 95 mm) = the faint one-code island under a full-width line.  A scattered-light point spread function is monotone: Spekowius 1999 (J Digit Imaging 12(3)) calls veiling glare "the shallow, very long tail
//   of the point spread functions".  Shape (T4 stand-in, same as before: funnel / inner-shield returned light, no measured profile held): planar density K(rho) = 1 up to LNG_RC, then a raised-cosine fall to 0 at LNG_R, normalised to 1:
//   K = taper(rho) / LNG_N,  LNG_N = pi (RC^2 + RC L + L^2/2 - 2 L^2 / pi^2), L = R - RC.  F_LONG (0.49 %) is untouched.  RC 100 / R 400 mm: mean radius 188 mm (was 180), 4.8 % / 12 % of the flux inside a 100 / 160 mm square (the black-window
//   data this tail was fitted to: 0.40 - 0.50 % retained at 100 - 160 mm; model 0.467 % / 0.43 %).  On-screen share of the kernel at the screen centre 0.91 (was 0.96) Sony, 0.78 (0.87) Astro; at a corner unchanged (0.25).
//   Evaluation: a 2-D sum over a corner grid of the box-prefiltered veil copy whose cell is nearest to LNG_CELL mm (tent weights from the hardware bilinear read at the cell corners, trapezoid area weights): the source is continuous in position
//   (no hop from cell to cell), flux exactly conserved, no ring sampling at all.  Replica against a dense per-texel sum, line sources 0 - 1 texel apart, 4 x 4 box cells: max error 3.6 % of the profile peak, rms 2 %.
const float LNG_RC = 100.0;
const float LNG_R = 400.0;
const float LNG_L = LNG_R - LNG_RC;
const float LNG_N = 3.14159265 * (LNG_RC * LNG_RC + LNG_RC * LNG_L + 0.5 * LNG_L * LNG_L - 2.0 * LNG_L * LNG_L / 9.8696044);
const float LNG_CELL = 35.0;   // mm: target cell size of the prefiltered copy that is summed (4 x 4 veil texels at 2016p Sony = 31 mm)
const int NR1 = 11;
const vec2 RING1[NR1] = vec2[NR1](
	vec2(1.99, 0.02838),
	vec2(4.63, 0.07740),
	vec2(7.55, 0.10775),
	vec2(11.00, 0.15552),
	vec2(15.41, 0.17185),
	vec2(20.79, 0.14979),
	vec2(27.60, 0.12122),
	vec2(37.13, 0.08699),
	vec2(52.13, 0.05221),
	vec2(78.09, 0.02820),
	vec2(203.67, 0.02068));
// pkg174 (2026-12-04): each table entry is a radial BIN of the halo flux (radius = flux-weighted mean radius of the bin), not a delta shell.  A thin bright line convolved with a delta ring has an inverse-square-root bump at the ring
// radius, so the 14 + 11 + 4 delta rings left a ripple of +-0.7 code (about 3 code mean) with a hard stop at the outermost ring in the dark glow below a bright line (measured, Sony, 2160p).  The share of a bin is now spread
// uniformly over the bin (edges = geometric midpoints to the neighbouring bins), three radii per bin with the tap phase staggered; the weights, and so every flat-field level, are unchanged.
// pkg179: ALIAS-FREE RING QUADRATURE.  The old ring had up to 32 point taps (bilinear, level 0) on circles of up to 38 texels: beyond r = 4 texels the taps are more than a texel apart, so a thin bright source (a laser line, a bullet,
// a score digit) is hit or missed by whole taps and the ring mean jumps +-50 % from one veil texel to the next (replica of this pass, Sony 2016p, 1-texel white line: rms 20 %, max 51 % against a dense reference of 360 taps x 16
// radii per bin).  After the bilinear read in the output pass that is a glow that falls, rises again and falls (the screenshot profile: code 17 -> 4 below the line, back UP at +280 px, a slope kink at every texel = 32 px): bands that
// move with the line.  Each ring now reads the box-prefiltered copy of the veil texture whose texel is the tap spacing (levels 0..3 = 1, 2, 4, 8 texels, vcrt_veil_box2.slang: area average of the source over the arc between neighbouring taps).
// The prefilter is explicit passes, not GPU mip-maps (mip generation of float targets is driver dependent: measured on the llvmpipe bench it lost 80 % of the energy).  Same circles and weights as before; 24 taps at most (1.0 texel spacing,
// was 32 at 0.8) because the prefilter does the anti-aliasing: 1653 taps per pixel instead of 2152; flux ratio 0.9987, rms 5 % and max 10 % against the dense reference (was 20 % / 51 %), no reversal of the glow at any line height tested.
vec3 ringsum(vec2 uv0, float r, float ph, float texmm, vec2 mm2uv)
{
	int n  = int(clamp(ceil(6.2831853 * r / texmm), 6.0, 24.0));
	int lv = int(clamp(floor(log2(6.2831853 * r / float(n) / texmm)), 0.0, 3.0));   // tap spacing in veil texels -> prefilter level (floor: never blurs more than the spacing)
	vec3 s = vec3(0.0);
	for (int i = 0; i < 24; ++i) {
		if (i >= n) break;
		float a = 6.2831853 * (float(i) + ph) / float(n);
		vec2 uv = uv0 + vec2(cos(a), sin(a)) * r * mm2uv;
		if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0)))) {
			if (lv == 0)      s += texture(VeilPass, uv).rgb;   // lv is the same for every tap of the ring (uniform branch)
			else if (lv == 1) s += texture(VeilL1, uv).rgb;
			else if (lv == 2) s += texture(VeilL2, uv).rgb;
			else              s += texture(VeilL3, uv).rgb;
		}
	}
	return s / float(n);
}
vec3 ringband(vec2 uv0, float lo, float hi, float texmm, vec2 mm2uv)
{
	vec3 s = vec3(0.0);
	for (int j = 0; j < 3; ++j) s += ringsum(uv0, mix(lo, hi, (float(j) + 0.5) * (1.0 / 3.0)), 0.3333 * float(j), texmm, mm2uv);
	return s * (1.0 / 3.0);
}
float edge_lo(float rk, float rprev, bool first, float rnext) { return first ? rk * sqrt(rk / rnext) : sqrt(rk * rprev); }
float edge_hi(float rk, float rnext, bool last, float rprev) { return last ? rk * sqrt(rk / rprev) : sqrt(rk * rnext); }
void main()
{
	float texmm = params.VCRT_SCRH / params.OutputSize.y;                                   // mm of glass per veil texel
	vec2 mm2uv = vec2(params.OutputSize.y / params.OutputSize.x, 1.0) / params.VCRT_SCRH;
	float ts = params.VCRT_GLASS_T / 13.3;
	vec3 acc = vec3(0.0);
	for (int k = 0; k < NR; ++k) {
		float rk = RING[k].x, rp = RING[max(k - 1, 0)].x, rn = RING[min(k + 1, NR - 1)].x;
		float lo = edge_lo(rk, rp, k == 0, rn) * ts, hi = edge_hi(rk, rn, k == NR - 1, rp) * ts;
		acc += ringband(vTexCoord, lo, hi, texmm, mm2uv) * RING[k].y;
	}
	float fv = params.VCRT_VEILP * 0.01;
	float f_reb = (params.VCRT_MTYPE > 1.5) ? F_REB * F_GRILLE_HIT : F_REB;
	vec3 reb = vec3(0.0);
	for (int k = 0; k < NR1; ++k) {
		float rk = RING1[k].x, rp = RING1[max(k - 1, 0)].x, rn = RING1[min(k + 1, NR1 - 1)].x;
		reb += ringband(vTexCoord, edge_lo(rk, rp, k == 0, rn), edge_hi(rk, rn, k == NR1 - 1, rp), texmm, mm2uv) * RING1[k].y;
	}
	// STANDINS item 3 (2026-11-21): SHADOW-MASK DOMING, thermal state (consumed in vcrt_output.slang, see there for the landing / light law).  One state per veil texel (6 mm of mask), kept in the ALPHA of this pass (float framebuffer):
	//   h = the mask's temperature rise as a fraction of its full-field-white value (0..1), a first-order heat balance per cell:  h' = h + (q - h) / TAU + K (sum of the 4 neighbours - 4 h)
	//   q   = local beam power on the mask = the mean of the three guns' linear light in this cell (VeilPass, 1 = full white): the mask intercepts ~80 % of the beam (T2 US4884004: 18 % transparency), so the heat input follows the beam current;
	//   TAU = C / h_rad, C = rho c t = 7870 kg/m3 x 450 J/kgK x 0.15 mm = 531 J/m2K (iron mask T1 NanaoMS929 2-6-1, thickness T4), h_rad = 2 x 4 eps sigma T^3 = 11.9 W/m2K (eps 0.8, T 320 K, both faces radiating): TAU = 45 s = 2700 frames at 60 Hz (T3);
	//   K   = lateral conduction: alpha_iron = k / (rho c) = 80 / (7870 x 450) = 22.6 mm2/s, K = alpha dt / dx^2 = 22.6 x (1/60) / (6.0 mm)^2 = 0.0105 per frame (T3, dx = 405.6 mm / 67.5 texels at 2160p; the cell is 1/32 of the viewport height).
	// A flat field heats every cell equally (h uniform): the bimetal mask supports compensate the uniform part, only the DIFFERENCE h - mean(h) lands the beams off the stripes (vcrt_output).  One frame of the 12 frame bench moves h by 0.04 % of its steady value.
	float h0 = texture(VeilFieldFeedback, vTexCoord).a;
	vec2  hpx = params.OutputSize.zw;
	float hn = texture(VeilFieldFeedback, vTexCoord + vec2(hpx.x, 0.0)).a + texture(VeilFieldFeedback, vTexCoord - vec2(hpx.x, 0.0)).a
	         + texture(VeilFieldFeedback, vTexCoord + vec2(0.0, hpx.y)).a + texture(VeilFieldFeedback, vTexCoord - vec2(0.0, hpx.y)).a;
	float hq = clamp(dot(texture(VeilPass, vTexCoord).rgb, vec3(1.0 / 3.0)), 0.0, 1.0);
	const float DOME_TAU = 2700.0;   // 45 s at the 60 Hz frame rate (pkg138: VCRT_FPS removed)
	float dome_ky = params.OutputSize.y * (1.0 / 67.0) * (405.0 / params.VCRT_SCRH);   // pkg137: the cell is SCRH / 32 mm tall, so K = alpha dt / dx^2 follows the screen height too (405 = the value above)   // the cell is 1/32 of the viewport: K = alpha dt / dx^2 scales with (rows)^2; 0.0105 is the value at 2160p (67 rows), so 1080p (33 rows) gets 0.0026 and the diffusion in mm^2/s is resolution independent
	float DOME_K = 0.0105 * dome_ky * dome_ky;
	float dome_u = s194_u();   // pkg194: TAU = 45 s and K = alpha dt / dx^2 are per step at 60 Hz; both follow the content step (u = 1 at 60 Hz)
	float h1 = h0 + (hq - h0) * (dome_u / DOME_TAU) + dome_u * DOME_K * (hn - 4.0 * h0);
	// HALO-1 (pkg104): the rebound light excites the dots of all three colours with equal electron flux (US6008571 T2, geometry T3): neutral mix = channel mean (equal gun currents at white, T4 stand-in); the glass halo keeps the drive colour
	reb = vec3(dot(reb, vec3(1.0 / 3.0)));
	// pkg183: long-range kernel as a corner-grid sum (see the LNG_ block above); neutral: the returned light is the whole picture's, not one gun's
	int llv = int(clamp(floor(log2(LNG_CELL / texmm)), 0.0, 3.0));
	ivec2 lsz = (llv == 0) ? textureSize(VeilPass, 0) : ((llv == 1) ? textureSize(VeilL1, 0) : ((llv == 2) ? textureSize(VeilL2, 0) : textureSize(VeilL3, 0)));
	vec2 scr_mm = vec2(texmm * params.OutputSize.x, params.VCRT_SCRH);                 // screen size in mm
	vec2 tgt_mm = vTexCoord * scr_mm;
	float lacc = 0.0;
	for (int gj = 0; gj <= lsz.y; ++gj) {
		float gy = float(gj) / float(lsz.y);
		float wy = (gj == 0 || gj == lsz.y) ? 0.5 : 1.0;
		float dy = gy * scr_mm.y - tgt_mm.y;
		if (abs(dy) >= LNG_R) continue;
		for (int gi = 0; gi <= lsz.x; ++gi) {
			float gx = float(gi) / float(lsz.x);
			float dx = gx * scr_mm.x - tgt_mm.x;
			float rho = sqrt(dx * dx + dy * dy);
			if (rho >= LNG_R) continue;
			float k = (rho <= LNG_RC) ? 1.0 : 0.5 * (1.0 + cos(3.14159265 * (rho - LNG_RC) / LNG_L));
			vec2 guv = vec2(gx, gy);
			vec3 v;
			if (llv == 0)      v = texture(VeilPass, guv).rgb;
			else if (llv == 1) v = texture(VeilL1, guv).rgb;
			else if (llv == 2) v = texture(VeilL2, guv).rgb;
			else               v = texture(VeilL3, guv).rgb;
			lacc += (gi == 0 || gi == lsz.x ? 0.5 : 1.0) * wy * k * dot(v, vec3(1.0 / 3.0));
		}
	}
	vec3 lng = vec3(lacc * (scr_mm.x / float(lsz.x)) * (scr_mm.y / float(lsz.y)) / LNG_N);
	FragColor = vec4((fv * acc + f_reb * reb + F_LONG * lng) / (fv + f_reb + F_LONG), clamp(h1, 0.0, 1.0));
}

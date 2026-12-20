#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// pkg98 PERSIST (new file, LAW1 presets only; replaces vcrt_beam_grid.slang in them). WHAT: the second state of the time phosphor. WHY: the one-pole recursion on the output (L = (1-f) E + f L_prev) can only decay as f^k, but the sourced
// afterglow of the P22 green and blue phosphors is a heavy tail (US5825124 Table 1: G 0.95 % @ 8 ms, 0.60 % @ 16 ms: slope t^-0.66 .. -0.85), which puts 0.2-0.5 % of a flash into each of the next frames.
// MODEL (derivation and numbers in REPORT_persist.md): energy of one flash per frame window k = 1, 2, ...: f1 = 1 - S1 (own window), f_k = S1 (1 - r) r^(k-2) (k >= 2); sum = 1 (energy conserved, a static image reads exactly the drive).
//   S1 = energy still to come one frame (16.67 ms) after the flash, r = S(2T)/S(T) = 2^-p per colour. Emitted light of window n: L_n = f1 E_n + T_n, with the tail state T_n = F2 E_(n-1) + r T_(n-1), F2 = S1 (1 - r).
//   This pass keeps T (clean, linear, tube-RGB, unclamped float; no matrix, no grain, no clamp), E_(n-1) = the previous frame's beam picture (ElectronPassFeedback, same glass coordinate). The Chroma pass adds T to its direct emission.
// Size: the pass keeps the 1400x1080 grid of the zero-writing pass it replaces (beam core SourceSize), the tail is smooth and 0.5 % of the picture.  Constants (per colour R, G, B):
//   S1 = (4.55e-4 [pkg125 bound, was 0], 0.00584, 0.00483): T2 US5825124 Table 1 (R 0.25 % @ 8 ms, 0 % @ 16 ms: < 0.05 %, taken 0; G 0.95 / 0.60 %; B 0.90 / 0.50 %), T3 power-law interpolation 16 -> 16.67 ms with p = ln(S8/S16)/ln 2 (G 0.663, B 0.848).
//   r  = (0.200 [pkg125, was 0], 0.6316, 0.5556) = 2^-p (T3: the measured octave 8..16 ms extended by one octave; beyond that the geometric tail is a lower bound of the power law, see the report).
// PERF 2026-11-19: was R32G32B32A32_SFLOAT. T <= 0.6 % of a picture whose white is 1.0: half-float relative error 4.9e-4 of T = <= 3e-6 of white (0.0008 of an 8-bit code at mid grey, <= 0.002 code at T = 1e-3 after the encode slope); alpha 2.0 (marker) is exact in half float. Halves the pass's write, its own feedback read and the Chroma read (-36 MB/frame at 1400x1080).
#pragma format R16G16B16A16_SFLOAT
layout(push_constant) uniform Push { vec4 SourceSize; vec4 OriginalSize; vec4 OutputSize; uint FrameCount; } params;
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
// pkg194 THE TAIL AT THE CONTENT STEP.  Locked pkg141 states (c_i, r_i) were fitted at T0 = 1/60 s: S(nT0) = sum_i c_i r_i^(n-1) against the sourced power law S = S16 (t/16 ms)^-p (T2 US5825124 Table 1; p G 0.663, B 0.848).
// Each state is an exponential of FIXED time constant tau_i = -T0 / ln r_i (T3 fit): at the step T = u T0:  r_i(T) = r_i^u, and its amplitude per unit time is unchanged: c_i(T) = c_i r_i(T) / r_i.
// The first-window share must equal the sourced S(T) exactly (energy conserved: a static image reads the drive), S1(T) = S1(T0) u^-p; the FASTEST state (G1, B1) absorbs the difference, states 2 and 3 are untouched.
// Measured against the power law over 1 s (tools194/tail_ref2.py): max error G 3.9 % / B 5.7 % at 50-75 Hz (locked fit at 60 Hz: 3.4 % / 5.0 %), first window exact.  Red (single exponential): c = r = r0^u.  u = 1 returns the locked constants.
void s194_tail(float u, out vec4 c, out vec4 r, out vec3 cb, out vec3 rb) {
    const vec4 C0 = vec4(0.003058441, 0.002984443, 0.001904439, 0.001407908);   // (G1, B1, G2, B2)
    const vec4 R0 = vec4(0.3841838,   0.3532055,   0.8657337,   0.8521044);
    const vec3 C3 = vec3(0.000876916, 0.000437526, 3.79351e-06);                 // (G3, B3, R)
    const vec3 R3 = vec3(0.9859002,   0.9815625,   3.79351e-06);
    r  = pow(R0, vec4(u));   rb = pow(R3, vec3(u));
    c  = C0 * (r / R0);      cb = C3 * (rb / R3);
    vec2 s10 = C0.xy + C0.zw + C3.xy;                                            // S1 at T0 (G, B) = the sum of the three states
    vec2 s1  = s10 * pow(vec2(u), -log2(vec2(0.95, 0.90) / vec2(0.60, 0.50)));
    c.xy = s1 - c.zw - cb.xy;
}
#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;
layout(location = 1) flat out vec4 vK4;   // amplitude per state, TAIL_SCALE c_i (1 - r_i)
layout(location = 2) flat out vec4 vR4;   // r_i
layout(location = 3) flat out vec3 vK3;
layout(location = 4) flat out vec3 vR3;
void main() {
    gl_Position = global.MVP * Position; vTexCoord = TexCoord;
    vec4 c4, r4; vec3 c3, r3; s194_tail(s194_u(), c4, r4, c3, r3);   // per vertex (4 per pass), not per pixel
    vK4 = 4096.0 * c4 * (vec4(1.0) - r4); vR4 = r4; vK3 = 4096.0 * c3 * (vec3(1.0) - r3); vR3 = r3;
}
#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 1) flat in vec4 vK4;
layout(location = 2) flat in vec4 vR4;
layout(location = 3) flat in vec3 vK3;
layout(location = 4) flat in vec3 vR3;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 1) uniform sampler2D ElectronPassFeedback;
layout(set = 0, binding = 2) uniform sampler2D BeamGridPassFeedback;
// pkg125: no hard zero. Red (Y2O2S:Eu): table 0.25 % @ 8 ms, '0' (< 0.05 %) @ 16 ms = a detection limit, not zero. UPPER BOUND taken (T3): S16 = 5e-4, p = log2(2.5e-3/5e-4) = 2.322, r = 2^-p = 0.200,
// S(16.67 ms) = 5e-4 (16.67/16)^-p = 4.55e-4. The real red tail is smaller still (single-exponential fit tau ~1.3 ms gives 4e-6); the bound is the largest the source allows.
//   % of bar level: R 17.1 / 5.3 / 2.1 / 1.0, G 6.65 / 0.89 / 0.12, B 6.3 / 0.89 / 0.17; geometric fit S1 (R 0.165, G 0.0723, B 0.0679; G and B = measured excess + the sourced tail they replace, 0.58 / 0.48 %), r (0.33, 0.17, 0.17). Replaces the pkg125 red-only stand-in (S1 0.0219, r 0.57), which was read from a capture whose last frame had been
//   The shader's own recursion reproduces the single-step capture exactly (T4 pkg125 constants: measured +2.10 / 1.15 / 0.69 / 0.42 %, recursion 2.1 / 1.2 / 0.70 / 0.40 %).
// pkg137/138 PHYSICAL TAIL, continuous in time: energy of one flash still to come one frame period T after the excitation, per phosphor, T2 US5825124 Table 1 (Sony, standard P22):
//   R Y2O2S:Eu 0.25 % @ 8 ms, < 0.05 % @ 16 ms: a single exponential through the 8 ms point, tau_R = 8 ms / ln(400) = 1.335 ms (T3; it satisfies the 16 ms bound: 3.8e-6 at 16.67 ms; this replaces the pkg125 upper bound 4.55e-4), S(T) = exp(-T/tau), r = S(2T)/S(T) = exp(-T/tau);
//   G ZnS:Cu,Al 0.95 % @ 8 ms, 0.60 % @ 16 ms; B ZnS:Ag 0.90 % @ 8 ms, 0.50 % @ 16 ms: a power law S = S16 (t/16 ms)^-p, p = log2(S8/S16) (T3), r = 2^-p whatever T is.
//   T = 1000 / fps ms (pkg137 took fps from a parameter VCRT_FPS, removed in pkg138; the signal's own vertical frequency; RetroArch does not give the frame rate to shaders, so it is a parameter, default 60 = the constants of pkg125 to 0.1 %: G 0.00584, B 0.00483).
// pkg138: the physical tail is the only tail (VCRT_TAILS and VCRT_FPS are gone). Frame period T = 1/60 s (RetroArch presents at the core rate; arcade boards of these tubes run 59-60 Hz).
// Per-phosphor constants evaluated at T = 16.667 ms from the expressions above (R: exp(-T/tau_R); G/B: S16 (T/16 ms)^-p, r = 2^-p).
// pkg141 MULTI-FRAME POWER-LAW TAIL, states 1 and 2 of 3 for G and B (full resolution, half float). WHY: the remaining energy of ZnS:Cu,Al (G) and ZnS:Ag (B) after a flash is a power law
//   S(t) = S16 (t / 16 ms)^-p  (T2 US5825124 Table 1 at 8 and 16 ms: p = log2(S8/S16) = 0.663 G, 0.848 B; T3 = the measured octave continued), which one geometric state cannot follow (pkg139: heavy in frames 3-5, under the power law from
//   frame ~8 on, zero by frame 20, where the 8-bit encode still shows 0.005 % of white as code 3). It is carried by THREE exponential states per colour, each a recursion on the previous beam picture E:
//   T_i,n = c_i (1 - r_i) E_(n-1) + r_i T_i,(n-1),  S(nT) = sum_i c_i r_i^(n-1),  sum_i c_i = S1 (energy conserved EXACTLY: a static image reads the drive; first-window share 1 - S1).
//   (c_i, r_i): least squares on S(nT), n = 1..60 frames (1 s) at T = 1/60 s, relative error, n = 1 and 2 pinned: max error 3.4 % (G) / 5.0 % (B) of the remaining energy, per-frame shares within 10 % of the power law (<= code 1). Fit: tools_pkg141/fit3.py.
//   This pass: states 1 and 2 -> (G1, B1, G2, B2). TailPassB (vcrt_persist_tail_b.slang, quarter-pixel-count texture) keeps state 3 (r ~0.98, the 1-second tail, structure-free at <= 0.001 %), the red tail and the marker.
//   STORAGE: half float holds SCALE x T, SCALE = 4096 (the Chroma pass divides it out). Unscaled, a half-float state decays into the subnormal range and STALLS where (1 - r) T < half an ulp (6e-8 / 2), leaving a permanent ghost
//   (r 0.986: 2e-6 = code 1 on black); scaled, the stall is below 1e-9 of white. Range: 4096 x 0.003 x E up to E = 5000.
// G c = (0.003058441, 0.001904439, 0.000876916), r = (0.3841838, 0.8657337, 0.9859002);  B c = (0.002984443, 0.001407908, 0.000437526), r = (0.3532055, 0.8521044, 0.9815625).
const float TAIL_SCALE = 4096.0;
const vec4 TAIL_C = vec4(0.003058441, 0.002984443, 0.001904439, 0.001407908);   // (G1, B1, G2, B2)
const vec4 TAIL_R = vec4(0.3841838,   0.3532055,   0.8657337,   0.8521044);
void main() {
    vec3 e = max(texture(ElectronPassFeedback, vTexCoord).rgb, vec3(0.0));
    vec4 t_prev = max(texture(BeamGridPassFeedback, vTexCoord), vec4(0.0));
    FragColor = vK4 * vec4(e.g, e.b, e.g, e.b) + vR4 * t_prev;   // pkg194: constants at the content step (u = 1: TAIL_SCALE TAIL_C (1 - TAIL_R) and TAIL_R of pkg193b)
}

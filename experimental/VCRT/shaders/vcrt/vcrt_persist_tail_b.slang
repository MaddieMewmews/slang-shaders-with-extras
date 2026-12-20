#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// pkg141 MULTI-FRAME POWER-LAW TAIL, state 3 of 3 (G3, B3) + the red tail + the marker. See vcrt_persist_tail.slang for the model. Runs on a coarse grid (scale 700 x 540 = a quarter of the pixels of the 1400 x 1080 tail grid): state 3
// (G c 0.000877 r 0.9859, B c 0.000438 r 0.9816) carries at most 0.0012 % of a flash per frame, its structure is below one 8-bit code, so the scanline detail is not needed and the pass costs a quarter of the bandwidth. The coarse texel
// centre sits between four texels of the 1400-wide beam picture: the bilinear read is their box average (energy conserved). Red (Y2O2S:Eu, 3.8e-6, r = 3.8e-6, no memory) rides here as well.
// Half float holding SCALE x T (SCALE 4096, see vcrt_persist_tail.slang: no subnormal stall). ALPHA = 2.0 is the marker 'this texture is a tail state' (the Chroma pass falls back to the one-pole carry without it).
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
layout(set = 0, binding = 2) uniform sampler2D TailPassBFeedback;
const float TAIL_SCALE = 4096.0;
const vec3 TAIL_C = vec3(0.000876916, 0.000437526, 3.79351e-06);   // (G3, B3, R)
const vec3 TAIL_R = vec3(0.9859002,   0.9815625,   3.79351e-06);
void main() {
    vec3 e = max(texture(ElectronPassFeedback, vTexCoord).rgb, vec3(0.0));
    vec3 t_prev = max(texture(TailPassBFeedback, vTexCoord).xyz, vec3(0.0));
    FragColor = vec4(vK3 * vec3(e.g, e.b, e.r) + vR3 * t_prev, 2.0);   // pkg194: constants at the content step
}

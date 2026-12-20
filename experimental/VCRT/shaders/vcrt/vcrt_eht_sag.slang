#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// pkg195 STAGE 2 OF THE EHT (final-anode) SAG: THE RESERVOIR, SOLVED ALONG THE FIELD.   Output 259 x 1 (RGBA32F).
//
// PHYSICS.  The final anode is a capacitor (the aquadag coating, C = 5-10 nF, T2 repairfaq) charged through the flyback's output impedance R_out.  The beam current I(t) discharges it while a line is written and the supply
// recharges it through R_out, so the anode voltage lags the load with  tau = R_out C:
//        d D / dt = ( S A(t) - D ) / tau ,      D = (V_open - V_a) / V0   (the fractional drop of the anode voltage),
//        S A(t) = R_out I(t) / V0  = the drop the instantaneous current would settle at.
// Calibration (T2, Sencore Tech Tip 195: a healthy monitor's EHT drops at most 3 % black -> full white, a DC average over the whole field period): s = EHT_DROP = 3 % is the AVERAGE drop of a full white field, and the beam draws
// that current only while the picture is being scanned (the duty D_ref = 240 lines x 59.94 Hz / 15 734 Hz = 0.9143 of the field at the 15 kHz timing), so the instantaneous settle level of a white line is S = s / D_ref = 3.28 %.
// tau = EHT_TAU = 4.7 ms (R_out about 658 kOhm = 3 % of 28.5 kV at 1.3 mA, T3; C 5-10 nF, T2; tau 3.3-6.6 ms = 52-103 lines at 15.7 kHz).  The stage is a first-order low pass, solved EXACTLY over each bin (no Euler error):
//        bin width dt = T_active / 256,  a = exp(-dt / tau),  D_{r+1} = a D_r + S A_r (1 - a),   D at the middle of bin r:  D_mid(r) = a^0.5 D_r + S A_r (1 - a^0.5).
// The beam is blanked for the rest of the field (vertical retrace + blanking, T_blank = 1/f - T_active): no load, the reservoir recovers, D falls by exp(-T_blank / tau).  D_0 of this field = D_R of the previous field x exp(-T_blank/tau):
// the previous field's end state is read back (EhtSagPassFeedback texel 256), so the sag is CAUSAL: a bright band draws the voltage down for the following 50-100 lines, and a dark gap lets it recover.
// T_active = n / f_H from the same scan timing as pkg193 (f_H 15 734 / 24 390 / 31 500 Hz by sync class, n = lines per field, half the picture when interlaced), f = the content field rate (pkg194: FIELD_HZ, else OriginalFPS, else 59.94).
// If the detected line rate cannot fit the lines into a field (T_active > 0.96 / f: e.g. a 480-line progressive picture on the 24 kHz class) the line rate is taken as the one that makes the duty D_ref (31.5 kHz class).
//
// OUTPUT  texel i = 0..255   R = D_mid(i) (the drop while bin i is being written, a fraction of V0)
//         texel 256          R = D_R, the state at the end of the picture (fed back into the next field)
//         texel 257          R = the LOAD-WEIGHTED mean of D over the field (sum A_i D_mid(i) / sum A_i): the reference state the light of the chain is calibrated at, G = mean A
//         texel 258          R = the field-rate (Talbot-Plateau) gain f / 59.94 (1 at the 59.94 Hz default), G = duty T_active f, B = f
// Flat white (NTSC 15 kHz): the drop climbs from 0.75 S at the top (after the blanking recovery) to S at the bottom; the mean over the field is 1.008 s.
#pragma format R32G32B32A32_SFLOAT
#pragma parameter CHASSIS_SYNC      "Chassis Sync: 0 Auto, 1 15k, 2 24k, 3 31k (Astro 3 = mod)" 0.0000  0.00 3.00 1.00
#pragma parameter CHASSIS_PROFILE   "Chassis: 0 Nanao MS9-29, 1 Sony KV-32XBR48, 2 Eizo MS-2931" 0.0000  0.00 2.00 1.00
#pragma parameter FIELD_HZ "Field rate Hz (0 = core fps if known, else 59.94)" 0.0 0.0 75.0 0.01
#pragma parameter EHT_DROP "EHT sag: drop of a full white field, % of V0 (0 = off)" 3.0 0.0 8.0 0.1
#pragma parameter EHT_TAU "EHT sag: aquadag reservoir time constant, ms" 4.7 1.0 12.0 0.1
layout(push_constant) uniform Push { vec4 SourceSize; vec4 OriginalSize; vec4 OutputSize; uint FrameCount; float CHASSIS_SYNC; float CHASSIS_PROFILE; float FIELD_HZ; float EHT_DROP; float EHT_TAU; } params;
layout(std140, set = 0, binding = 0) uniform UBO { mat4 MVP;
#ifdef _HAS_FRAMETIME_UNIFORMS
	float OriginalFPS;
#endif
} global;
#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;
void main() { gl_Position = global.MVP * Position; vTexCoord = TexCoord; }
#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 2) uniform sampler2D EhtLoadPass;
layout(set = 0, binding = 3) uniform sampler2D EhtSagPassFeedback;
const float D_REF = 0.9143;   // 240 lines x 59.94 Hz / 15 734 Hz: the active share of the field at which the 3 % full-white drop is stated
void main()
{
	int i = int(floor(vTexCoord.x * 259.0));
	vec4 hd = texelFetch(EhtLoadPass, ivec2(256, 0), 0);
	float lines = max(hd.x, 2.0);
	bool  ib    = hd.y > 0.5;
	// scan timing: the same sync-class and line-rate decision as the beam pass (pkg193 s193_init)
	float s_auto  = ib ? 1.0 : (1.0 + smoothstep(290.0, 302.0, lines) + smoothstep(394.0, 406.0, lines) * ((params.CHASSIS_PROFILE > 1.5) ? 1.0 : 0.0));
	float eff     = (params.CHASSIS_SYNC < 0.5) ? s_auto : params.CHASSIS_SYNC;
	float fh      = mix(15734.0, mix(24390.0, 31500.0, clamp(eff - 2.0, 0.0, 1.0)), clamp(eff - 1.0, 0.0, 1.0));
	float fps     = params.FIELD_HZ;
#ifdef _HAS_FRAMETIME_UNIFORMS
	if (fps < 1.0) fps = global.OriginalFPS;
#endif
	fps = (fps > 20.0 && fps < 130.0) ? fps : 59.94;
	float n       = ib ? 0.5 * lines : lines;
	if (n / fh > 0.96 / fps) fh = n * fps / D_REF;     // the lines cannot fit at this line rate: the monitor is running the line rate that does
	float act     = n / fh;                              // seconds the picture is being scanned
	float tb      = max(1.0 / fps - act, 0.0);           // seconds of blanking (no beam)
	float tau     = max(params.EHT_TAU, 0.1) * 1e-3;
	// 1 - exp(-x) by its series (x <= 0.1 for every setting): the difference of two numbers near 1 loses 3 digits in a hardware exp(), the series does not
	float xb      = act / (256.0 * tau);
	float om      = xb * (1.0 - 0.5 * xb * (1.0 - (1.0 / 3.0) * xb * (1.0 - 0.25 * xb * (1.0 - 0.2 * xb * (1.0 - (1.0 / 6.0) * xb)))));   // 1 - a
	float xh      = 0.5 * xb;
	float omh     = xh * (1.0 - 0.5 * xh * (1.0 - (1.0 / 3.0) * xh * (1.0 - 0.25 * xh * (1.0 - 0.2 * xh * (1.0 - (1.0 / 6.0) * xh)))));   // 1 - a^0.5
	float a       = 1.0 - om;
	float ah      = 1.0 - omh;
	float S       = 0.01 * params.EHT_DROP / D_REF;
	float D0      = clamp(texelFetch(EhtSagPassFeedback, ivec2(256, 0), 0).r, 0.0, 0.5) * exp(-tb / tau);
	if (i >= 258) { FragColor = vec4(clamp(fps / 59.94, 0.5, 1.5), act * fps, fps, 1.0); return; }
	if (i < 256) {
		float D = D0;
		for (int k = 0; k < i; ++k) D = D * a + S * texelFetch(EhtLoadPass, ivec2(k, 0), 0).r * om;
		float Ai = texelFetch(EhtLoadPass, ivec2(i, 0), 0).r;
		FragColor = vec4(D * ah + S * Ai * omh, Ai, 0.0, 1.0);
		return;
	}
	float D = D0, sw = 0.0, swd = 0.0, sd = 0.0;
	for (int k = 0; k < 256; ++k) {
		float A  = texelFetch(EhtLoadPass, ivec2(k, 0), 0).r;
		float Dm = D * ah + S * A * omh;
		sw += A; swd += A * Dm; sd += Dm;
		D = D * a + S * A * om;
	}
	// texel 256: end state; texel 257: load-weighted mean drop (the plain mean when the field is black: no light then, the value is not used)
	FragColor = (i == 256) ? vec4(D, 0.0, 0.0, 1.0) : vec4((sw > 1e-5) ? swd / sw : sd * (1.0 / 256.0), sw * (1.0 / 256.0), 0.0, 1.0);
}

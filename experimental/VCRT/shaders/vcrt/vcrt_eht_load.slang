#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// pkg195 STAGE 1 OF THE EHT (final-anode) SAG: THE BEAM CURRENT OF EACH SCAN LINE.
// The final-anode supply is a reservoir (the aquadag capacitance) that the beam draws down while a line is being written, so what matters is the current of THIS line in the order the lines are scanned.
// Output 258 x 1 (RGBA32F):
//   texel i = 0..255   R = A_i = the mean beam current of scan-line bin i, in units of the full-field-white current (1 = a white line; ABL-limited, because CathodeSrc already carries the chassis gain).
//                      Bin i is the part of the picture (i / 256 .. (i + 1) / 256) along the scan (top to bottom; left to right in TATE).  A bin holds one source line, or the mean of several lines when the picture has more than 256 lines;
//                      on an interlaced picture the bin holds the mean of the line pair (the two fields drawn at the same height).
//   texel 256          R = number of scan lines of the picture, G = 1 when interlaced.  (Read by vcrt_eht_sag.slang, which needs the line count and the interlace decision for the scan timing.)
// A = (R + G + B) / 3 of CathodeSrc = the same quantity the beam pass writes in its alpha channel (ElectronPass.a, the per-line payload; both are the mean of the amplified linear gun light), so this is the load the old frame-mean
// measured, now resolved in time.  Capped at 1 as the old measure was (hv_load was clamped to 1: a white field is the T2 reference of the 3 % droop).
#pragma format R32G32B32A32_SFLOAT
#pragma parameter TATE              "          Tube turned 90 deg (TATE)" 0.0 0.0 1.0 1.0
#pragma parameter USER_INTERLACE    "Interlace: Auto/Force Prog/Force Interlace" 0.0 0.0 2.0 1.0
layout(push_constant) uniform Push { vec4 SourceSize; vec4 OriginalSize; vec4 OutputSize; uint FrameCount; float TATE; float USER_INTERLACE; } params;
layout(std140, set = 0, binding = 0) uniform UBO { mat4 MVP; } global;
#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;
void main() { gl_Position = global.MVP * Position; vTexCoord = TexCoord; }
#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 2) uniform sampler2D CathodeSrc;
layout(set = 0, binding = 3) uniform sampler2D SignalMetaPass;
void main()
{
	int i = int(floor(vTexCoord.x * 258.0));
	ivec2 sz = textureSize(CathodeSrc, 0);
	bool tate = (params.TATE > 0.5);
	int L = max(tate ? sz.x : sz.y, 2);   // scan lines
	int W = max(tate ? sz.y : sz.x, 1);   // pixels along a line
	// the same interlace decision the beam pass makes
	bool ib = (params.USER_INTERLACE == 1.0) ? false : (params.USER_INTERLACE == 2.0) ? true : (texture(SignalMetaPass, vec2(0.5)).g < 0.35);
	if (i >= 256) { FragColor = vec4(float(L), ib ? 1.0 : 0.0, 0.0, 1.0); return; }
	float Lf = float(L);
	int r0 = int(floor(float(i) * Lf / 256.0));
	int r1 = int(floor(float(i + 1) * Lf / 256.0));
	if (r1 <= r0) { r0 = clamp(int(floor((float(i) + 0.5) * Lf / 256.0)), 0, L - 1); r1 = r0 + 1; }   // fewer than 256 lines: the bin's centre line
	if (ib) { r0 = r0 & ~1; r1 = min(((r1 + 1) & ~1), L); if (r1 <= r0) r1 = min(r0 + 2, L); }        // interlaced: whole line pairs
	r1 = min(r1, r0 + 12);
	int nx = min(W, 256);
	float acc = 0.0;
	for (int r = r0; r < r1; ++r) {
		for (int k = 0; k < nx; ++k) {
			int x = int((float(k) + 0.5) * float(W) / float(nx));
			ivec2 p = tate ? ivec2(r, x) : ivec2(x, r);
			if (p.y == 0 && p.x < 2) { if (tate) p.y = 1; else p.x = 2; }   // texels (0,0) and (1,0) of CathodeSrc carry the cut-off / pedestal metadata
			vec3 c = max(texelFetch(CathodeSrc, p, 0).rgb, vec3(0.0));
			acc += (c.r + c.g + c.b) * (1.0 / 3.0);
		}
	}
	float A = min(acc / float(max((r1 - r0) * nx, 1)), 1.0);
	FragColor = vec4(A, 0.0, 0.0, 1.0);
}

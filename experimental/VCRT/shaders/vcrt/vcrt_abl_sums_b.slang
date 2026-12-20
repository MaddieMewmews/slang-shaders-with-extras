#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// pkg182 (2026-12-05): STAGE B of the beam-current sums the chroma pass needs for the HV load and the ABL sense node (moved out of the chroma pass, where two pixels summed 2304 + 576
// ElectronPass samples serially while every other pixel waited for the pass to finish).  Output 8 x 6 texels, RG32F.  Each texel sums ITS block of the SAME point samples as before:
//   R = the 8 x 6 points of the 64 x 36 ABL grid   gp = ((gi + 0.5) / 64, (gj + 0.5) / 36),  gi in [8 bx, 8 bx + 8), gj in [6 by, 6 by + 6)    -> 48 of the 2304 points
//   (pkg195: the G channel, the 32 x 18 HV grid sums for the frame-mean HV load, is retired: the EHT drop is solved per scan line from CathodeSrc, vcrt_eht_load.slang; G = 0)
// [retired in pkg195]  G = the 4 x 3 points of the 32 x 18 HV grid    gp = ((gi + 0.5) / 32, (gj + 0.5) / 18),  gi in [4 bx, 4 bx + 4), gj in [3 by, 3 by + 3)    -> 12 of the 576 points
// each term max(ElectronPass.a, 0) read at LOD 0 with the nearest filter (filter_linear = false, exactly the sampler the chroma pass used).  Stage C (vcrt_abl_sums_c.slang) adds the 48 blocks.
#pragma format R32G32B32A32_SFLOAT
layout(push_constant) uniform Push { vec4 SourceSize; vec4 OriginalSize; vec4 OutputSize; uint FrameCount; } params;
layout(std140, set = 0, binding = 0) uniform UBO { mat4 MVP; } global;
#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;
void main() { gl_Position = global.MVP * Position; vTexCoord = TexCoord; }
#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 3) uniform sampler2D ElectronPass;
void main()
{
	ivec2 b = ivec2(floor(vTexCoord * vec2(8.0, 6.0)));
	float acc_abl = 0.0;
	for (int j = 0; j < 6; ++j) {
		for (int i = 0; i < 8; ++i) {
			vec2 gp = (vec2(float(b.x * 8 + i), float(b.y * 6 + j)) + 0.5) / vec2(64.0, 36.0);
			acc_abl += max(textureLod(ElectronPass, gp, 0.0).a, 0.0);
		}
	}
	FragColor = vec4(acc_abl, 0.0, 0.0, 0.0);
}

#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// pkg179 (2026-12-05): ONE LEVEL OF THE VEIL PREFILTER. Area average (box) of the previous pass over the footprint of one output texel, in linear light; the output is 1/2 of the source size, so each level is a
// 2 x 2 box of the one before (VeilPass -> VeilL1 -> VeilL2 -> VeilL3 = 2, 4, 8 veil texels). Used by vcrt_veil_field_law1.slang so each stray-light ring is sampled from a copy whose texel equals the tap spacing
// (alias-free quadrature of a thin bright source). Explicit passes instead of GPU mip-maps: mip generation of float render targets is driver dependent (measured on the bench: -80 % energy). Pure average, no other maths.
layout(push_constant) uniform Push
{
	vec4 SourceSize;
	vec4 OriginalSize;
	vec4 OutputSize;
	uint FrameCount;
} params;
layout(std140, set = 0, binding = 0) uniform UBO { mat4 MVP; } global;
#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;
void main() { gl_Position = global.MVP * Position; vTexCoord = TexCoord; }
#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 2) uniform sampler2D Source;
void main()
{
	vec2  fp = params.SourceSize.xy * params.OutputSize.zw;                    // footprint of one output texel, in source texels (about 2)
	ivec2 n  = ivec2(clamp(floor(fp + 0.5), vec2(1.0), vec2(4.0)));            // taps per axis, spacing fp / n (about 1 source texel: each bilinear tap lands on a texel centre)
	vec3  acc = vec3(0.0);
	for (int j = 0; j < 4; ++j) {
		if (j >= n.y) break;
		for (int i = 0; i < 4; ++i) {
			if (i >= n.x) break;
			vec2 f = (vec2(float(i), float(j)) + 0.5) / vec2(n);
			acc += textureLod(Source, vTexCoord + (f - 0.5) * fp * params.SourceSize.zw, 0.0).rgb;
		}
	}
	FragColor = vec4(acc / float(n.x * n.y), 0.0);
}

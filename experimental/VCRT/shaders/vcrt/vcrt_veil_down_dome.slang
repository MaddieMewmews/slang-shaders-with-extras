#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// STANDINS item 3 (2026-11-21, LAW1 *_OURS presets only; vcrt_veil_down.slang itself is untouched): identical downsample, plus ALPHA = the mean of the shadow-mask thermal state (VeilFieldFeedback.a, see vcrt_veil_field_law1.slang), computed by ONE fragment
// (texel 0,0: the full 90 x 67 sum, like the HV load texel of the Chroma pass) and read back by vcrt_output.slang with a texelFetch of that texel (bimetal supports compensate the uniform part of the mask expansion: only h - mean matters).
// V40 rev 6 (2026-10-30): VEIL DOWNSAMPLE. Box-averages the Chroma output (the display-linear beam picture) into a 1/32-viewport texture (about 6 mm of glass per texel, 120 x 67 at 4K),
// so the glass veil in deconvergence.slang can read its 40 mm and 80 mm boxes from the mip chain of THIS tiny texture instead of mip-mapping the whole 1400 x 2160 float picture every frame.
// Taps are bilinear at <= 2 source texels spacing across the output texel's footprint, so the average is a box (no gaps for any source size). Pure average in linear light; no other maths.
layout(push_constant) uniform Push
{
	vec4 SourceSize;
	vec4 OriginalSize;
	vec4 OutputSize;
	uint FrameCount;
} params;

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
layout(set = 0, binding = 3) uniform sampler2D VeilFieldFeedback;   // previous frame of the veil-field pass (feedback15 = true): .a = mask thermal state

void main()
{
	vec2  fp = params.SourceSize.xy * params.OutputSize.zw;                 // footprint of one output texel, in source texels
	// rev 15g: tap spacing per axis = half the period of the finest periodic structure the beam picture carries on that axis (Nyquist for its fundamental):
	// vertical = the scan-line pitch SourceSize.y / OriginalSize.y rows (9 at 224 lines on 2016 rows), horizontal = the source-pixel pitch SourceSize.x / OriginalSize.x (4.375).
	// Spacing was a fixed 2 texels (the bilinear footprint) = 4.5 samples per line. floor(P / 2) is 4 rows at 224 lines, 2 rows at >= 480 lines, 2 columns at <= 466 px.
	vec2  sp = clamp(floor(0.5 * params.SourceSize.xy / params.OriginalSize.xy), vec2(2.0), vec2(8.0));
	ivec2 n  = ivec2(clamp(ceil(fp / sp), vec2(1.0), vec2(32.0)));            // taps per axis (spacing <= sp source texels)
	vec3  acc = vec3(0.0);
	for (int j = 0; j < 32; ++j) {
		if (j >= n.y) break;
		for (int i = 0; i < 32; ++i) {
			if (i >= n.x) break;
			vec2 f = (vec2(float(i), float(j)) + 0.5) / vec2(n);             // 0..1 across the footprint
			acc += textureLod(Source, vTexCoord + (f - 0.5) * params.OutputSize.zw, 0.0).rgb;
		}
	}
	float hmean = 0.0;
	if (vTexCoord.x < params.OutputSize.z && vTexCoord.y < params.OutputSize.w) {
		ivec2 hs = textureSize(VeilFieldFeedback, 0);
		float hacc = 0.0;
		for (int hj = 0; hj < hs.y; ++hj)
			for (int hi = 0; hi < hs.x; ++hi) hacc += texelFetch(VeilFieldFeedback, ivec2(hi, hj), 0).a;
		hmean = hacc / float(hs.x * hs.y);
	}
	FragColor = vec4(acc / float(n.x * n.y), hmean);
}

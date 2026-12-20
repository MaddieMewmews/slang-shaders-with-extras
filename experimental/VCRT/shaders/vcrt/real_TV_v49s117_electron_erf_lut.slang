#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// ===== s117 ELECTRON ERF TABLE: erf(x) on x in [-4, 4], N samples (the pass width), value in .r =====
// The raster pass evaluates 18 pixel-footprint erf pairs per output pixel (3 guns x 3 lines x 2 edges). erf is a pure function of one variable, so it is tabulated once per frame
// (2048 texels) and read back with the sampler's linear interpolation: error <= (8/2047)^2/8 * max|erf''| = 1.9e-6, against 1.5e-7 of the A&S 7.1.26 formula the table is built from.
// Texel i holds erf(-4 + 8 i / (N - 1)); the reader maps x to the coordinate ((x + 4) / 8 * (N - 1) + 0.5) / N, so no border texel is ever blended.
#pragma format R32_SFLOAT
layout(push_constant) uniform Push { vec4 OutputSize; } params;
layout(std140, set = 0, binding = 0) uniform UBO { mat4 MVP; } global;

#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;
void main() { gl_Position = global.MVP * Position; vTexCoord = TexCoord; }

#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;

// Abramowitz & Stegun 7.1.26 (max error 1.5e-7): the same function as ElectronPass s116
float erf_approx(float x) {
    float t = 1.0 / (1.0 + 0.3275911 * abs(x));
    float poly = t * (0.254829592 + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))));
    return sign(x) * (1.0 - poly * exp(-x * x));
}

void main() {
    float n = params.OutputSize.x;
    float i = floor(vTexCoord.x * n);
    FragColor = vec4(erf_approx(-4.0 + 8.0 * i / (n - 1.0)), 0.0, 0.0, 1.0);
}

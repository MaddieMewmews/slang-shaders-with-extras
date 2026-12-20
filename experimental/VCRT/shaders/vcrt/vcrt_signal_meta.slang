#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
//   alpha constants are consumed, and they are the only thing this pass writes (RGB = 0):
//     (pkg201: every texel) .r = 1 / SIGNAL_GAMMA   (Chroma reads it as the tube-law exponent it decodes/encodes with)
//     (pkg201: every texel) .g = 0.25 if the source is an interlaced field (source lines >= INTERLACE_LINES and INTERLACE_MODE > 0), else 1.0   (beam passes read < 0.35 as "interlaced": one line per field)
//   The interlace rule (pkg200, our wording): a frame of INTERLACE_LINES or more source lines cannot be a progressive 15 kHz signal (262.5 lines per field at 59.94 Hz, 312.5 at 50 Hz, T1 NTSC / PAL line standards) and is flagged as an interlaced field; INTERLACE_MODE 0 turns the flag off. 25-31 kHz progressive arcade / VGA modes (up to 400 lines) stay below the default trigger of the presets (400).
// PHYSICS: the signal is a voltage. SignalPass keeps the code value (a drive voltage). The single gun law (empirical light-vs-drive power law, exponent 2.5, T2 Poynton 2.35-2.55; not Child-Langmuir, LAW1 = 1, LAW_A1 = LAW_A2 = 2.5) is applied exactly once, in the Cathode pass
//   (post_linearize_cathode_emission_s143_phys.slang), not here. SIGNAL_GAMMA is therefore not a decode of the signal in this chain; it is the exponent the downstream passes were told to use for their own encode/decode pairs.
// Output size = source size (scale_type source 1.0), RGBA32F as before (pass 6 had float_framebuffer).
layout(push_constant) uniform Push { vec4 OriginalSize; vec4 OutputSize; uint FrameCount; float SIGNAL_GAMMA; float INTERLACE_LINES; float INTERLACE_MODE; float VCRT_WINDOW_LINES; } params;
layout(std140, set = 0, binding = 0) uniform UBO { mat4 MVP; } global;
#pragma parameter SIGNAL_GAMMA "          Signal gamma (exponent of the input code)" 2.4 1.0 5.0 0.05
#pragma parameter INTERLACE_LINES "          Treat as interlaced from this many source lines" 375.0 0.0 800.0 25.0
#pragma parameter VCRT_WINDOW_LINES "          Visible window, lines of a 240 raster (0 whole)" 0.0 0.0 248.0 1.0
#pragma parameter INTERLACE_MODE "          Interlace detection (0 off, 1 on)" 1.0 0.0 5.0 1.0
#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;
void main() { gl_Position = global.MVP * Position; vTexCoord = TexCoord; }
#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 2) uniform sampler2D Original;
void main()
{
	// pkg248 CORE SIGNAL: the emulator core knows what the console is scanning out; it writes that into the alpha byte of the first pixel of the frame
	// (0x33 progressive, 0x55 / 0xAA field 0 / field 1 of an interlaced pair, delivered one field per frame at the field's own line count). A frame
	// without a token (alpha anything else) falls back to the old line-count rule below.
	float a = texelFetch(Original, ivec2(0, 0), 0).a * 255.0;
	bool tok_prog  = abs(a - 51.0)  < 0.5;
	bool tok_f0    = abs(a - 85.0)  < 0.5;
	bool tok_f1    = abs(a - 170.0) < 0.5;
	bool core_field = tok_f0 || tok_f1;
	float il_by_lines = (params.INTERLACE_LINES <= params.OriginalSize.y && params.INTERLACE_MODE > 0.5) ? 0.25 : 1.0;
	float il_flag = (tok_prog || core_field) ? 1.0 : il_by_lines;   // a field frame is scanned like a progressive 15 kHz picture (one line per source line); only its half-line shift differs
	float field_code = core_field ? (tok_f1 ? 0.75 : 0.25) : 0.5;
	FragColor = vec4(1.0 / params.SIGNAL_GAMMA, il_flag, field_code, params.VCRT_WINDOW_LINES);   // pkg201: one value per pass, read at the centre: .r = 1 / SIGNAL_GAMMA, .g = interlace flag, .b = field shift code (pkg248: 0.25 / 0.75 field 0 / 1 signalled by the core, 0.5 none)
}

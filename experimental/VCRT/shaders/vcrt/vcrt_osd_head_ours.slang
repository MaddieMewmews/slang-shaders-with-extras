#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// at the very top of the shader parameters menu under a [ VCRT ] title. pkg267 ordering (menu order only, no value or maths change): CHASSIS, TONE / VIDEO, WHITE BALANCE, SIGNAL, BEAM, GEOMETRY / CONVERGENCE, DEFLECTION BOARD, MASK, MASK ON GLASS, YOUR DISPLAY, DESIGNER (the OSD lists parameters in first-declaration order across passes). Every #pragma line below is
// character-identical to the one in the pass that uses the parameter (RetroArch requires that). No values or maths change.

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
	float CHASSIS_BRIGHT_V;
} global;


#pragma parameter bogus_vcrt_vcrt "[ VCRT ]:" 0.0 0.0 1.0 1.0
#pragma parameter bogus_vcrt_vcrt_chassis "[ VCRT CHASSIS ]:" 0.0 0.0 1.0 1.0
#pragma parameter CHASSIS_PROFILE   "Chassis: 0 Nanao MS9-29, 1 Sony KV-32XBR48, 2 Eizo MS-2931" 0.0000  0.00 2.00 1.00
#pragma parameter CHASSIS_SYNC      "Chassis Sync: 0 Auto, 1 15k, 2 24k, 3 31k (Astro 3 = mod)" 0.0000  0.00 3.00 1.00
#pragma parameter TATE "          Tube turned 90 deg (TATE)" 0.0 0.0 1.0 1.0
#pragma parameter bogus_vcrt_vcrt_tone_video "[ VCRT TONE / VIDEO ]:" 0.0 0.0 1.0 1.0
#pragma parameter CHASSIS_CONTRAST_V "Remote Board: Contrast (VR283) volts" 7.19 3.67 10.0 0.01
#pragma parameter CHASSIS_BRIGHT_V "Remote Board: Brightness (VR284) cathode volts" 0.0 -90.0 35.0 0.1
#pragma parameter NANAO_SUBCON    "Remote Board: Sub-Contrast (VR204) dB" 0.0 -12.0 12.0 0.1
#pragma parameter CHROMA_GAIN "          Colour control (chroma gain, chassis colour knob)" 1.0 0.0 2.0 0.05
#pragma parameter VCRT_ABL "Chassis: ABL (Beam Limiter) 0 Off 1 CRT" 1.0 0.0 1.0 1.0
#pragma parameter VCRT_WP  "White 0 D65 1 D55 2 D75 3 D93 4 MS9-29 5 MS9-29w 6 MS2931 7 xy" 0.0 0.0 7.0 1.0
#pragma parameter bogus_vcrt_vcrt_white_balance "[ VCRT WHITE BALANCE ]:" 0.0 0.0 1.0 1.0
#pragma parameter NANAO_R_GAIN_V "Remote Board: R Input Gain (VR280) volts" 4.40 2.53 5.63 0.01
#pragma parameter NANAO_G_GAIN_V "Remote Board: G Input Gain (VR281) volts" 4.40 2.53 5.63 0.01
#pragma parameter NANAO_B_GAIN_V "Remote Board: B Input Gain (VR282) volts" 4.40 2.53 5.63 0.01
#pragma parameter NANAO_R_CUTOFF_V "Chassis: R Cut-off / Bias (VR201) cathode volts" 0.0 -15.0 15.0 0.1
#pragma parameter NANAO_G_CUTOFF_V "Chassis: G Cut-off / Bias (VR202) cathode volts" 0.0 -15.0 15.0 0.1
#pragma parameter NANAO_B_CUTOFF_V "Chassis: B Cut-off / Bias (VR203) cathode volts" 0.0 -15.0 15.0 0.1
#pragma parameter bogus_vcrt_vcrt_signal "[ VCRT SIGNAL ]:" 0.0 0.0 1.0 1.0
#pragma parameter INTERLACE_MODE "          Interlace detection (0 off, 1 on)" 1.0 0.0 5.0 1.0
#pragma parameter USER_INTERLACE    "Interlace: Auto/Force Prog/Force Interlace" 0.0 0.0 2.0 1.0
#pragma parameter INTERLACE_LINES "          Treat as interlaced from this many source lines" 375.0 0.0 800.0 25.0
#pragma parameter FIELD_HZ "Field rate Hz (0 = core fps if known, else 59.94)" 0.0 0.0 75.0 0.01
#pragma parameter MAINS_SEL "Mains hum: 0 Auto (follows field rate), 1 50 Hz, 2 60 Hz" 1.0 0.0 2.0 1.0
#pragma parameter bogus_vcrt_vcrt_beam "[ VCRT BEAM ]:" 0.0 0.0 1.0 1.0
#pragma parameter SIGMA_FLOOR       "Beam: Physical Spot/Screen-Height Ratio (chassis-specific)"     0.900  0.050 2.000 0.01
#pragma parameter HORIZ_SHARP       "Beam: Horizontal Focus" 0.26  0.02 1.50 0.01
#pragma parameter BLOOM_K           "Beam: Current-driven Spot Growth"  1.0000  0.00 3.00 0.01
#pragma parameter BLOOM_EXP         "Beam: Emission Curve"     1.5000  1.00 2.50 0.05
#pragma parameter bogus_vcrt_vcrt_geometry_convergence "[ VCRT GEOMETRY / CONVERGENCE ]:" 0.0 0.0 1.0 1.0
#pragma parameter CURV_H "          Curvature HORIZONTAL (glass sag across width)" 0.0 0.0 0.25 0.001
#pragma parameter CURV_V "          Curvature VERTICAL (glass sag across height)" 0.0 0.0 0.25 0.001
#pragma parameter CURV_C            "          Curvature CORNER relief (0 = sphere)"      0.2000  0.00 0.60 0.01
#pragma parameter CORNER_R "          Screen corner radius (x half-width)" 0.02 0.0 0.35 0.01
#pragma parameter VCRT_SCRH "          V40 Screen Height mm (405 = MS9-29 / MS-2931)" 405.0 200.0 700.0 0.1
#pragma parameter CONV_CENTER_MM    "Convergence: R-B error at screen centre (mm)" 0.3000 0.00 1.50 0.05
#pragma parameter CONV_CORNER_MM    "Convergence: R-B error at screen corners (mm, 0 = off)" 1.2000 0.00 3.00 0.05
#pragma parameter bogus_vcrt_vcrt_deflection_board "[ VCRT DEFLECTION BOARD ]:" 0.0 0.0 1.0 1.0
#pragma parameter GEO_HSIZE "Deflection: H Size (VR285) %" 0.0 -10.0 10.0 0.1
#pragma parameter GEO_VSIZE "Deflection: V Size (VR287) %" 0.0 -10.0 10.0 0.1
#pragma parameter GEO_HPOS "Deflection: H Position (VR286) % of width" 0.0 -5.0 5.0 0.1
#pragma parameter GEO_VPOS "Deflection: V Position (VR288) % of height" 0.0 -5.0 5.0 0.1
#pragma parameter GEO_HSLIM "Deflection: H Size Limit (H.S.LIM VR452) %" 10.0 0.0 10.0 0.1
#pragma parameter GEO_VLIN "Deflection: V Linearity (VR401) % pitch at ends" 0.0 -10.0 10.0 0.1
#pragma parameter GEO_TRAP "Deflection: Trapezoid (TRAP VR453) % size L-R" 0.0 -6.0 6.0 0.1
#pragma parameter GEO_PARA "Deflection: Parallelogram (PARA VR552) deg" 0.0 -2.0 2.0 0.05
#pragma parameter GEO_SPC "Deflection: Side Pincushion (SPC15 VR450) % bow" 0.0 -3.0 3.0 0.1
#pragma parameter GEO_TILT "Yoke: Tilt (mechanical) deg" 0.0 -2.0 2.0 0.05
#pragma parameter VCRT_WINDOW_LINES "          Visible window, lines of a 240 raster (0 whole)" 0.0 0.0 248.0 1.0
#pragma parameter bogus_vcrt_vcrt_mask "[ VCRT MASK ]:" 0.0 0.0 1.0 1.0
#pragma parameter VCRT_MTYPE "          V40 Mask 0Delta 1Slot 2Grille" 1.0 0.0 2.0 1.0
#pragma parameter VCRT_PH "          V40 Triad Pitch H mm" 0.72 0.30 1.20 0.01
#pragma parameter VCRT_PV "          V40 Slot Pitch V mm" 0.56 0.30 1.20 0.01
#pragma parameter VCRT_BR "          V40 Slot Bridge Fraction" 0.15 0.0 0.5 0.01
#pragma parameter VCRT_STRIPE "          V40 Stripe Fill of Colour Pitch" 0.60 0.2 1.0 0.01
#pragma parameter VCRT_DOT_R "          V40 Phosphor Dot Radius mm" 0.175 0.08 0.30 0.01
#pragma parameter bogus_vcrt_vcrt_mask_on_glass "[ VCRT MASK ON GLASS ]:" 0.0 0.0 1.0 1.0
#pragma parameter VCRT_MPG "          V40 Mask Pitch Growth H-Edge" 0.125 0.0 0.5 0.01
#pragma parameter VCRT_MPGY "          V40 Mask Pitch Growth V-Edge" 0.0 -0.5 0.5 0.01
#pragma parameter VCRT_MRAD "          V40 Mask Glass Radius mm 0Flat" 0.0 0.0 20000.0 10.0
#pragma parameter VCRT_MD "          V40 Mask Glass View Distance mm 0Ortho" 0.0 0.0 10000.0 50.0
#pragma parameter VCRT_GLASS_T "          V40 Glass Faceplate Thickness mm" 13.3 6.0 25.0 0.1
#pragma parameter bogus_vcrt_vcrt_your_display "[ VCRT YOUR DISPLAY ]:" 0.0 0.0 1.0 1.0
#pragma parameter VCRT_SUBPX "    V40 Panel Layout 0Off 1RGB 2BGR 3RWBG 4RGWB 5WBGR 6BWRG" 3.0 0.0 6.0 1.0
#pragma parameter VCRT_CHROMA "          V40 Mask Colour 0RGB 1Neutral 2WOLED" 2.0 0.0 2.0 1.0
#pragma parameter VCRT_PANELH "          V40 Panel Native Height px" 2160.0 540.0 4320.0 1.0
#pragma parameter VCRT_WHITE "          Display Headroom: CRT White vs SDR Ceiling" 1.0 0.20 1.00 0.005
#pragma parameter PANEL_GAMMA "          Panel gamma (encode exponent)" 2.2 1.0 5.0 0.05
#pragma parameter VCRT_GAMMA_CAL "          V42 Panel gamma calibration pattern 0Off 1On" 0.0 0.0 1.0 1.0
#pragma parameter FPS_READOUT "Show field-rate readout (F fps, B beat Hz, T wall)" 0.0 0.0 1.0 1.0
#pragma parameter bogus_vcrt_vcrt_designer_tube_and_chassis_model "[ VCRT DESIGNER (tube and chassis model) ]:" 0.0 0.0 1.0 1.0
#pragma parameter CRT_SWING_V "Chassis: Cathode White Swing volts (cut-off to white)" 66.0 20.0 200.0 1.0
#pragma parameter CRT_CUTOFF_K "Tube: Cut-off volts per G2 volt" 0.150 0.05 0.40 0.005
#pragma parameter NANAO_G2_SCREEN_V "Chassis: Screen (G2) volts rel. to raster-off" -7.7224 -100.0 100.0 0.1
#pragma parameter LAW_A1 "PHYS: LAW1 Gun Exponent above Knee" 2.5 1.8 3.4 0.01
#pragma parameter SIGNAL_GAMMA       "          Signal gamma (exponent of the input code)"                     2.4000  1.00 5.00 0.05
#pragma parameter SAT_SCALE "Phosphor GB Saturation Scale (Eizo profile fixed 0.40)" 0.3 0.10 2.00 0.01
#pragma parameter VCRT_WPX "White point custom x (preset 7 only)" 0.3127 0.20 0.45 0.001
#pragma parameter VCRT_WPY "White point custom y (preset 7 only)" 0.3290 0.20 0.45 0.001
#pragma parameter EHT_DROP "EHT sag: drop of a full white field, % of V0 (0 = off)" 3.0 0.0 8.0 0.1
#pragma parameter EHT_TAU "EHT sag: aquadag reservoir time constant, ms" 4.7 1.0 12.0 0.1
#pragma parameter VCRT_VEILP "          V40 Glass Veil Percent" 0.66 0.0 5.0 0.05
#pragma parameter VCRT_MASK_PEAK "          V40 Mask Peak Light" 2.0 1.0 8.0 0.05
#pragma parameter VCRT_MPXMIN "          V40 Mask Min px Per Triad 0Phys" 0.0 0.0 8.0 0.1
#pragma parameter VCRT_MRES "          V40 Mask Output Height px 0Auto" 0.0 0.0 4320.0 1.0
#pragma parameter VCRT_MSCALE "          V40 Mask Whole px 0Phys 1Whole" 1.0 0.0 1.0 1.0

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

void main()
{
   vec3 v = texture(Source, vTexCoord).rgb;
   // pkg188: Brightness (VR284) is no longer added here (ahead of contrast and drive, so it scaled with both). It is a DC pedestal added in the cathode passes, after contrast (see the cathode shaders).
   FragColor = vec4(v, 1.0);
}
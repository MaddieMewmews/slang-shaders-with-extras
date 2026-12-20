#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// pkg139: ABL LOOP STATE (metadata texel 3) added; params VCRT_ABLK / FF / TH / REF / SAT / TAU. The v32v limiter comment further down describes the removed per-pixel law.
// pkg98 PERSIST CHANGE CONTROL (LAW1 only; LAW1 = 0 is bit-identical to pkg94): time phosphor rebuilt as an energy-conserving per-colour recursion on the EMITTED energy. See REPORT_persist.md. (1) f_G 0.0038 / f_B 0.0035 were the energy of the SECOND window of an isolated flash S(T)-S(2T) (slope-extended, unmeasured) but were used as the carry of a one-pole recursion (all energy still to come): corrected to the sourced S(T) at one frame (US5825124 Table 1 interpolated 16 -> 16.67 ms): G 0.584 %, B 0.483 %, R 0. (2) The one-pole recursion (L = (1-f) E + f L_prev) can only decay as f^k (frame +2 = f^2 = 3e-5 against 0.2-0.4 % measured-extrapolated): the tail beyond one frame is now a second state T (vcrt_persist_tail.slang writes it into BeamGridPass, which was a zero-writing pass): L = (1-S) E + T, T_n = F2 E_(n-1) + r T_(n-1). If that pass is not in the preset (alpha marker 2.0 absent) the one-pole form with the corrected carry is used. (3) The carry no longer sits on the dirty output texture (matrix, grain, clamp): T is clean linear tube-RGB light.
// pkg95c CHANGE CONTROL (2): under LAW1 the per-tap halation scatter gain (1 + 0.5 x beam current) is 1.0: faceplate scatter is linear in the emitted light, and the current-keyed factor made halation grow as current squared, lifting highs relative to white by 4.6 pct at code 64 down to 0.7 pct at code 224 (ablation, measured: ladder L/pure-2.5 0.955 / 0.965 / 0.982 / 0.993 at codes 64 / 128 / 192 / 224, fit 2.530 in the unclipped chain). The halation weights (LAW1_HAL_SCALE) are unchanged.
// pkg95c CHANGE CONTROL (Agent C, 2026-11-17, LAW1 only; LAW1 = 0 is bit-identical to pkg94): the phosphor-chromaticity matrix (real_chassis_gamut_matrix) now acts on the SUM of all emitted light (direct beam + glass halation) and AFTER the per-phosphor saturation knees, instead of on the direct beam only before them. WHY: the matrix maps tube-phosphor light to panel RGB, so every term of emitted light must be in tube RGB when it is summed and saturated per phosphor (a knee on G or B is a property of that phosphor, not of a post-matrix mix), and the matrix is applied once at the end; halation previously bypassed it (blue halos stayed pure tube blue). The persistence floor (read from the feedback buffer, already panel RGB) is added after the matrix. Matrix values, primaries and white point are unchanged.
// pkg85 CHANGE CONTROL: new switch HAL_LIGHT (default 0 = pkg83 exactly). 1 = the mm-scale tail/halation taps are added in DISPLAY-LIGHT (D = phosphor^V40_EXP) after the spot, instead of in the expanded signal (phosphor) domain, where the exponent 1/0.382 amplified the valley fill. Weights HAL_FT/HAL_FW are labelled STAND-IN (unsourced): chosen so the flat-field level equals the signal-domain taps ((1+0.283)^0.468 = (1+F)^1.225 -> F = 0.0975, split 0.4/0.6 as before).
// pkg95b: glass-halation weights re-based for linear light = the display-light stand-in weights over the signal-domain weights (0.0390 / 0.1133)
// pkg97 PARITY (2026-11-18): LAW1_HAL_SCALE (0.344, fitted) REMOVED. Under LAW1 the mm-scale halation taps below do not run (see the change control note at the tap block).
// pkg128 (2026-11-28, geometry only; LAW1 chain): the 405 mm screen height that was hard-coded here is now the parameter VCRT_SCRH (mm, default 405.0 = MS9-29 / MS-2931, T1: 540.8 x 405.6 mm useful screen), declared in the Chroma, VeilField and Output passes of the LAW1 chain.
//   Default 405.0: every expression is unchanged (measured pkg127 vs pkg128, donna 1080p: Astro and Aero 0 differing pixels; Blast 1 of 1,555,200 pixels by 1/255, a constant-divide rewrite; the A presets run other passes and never read this). The Sony preset sets 487.7 (KV-32XBR48: 32 in viewable 4:3, Sony operating instructions; 4:3 height = 32 x 0.6 in, T1/T2 derived).
//   Scaled with it: mm per output px (mask lattice, dot grain), mm per veil texel (stray-light kernel radii in mm). NOT scaled: the dome constants (MS9-29 mask data, 540.8 x 405.6 mm), the ABL window fraction A_W (cathode pass).
#define V40_EXP ((1.0) > 0.5 ? 1.0 : 0.381944)   // 2.2 / 2.4 / 2.4: Chroma exit exponent so that deconvergence (PANEL_GAMMA 2.2) and the panel (^2.2) cancel
// *** real_TV chroma v2f: v2d (NaN fix) + m_astro rebuilt from real data + glass tint neutralized (see inline FIX v2f comments) ***
/*
================================================================================
  [SKUNKWORKS CRT LABORATORY: UNIVERSAL ARC_ADE VIRTUAL CHASSIS PLATFORM]
  - MONITOR PARITY: Toshiba A66EAS00X Tube / Nanao MS9-29 & MS2931 Tri-Sync [15.17]
  - VERSION CONTROL: v32y CHROMA (s136h2) -- supersedes v32x. REMOVES the 25-row tone table (s135c) and the TONE_SHAPE knot table: with them the flat-field transfer lifted the dark end and dipped 40 % relative to the glass-approved s130 stack; without them the Chroma transfer is v32g (s130) exactly. KEPT: G/B saturation-knee fix (v32r), GRAIN parameter (default 0.06, v32g look), ABL_SPEC (default 0 = off). Side effect: no per-profile gun-law correction for Sony/Blast/Aero profiles.
  - V40 maskgeo EXPERIMENT (2026-11-01): grain cell coordinate follows VCRT_MGEO / VCRT_MPG / VCRT_MPGY / VCRT_MRAD exactly as deconvergence.slang Change 13 (UBO members only; the push block is unchanged and stays full at 128 bytes). Defaults: unchanged.
  - V40 rev 5 (2026-10-30, grain cell only): the dot-grain cell is now the mask lattice's own cell (VCRT_MTYPE/PH/PV, VCRT_MRES, VCRT_MPXMIN, VCRT_MWARP, TATE swap; same coordinate as deconvergence.slang). Hex-cell result is bit-identical to v32za when MTYPE = 0, MWARP = 0 and MPXMIN = 0. Mean grain unchanged.
  - VERSION CONTROL: v32v CHROMA (s136f) -- supersedes v32u. ONE change: live ABL (parameter ABL_SPEC, 1 = manual 42:21 ft-L law on the frame's own beam current hv_load); see the block after the grain line.
  - VERSION CONTROL: v32u CHROMA (s136e) -- supersedes v32r. ONE change: the grain amplitude is a parameter GRAIN (default 0.06 = v32r bit-for-bit; 0 turns it off). The s136d/v32t emitted-white (ASTRO_WHITE), red-persistence, AS and HORIZ_SHARP changes are WITHDRAWN: bench and glass show v32t 35 % darker and blue-lavender against the approved look.
  - VERSION CONTROL: v32r CHROMA (s136c) -- supersedes v32q. ONE change: the G/B phosphor-saturation knees (G 0.85, B 0.55) were inverted (k + sqrt((x-k)(1-k)) >= x below 1.0, a lift of up to +17 % in blue) and are replaced by the C1 sqrt-law f = k + (sqrt(1 + 2 (x-k)) - 1): slope 1 at the knee, always <= x. Same thresholds, R linear. Bench (flat fields, 1346x1008): grey ramp within 0.4 % of v32q, white B/G 1.076 -> 1.050, pure blue 100 % 0.968 -> 0.982 of the 2.5 law, blue 50/75 % +2.7/+2.9 % (higher).
  - VERSION CONTROL: v32h CHROMA -- supersedes v32g. COMMENT-ONLY: the C953 x R958 time-constant pairing and the cited-elsewhere note are marked unverified (ASSUMPTIONS #17). No code change (non-comment code identical to v32g).
  - VERSION CONTROL: v19 CHROMA -- halation made independent of line rate (fixed 0.1133/0.1699, the 24 kHz Astro values). v18 keyed it to sync class, so 480p got ~2x the halation of 480i. Use with Electron v49 + Cathode v11.
  - VERSION CONTROL: v15 CHROMA -- HYBRID persistence: red = the original stylised floor restored (valued warm trail), green/blue = physical carry-over (0.38% / 0.35%). Static white point preserved (comp R 1.0000, G 0.9975, B 0.9978). v14 (all-physical) superseded for look; kept as the physical reference.
  - (v14 note) persistence floors replaced by the physical INTERLACE_LINES-frame carry-over (R 0, G 0.38%, B 0.35%; US5825124 Table 1). Everything else is v13.
  - VERSION CONTROL: v13 CHROMA -- stage2_knee DISABLED (its function now lives in ElectronPass v41, evaluated on the continuous scanline profile). Use ONLY with Electron v41;
  - VERSION CONTROL: v312.28 CHROMA — REAL, STRUCTURAL FIX to halation's
    beam-current scaling, found on direct request to properly investigate
    "bloom and halation... physically incorrect and or incorrectly applied."
    Real, sourced physics (CRT Controls: Analog TV Simulator): halation is
    photons emitted by the phosphor scattering in the glass -- meaning it
    should scale from each real, local emission point, not a single,
    separate reference pixel. Confirmed the code's actual formula: each of
    16 halation taps correctly sampled its own local ElectronPass RGB, but
    then a SINGLE beam_scatter_gain scalar (derived from the CENTER
    pixel's own beam current) was applied to the whole summed
    contribution -- a bright neighboring tap's real contribution was
    scaled by the wrong pixel's brightness. Fixed: each tap now reads and
    applies its own beam current individually via a new
    halation_tap_sample() helper, before summing. v312.27 (the immediately
    preceding, real fix in this file) had no distinct header of its own --
    it was itself a same-session bugfix to v312.26 (see that entry).
  - VERSION CONTROL: v312.26 CHROMA — REAL, CONFIRMED BACKWARDS PHYSICS
    fixed, found on direct request to check the "phosphor engine" against
    real CRT physics. The old phosphor_pop term boosted brightness at high
    phosphor values -- confirmed backwards vs. real, documented CRT
    phosphor physics (Yamamoto 1996, J. Society for Information Display:
    luminance saturation and efficiency degradation under intense
    electron-beam irradiation -- efficiency should compress, not boost, at
    high excitation). Replaced with a genuine, physically-motivated
    compressive saturation, using this codebase's own established
    tanh-knee pattern. HONEST, NOT FULLY DERIVED: the knee position (0.70)
    is a reasoned starting point, not a precisely-sourced value -- no
    source checked gave a portable, quantitative saturation knee for this
    simplified model. Validated via harness: gamma stays close (2.388->
    2.353), real peak-white nits unchanged (143.9, still matching the
    documented target).
  - VERSION CONTROL: v312.25 CHROMA — REAL, CONFIRMED BUG FOUND AND FIXED,
    found while systematically investigating a real, non-monotonic R/G
    tracking residual via direct harness iteration (disabling white-peak
    compression, stage2_knee, baseline_mesh, dynamic_drive's scalar
    collapse, and halation, all ruled out one at a time). While that
    specific residual's cause remains open, this search surfaced a real,
    separate, more significant bug: "gamut_matrix" (a complete, correctly
    CHASSIS_PROFILE-aware selection between m_astro/m_jpn/
    m_blast) was computed but never applied anywhere -- confirmed via
    direct grep, zero real usages. The actual, active color transform
    ("m_astro_early") was hardcoded to Astro's own values regardless of
    CHASSIS_PROFILE -- confirmed identical to gamut_matrix's own m_astro
    option, meaning these were meant to be one real, chassis-aware matrix,
    not two separate ones. For this preset (Astro) this was a silent
    no-op (Astro selected either way) -- but for every other chassis this
    project models (Blast City, Aero City, Sony Trinitron), this was a
    genuine, real color-correctness bug: the wrong chassis's gamut matrix
    was silently applied every time, regardless of what the user selected.
    Fixed: real_chassis_gamut_matrix now properly selects by
    CHASSIS_PROFILE and is applied once, in place of the old hardcoded
    m_astro_early -- the redundant, dead gamut_matrix block later in this
    file removed entirely, not left as confusing, unused code.
  - VERSION CONTROL: v312.24 CHROMA (RE-ISSUED, CORRECTED) — the previously
    delivered v312.24 wrongly, still contained abandoned "v4" baseline_mesh
    ratio code (BeamGridPass/SignalPass comparison) that was meant to have
    been fully reverted -- confirmed via direct diff against the user's own,
    independently-held, verified-good v312.22c copy. This build is built
    directly from that verified file. The ONLY real, intentional change:
    independent_cutoffs (NANAO_R/G/B_CUTOFF, previously added post-gamma-
    decode here) removed -- real values now live in CathodePass v312.18,
    added before the gamma exponent. baseline_mesh, MESH_GAIN_CURVE (0.7774),
    and everything else is otherwise byte-identical to the verified v312.22c
    -- this time actually confirmed by diff, not asserted.
  - VERSION CONTROL: v312.22c CHROMA — REAL, CORRECTED luma weights for v312.22's compensation curve. Was using BT.601 ([0.299,0.587,0.114]) by unexamined habit, matching ElectronPass's own, separate, earlier use -- but confirmed, real inconsistency found on direct check: BeamGridPass's own real code uses BT.709 ([0.2126,0.7152,0.0722]) for its own luma. Corrected to BT.709, the technically correct choice at this specific point: phosphor has already passed through the gamut matrix above, converting to target sRGB/D65 (BT.709) primaries -- BT.601 weights belong to the source NTSC/PAL primaries the signal no longer is in by this stage. ElectronPass's own BT.601 use is correct as-is (different, earlier stage, operating on raw, pre-gamut-matrix content) and intentionally left unchanged -- the two luma weightings are not meant to match each other, each is correct for its own real position in the pipeline.
  - VERSION CONTROL: v312.22b CHROMA — REAL, NUMERICAL STABILITY IMPROVEMENT (not a bug fix -- a real, initially-suspected discrepancy versus the per-channel method was traced and confirmed to be a stale reference measurement, not an actual bug). Reformulated pow(luma,exponent)/luma as the mathematically identical pow(luma,exponent-1), avoiding a division by a near-zero value at very low real signal levels (confirmed via direct tap-point extraction: real phosphor values at low IRE are genuinely ~1e-9) for better numerical robustness on real GPU hardware, even though the original formulation was confirmed correct once compared against a freshly-matched reference.
  - VERSION CONTROL: v312.22 CHROMA — REAL, CONFIRMED FIX to v312.21's own real, honest gap. v312.21 introduced a real, tested, curve-fit-derived compensating power (MESH_GAIN_CURVE, center 0.7774) to cancel baseline_mesh's confirmed, measured brightness-curve distortion (a clean, near-perfect power-law deviation, exponent 1.438, R^2=0.999, traced via properly-isolated stage-by-stage measurement to baseline_mesh's own multiplication) -- confirmed via direct, real IRE-curve testing to work (deviation collapsed from -59.5%/-2.3% down to -6.9%/+1.6% across the full 10-90 IRE range). But v312.21 applied that power PER-CHANNEL, independently to R/G/B -- confirmed, directly, via real user report at the glass ("colors don't seem as punchy") and verified numerically before touching code: a per-channel fractional power boosts each channel's own low value proportionally more than its high value, measurably narrowing the real gap between channels on saturated content (confirmed: -8.4% real saturation reduction on a representative saturated test color, computed directly). Root cause: brightness correction and color-ratio preservation are two different real operations; v312.21 conflated them into one. Fixed: compute real luminance from phosphor BEFORE compensation, apply the compensating power to LUMINANCE ONLY, then rescale the original, real color by the corrected/original luminance ratio -- preserves baseline_mesh's own, exact R:G:B ratio (hue AND saturation) while still correcting the real, confirmed brightness curve. Division-by-zero guarded. MESH_GAIN_CURVE itself (the real, optimizer-refined value, 0.7774) is UNCHANGED -- only how it's applied to phosphor changed. HONEST, NOT-YET-DONE: real, at-the-glass verification on real, saturated game content -- confirmed correct via direct numerical check on isolated test colors and via harness IRE-curve re-test, not yet visually confirmed on real, complex game art or real hardware.
  - VERSION CONTROL: v312.21 CHROMA — REAL, MEASURED COMPENSATING CURVE, directly derived via systematic modeling this sprint per direct instruction. baseline_mesh (confirmed necessary for progressive content's sharpness/color, per v311.85/v312.07 -- removing or restructuring it causes real, confirmed blur and color-balance regressions) is ALSO, independently, confirmed to be the direct, mathematical source of the entire, real, "black crush" IRE deviation. Superseded by v312.22 above (per-channel application confirmed to cost real saturation) -- kept here for the record per this file's own standing versioning discipline, not deleted.
================================================================================
*/
// v311.68: CHASSIS_CONTRAST and NANAO_R/G/B_DRIVE pragma declarations
// REMOVED from this file -- confirmed via full audit that chroma never
// reads any of these four; electron declaring them alone is sufficient.
// FIX (v312.30): real, mislabeled parameter corrected, found while
// implementing the genuinely missing SUB_BRT stage. This parameter is
// implemented as a single, shared value added equally to all 3 channels
// -- confirmed, this matches the real M51387P's shared "BRT" pin (16),
// NOT its separate, per-channel "SUB BRT" pins (27/23/19), despite its
// old label. Label corrected to reflect its real function; variable name
// (CHASSIS_BRIGHT) kept unchanged for preset compatibility.
// v32: CHASSIS_BRIGHT / NANAO_R/G/B_SUB_BRT pragmas + push members MOVED to CathodePass v16 (cathode-drive bias; see there). Declared once, there.
// Real, genuinely missing stage added: the M51387P's separate, per-
// channel SUB_BRT pins (confirmed from the real block diagram: R/G/B-ch
// BRT blocks each take BOTH the shared BRT AND their own SUB BRT as
// independent inputs). Real preset defaults intentionally 0.0 (no
// change from current behavior until a user or real calibration data
// sets them).
// FIX (v312.31): REAL, CRITICAL, CONFIRMED BUG -- push_constant exceeded
// RetroArch's real, hard 128-byte limit, confirmed by the actual, real
// error at the glass: "Exceeded maximum size of 128 bytes for push
// constant buffer" -- a complete load failure, falling back to stock, no
// shader at all. Root cause: parameters added across several fixes
// tonight (gamma_c, NANAO_R/G/B_SUB_BRT) pushed the real, cumulative
// struct size to 144 bytes without checking this real, hard constraint.
// Found via direct audit: these six NANAO_R/G/B_CUTOFF/_DRIVE pragma
// declarations have ZERO real usage anywhere in this file beyond their
// own declaration -- confirmed by direct search. They belong to, and are
// genuinely used in, CathodePass -- RetroArch's own shared-parameter
// system means removing the redundant declaration here does not affect
// the real value CathodePass receives. Removing all six (24 bytes)
// brings the real total back under 128 bytes while keeping both of
// tonight's real, validated additions (gamma_c, SUB_BRT) intact -- no
// trade-off needed once the genuinely dead declarations were found.
#pragma parameter CHASSIS_SYNC      "Chassis Sync: 0 Auto, 1 15k, 2 24k, 3 31k (Astro 3 = mod)" 0.0000  0.00 3.00 1.00
#pragma parameter CHASSIS_PROFILE   "Chassis: 0 Nanao MS9-29, 1 Sony KV-32XBR48, 2 Eizo MS-2931" 0.0000  0.00 2.00 1.00
#pragma parameter CURV_H             "          Curvature HORIZONTAL (glass sag across width)"      0.0000  0.00 0.25 0.001
#pragma parameter CURV_V             "          Curvature VERTICAL (glass sag across height)"      0.0000  0.00 0.25 0.001
#pragma parameter CURV_C            "          Curvature CORNER relief (0 = sphere)"      0.2000  0.00 0.60 0.01
#pragma parameter GEO_HSIZE "Deflection: H Size (VR285) %" 0.0 -10.0 10.0 0.1
#pragma parameter GEO_VSIZE "Deflection: V Size (VR287) %" 0.0 -10.0 10.0 0.1
#pragma parameter GEO_HPOS "Deflection: H Position (VR286) % of width" 0.0 -5.0 5.0 0.1
#pragma parameter GEO_VPOS "Deflection: V Position (VR288) % of height" 0.0 -5.0 5.0 0.1
#pragma parameter GEO_HSLIM "Deflection: H Size Limit (H.S.LIM VR452) %" 10.0 0.0 10.0 0.1
#pragma parameter GEO_VLIN "Deflection: V Linearity (VR401) % pitch at ends" 0.0 -10.0 10.0 0.1
#pragma parameter GEO_TRAP "Deflection: Trapezoid (TRAP VR453) % size L-R" 0.0 -6.0 6.0 0.1
#pragma parameter GEO_PARA "Deflection: Parallelogram (PARA VR552) deg" 0.0 -2.0 2.0 0.05
#pragma parameter GEO_SPC "Deflection: Side Pincushion (SPC15 VR450) % bow" 0.0 -3.0 3.0 0.1
#pragma parameter FIELD_HZ "Field rate Hz (0 = core fps if known, else 59.94)" 0.0 0.0 75.0 0.01
#pragma parameter MAINS_SEL "Mains hum: 0 Auto (follows field rate), 1 50 Hz, 2 60 Hz" 1.0 0.0 2.0 1.0
#pragma parameter GEO_TILT "Yoke: Tilt (mechanical) deg" 0.0 -2.0 2.0 0.05
#pragma parameter TATE              "          Tube turned 90 deg (TATE)" 0.0 0.0 1.0 1.0
// V40 rev 5: the grain cell is the SAME cell as the mask lattice in deconvergence.slang (identical names, ranges and defaults, shared by RetroArch; UBO because the push block is full)
#pragma parameter VCRT_MRES "          V40 Mask Output Height px 0Auto" 0.0 0.0 4320.0 1.0
#pragma parameter VCRT_SCRH "          V40 Screen Height mm (405 = MS9-29 / MS-2931)" 405.0 200.0 700.0 0.1
#pragma parameter VCRT_MPXMIN "          V40 Mask Min px Per Triad 0Phys" 0.0 0.0 8.0 0.1
#pragma parameter VCRT_MPG "          V40 Mask Pitch Growth H-Edge" 0.125 0.0 0.5 0.01
#pragma parameter VCRT_MPGY "          V40 Mask Pitch Growth V-Edge" 0.0 -0.5 0.5 0.01
#pragma parameter VCRT_MRAD "          V40 Mask Glass Radius mm 0Flat" 0.0 0.0 20000.0 10.0
#pragma parameter VCRT_MD "          V40 Mask Glass View Distance mm 0Ortho" 0.0 0.0 10000.0 50.0
#pragma parameter VCRT_MTYPE "          V40 Mask 0Delta 1Slot 2Grille" 1.0 0.0 2.0 1.0
#pragma parameter VCRT_PH "          V40 Triad Pitch H mm" 0.72 0.30 1.20 0.01
#pragma parameter VCRT_PV "          V40 Slot Pitch V mm" 0.56 0.30 1.20 0.01
// FIX (v312.29): gamma_c is deconvergence.slang's own, real, user-facing
// parameter (default 1.0) -- declared here too, with identical name,
// range and default, so RetroArch's shared-parameter system keeps both
// passes synchronized if a user adjusts it. Needed because this pass's
// own alpha output (real_brightness_for_mask, below) must exactly match
// what deconvergence.slang's own igc() computes for the current pixel's
// RGB-derived brightness, not an approximation.
#pragma parameter VCRT_ABL "Chassis: ABL (Beam Limiter) 0 Off 1 CRT" 1.0 0.0 1.0 1.0
#pragma parameter CHASSIS_CONTRAST_V "Remote Board: Contrast (VR283) volts" 7.19 3.67 10.0 0.01
#pragma parameter NANAO_SUBCON    "Remote Board: Sub-Contrast (VR204) dB" 0.0 -12.0 12.0 0.1
#pragma parameter CONV_CENTER_MM    "Convergence: R-B error at screen centre (mm)" 0.3000 0.00 1.50 0.05
#pragma parameter CONV_CORNER_MM    "Convergence: R-B error at screen corners (mm, 0 = off)" 1.2000 0.00 3.00 0.05
// REMOVED (v312.37): NANAO_DRIVE pragmas reverted out of this file --
// restored to CathodePass, its real, original, confirmed-working home.
layout(push_constant) uniform Push {
    vec4 SourceSize; vec4 OriginalSize; vec4 OutputSize; vec4 FinalViewportSize; uint FrameCount;
    float TATE;
    float CHASSIS_SYNC;
    float CHASSIS_PROFILE;
    float CURV_H; float CURV_V; float CURV_C;

    float CONV_CENTER_MM;
    float CONV_CORNER_MM;
    vec4 SignalPassSize;
} params;
layout(std140, set = 0, binding = 0) uniform UBO { mat4 MVP; float VCRT_MTYPE; float VCRT_PH; float VCRT_PV; float VCRT_MRES; float VCRT_SCRH; float VCRT_MPXMIN;float VCRT_MPG; float VCRT_MPGY; float VCRT_MRAD; float VCRT_MD; float GEO_HSIZE; float GEO_VSIZE; float GEO_HPOS; float GEO_VPOS; float GEO_HSLIM; float GEO_VLIN; float GEO_TRAP; float GEO_PARA; float GEO_SPC; float GEO_TILT; float MAINS_SEL; float VCRT_ABL; float CHASSIS_CONTRAST_V; float NANAO_SUBCON; float FIELD_HZ;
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
precision mediump float;
layout(set = 0, binding = 1) uniform sampler2D SignalPass;
layout(set = 0, binding = 2) uniform sampler2D SignalMetaPass;
// pkg197: the AvgLumPass sampler (binding 3) was declared here and never read (the scene-luminance pass is removed); the binding number stays free.
layout(set = 0, binding = 4) uniform sampler2D BeamGridPass;
layout(set = 0, binding = 5) uniform sampler2D ElectronPass;
layout(set = 0, binding = 6) uniform sampler2D ChromaPassFeedback;
layout(set = 0, binding = 7) uniform sampler2D CathodePass;
layout(set = 0, binding = 8) uniform sampler2D GrainLUT;   // s143 p7: the dot-grain Gaussians per triad cell, tabulated once (static image; same hash + Box-Muller as below, 8-bit: z = texel*6-3, error <= 0.0118 in z = 3.5e-4 in light)
layout(set = 0, binding = 11) uniform sampler2D AblSumPass;   // pkg182: R = sum of the 64 x 36 ABL grid points, G = sum of the 32 x 18 HV grid points of max(ElectronPass.a, 0) (vcrt_abl_sums_b / _c)
layout(set = 0, binding = 12) uniform sampler2D EhtSagPass;   // pkg195: per-scan-line EHT drop D (texels 0..255), end state (256), load-weighted mean drop (257), field-rate gain f / 59.94 (258), vcrt_eht_sag.slang
// pkg182: this pass's Source is now the 1 x 1 sum pass, so params.SourceSize no longer describes the electron grid.  SRC_SIZE = size of ElectronPass (the pass that used to be Source).
#define SRC_SIZE vec4(vec2(textureSize(ElectronPass, 0)), 1.0 / vec2(textureSize(ElectronPass, 0)))
layout(set = 0, binding = 9) uniform sampler2D TailPassB;   // pkg141: tail state 3 (G3, B3) + red + marker, vcrt_persist_tail_b.slang
// appears at x' = x D / (D + z) to a viewer on the axis at distance D (pinhole projection). Sag surface of the tube face, in normalised coordinates u = x / half-width, v = y / half-height:
//   z = A u^2 + B v^2 - c (A + B) u^2 v^2   (A = sag at the mid-side edge, B = sag at the mid-top edge, c = CURV_C, the corner term; MS9-29 tube spec: A 27.3, B 18.6, corner 37.3 mm -> c 0.187)
// CURV_H = A / D, CURV_V = B / D (dimensionless; D is the viewing distance, a per-chassis constant carried by these two numbers: arcade 1.5 picture widths), CURV_C = c.  The map is solved for the glass position
// of each display position (fixed point, 3 steps: the contraction factor is about 2 z / D = 0.08) and rescaled so the raster mid-edges stay on the picture edge.  Warp(pos): display uv -> glass uv.
vec2 Warp(vec2 pos) {
    vec2  q  = pos * 2.0 - 1.0;
    vec2  w  = max(vec2(params.CURV_H, params.CURV_V), vec2(0.0));
    if (params.TATE > 0.5) w = w.yx;   // pkg171: TATE = tube turned 90 degrees
    float wc = params.CURV_C * (w.x + w.y);
    vec2  g  = 1.0 / (1.0 + w);
    vec2  p  = q;
    for (int i = 0; i < 3; i++) { vec2 s = p * p; p = q * (1.0 + w.x * s.x + w.y * s.y - wc * s.x * s.y) * g; }
    return p * 0.5 + 0.5;
}
// V40 maskgeo (EXPERIMENT, change control: deconvergence.slang header Change 13). Lattice coordinate (same role as Warp(uv)) of the phosphor / mask lattice on the glass, seen orthographically
// (the render plane = the screen front photographed straight on). Independent of the picture's Warp(). All lengths in mm on the 540.8 x 405.6 mm useful screen (US5155410, MS9-29 tube spec, MS-2931 manual).
//   horizontal pitch along the glass  P(s, y) = P0 * (1 + aX (s/270.4)^2 + aY (y/202.8)^2)   (even in x and y, smooth at the centre: the quadratic term is the leading term; aX, aY = growth at the
//   horizontal / vertical edge; the MS-2931 manual gives 0.8 mm centre -> 0.9 mm edges on the horizontal axis = aX 0.125; the law between centre and edge and aY are NOT sourced)
//   glass (optional): equivalent sphere of radius R mm (0 = flat); s = Ry asin(x / Ry) is the arc length of the horizontal section at row y (Ry = sqrt(R^2 - y^2)), likewise for y; the pitch is
//   measured on the glass, so the lateral (orthographic) pitch is P cos(slope). Phase = integral ds / P, closed form: atan(sqrt(a') s / 270.4) / (sqrt(a') G0), G0 = 1 + aY (y/202.8)^2, a' = aX / G0.
vec2 MaskGlass(vec2 uv, float aX, float aY, float R)
{
	vec2  p  = uv * 2.0 - 1.0;
	vec2  m  = p * vec2(270.4, 202.8);
	float Rc = (R > 0.5) ? max(R, 340.0) : 0.0;          // a sphere smaller than the half diagonal (338 mm) cannot carry the screen
	float sx = m.x, sy = m.y;
	if (Rc > 0.0) {
		// Change 14 (EXPERIMENT): glass-VIEW term. The lattice sits on the sphere; the eye at distance D (mm, VCRT_MD, 0 = orthographic = unchanged) sees a glass point (x,y) at the apparent position
		// (x,y) D/(D+Z), Z = Rc - sqrt(Rc^2 - x^2 - y^2) the sag; the picture is refitted so the horizontal screen edge stays at 270.4 mm (uniform scale f). Output position m -> glass point by fixed point (3 steps).
		if (global.VCRT_MD > 1.0) {
			float D  = global.VCRT_MD;
			float Ze = Rc - sqrt(max(Rc * Rc - 270.4 * 270.4, 1.0));
			float f  = D / (D + Ze);
			vec2  a  = m;
			for (int i = 0; i < 3; i++) { float Z = Rc - sqrt(max(Rc * Rc - dot(m, m), 1.0)); m = a * (f * (D + Z) / D); }
		}
		float Ry = sqrt(max(Rc * Rc - m.y * m.y, 1.0));
		float Rx = sqrt(max(Rc * Rc - m.x * m.x, 1.0));
		sx = Ry * asin(clamp(m.x / Ry, -1.0, 1.0));
		sy = Rx * asin(clamp(m.y / Rx, -1.0, 1.0));
	}
	float us  = sx * (1.0 / 270.4);
	float G0  = 1.0 + aY * p.y * p.y;
	float ap  = aX / G0;
	float psi = (ap > 1e-6) ? atan(sqrt(ap) * us) / (sqrt(ap) * G0) : us / G0;
	return vec2(0.5 + 0.5 * psi, 0.5 + 0.5 * sy * (1.0 / 202.8));
}
float params_mt() { return global.VCRT_MTYPE; }
// pkg144: the limiter's turn-on. Excess sensed current over the onset, E(x), x = V - I_th: exactly 0 below the onset (a normal picture is never touched), a quadratic turn-on over 2w
// (the sense transistor/diode chain conducting in overlapping stages), then the straight line of the dB-linear gain law, offset by w so that the curve is C1 (E = x^2/(4w) -> x - w at x = 2w). w = 0: hard knee.
float abl_excess(float x, float w)
{
    float xc = max(x, 0.0);
    return (xc < 2.0 * w) ? xc * xc / (4.0 * max(w, 1e-4)) : xc - w;
}
// pkg185: M51387P CONTRAST pin (pin 14) video gain in dB vs pin voltage. T2 datasheet points (p.2-907): 3.0 V -> -24.4 dB (30 mVp-p out of 0.5), 6.7 V -> 9.0 dB (VCR1), 10 V -> 15.0 dB (Gv, maximum gain, flat above);
// straight lines in dB between the points (T3): 1.818 dB/V above 6.7 V, 9.027 dB/V below it.
float vcrt_g14(float v) { v = min(v, 10.0); return (v <= 6.7) ? 9.0 + 9.027027 * (v - 6.7) : 9.0 + 1.818182 * (v - 6.7); }
float vcrt_g14_inv(float db) { return (db <= 9.0) ? 6.7 + (db - 9.0) / 9.027027 : 6.7 + (min(db, 15.0) - 9.0) / 1.818182; }
// per-colour standard-normal grain from the static table (cell index = texel, exact), or the identical per-pixel hash + Box-Muller outside the table
// pkg109 GAMUT-1 (LAW1): tube phosphor RGB -> panel RGB, with the out-of-gamut term CLIPPED AS ONE VECTOR.
// The EBU P22 primaries -> 709 panel matrix m_ebu_gb has ONE off-diagonal pair, both from the green phosphor: R -0.044043, B +0.011793.  EBU green (x .290, y .600) lies outside the panel triangle (709 green x .300), so the exact
// solution of a pure green is R = -0.0440 G (unrealisable on a panel: R >= 0) and B = +0.0118 G.  Clipping only R and keeping B (the old max(M c, 0)) does not approach the target: computed here (maths, no fit),
// distance to EBU green in u'v' is .00457 with no B, .00466 with the full +0.0118 B, optimum .00453 at B = 0.0042 (a JND is ~.004): the B term buys nothing, and costs ~29 codes of B on a pure green field.
// Rule: the pair (R, B) is ONE correction (the R part is only reachable together with the B part), so the B part is applied only in the fraction of the R part that the panel can realise:
//   s = clamp(1.044043 r / (0.044043 g), 0, 1)   (s = 1 whenever R' = 1.044043 r - 0.044043 g >= 0, i.e. every in-gamut colour, white and greys: IDENTICAL to m_ebu_gb there, D65 white unchanged).
// No new constant: every number is already in m_ebu_gb.
vec3 vcrt_gamut_ebu(vec3 c) {
    float rp = 1.044043 * c.r - 0.044043 * c.g;
    float s  = clamp(1.044043 * c.r / max(0.044043 * c.g, 1e-9), 0.0, 1.0);
    // pkg121 TEST (VCRT_MXK, 1 = pkg120 exactly, 0 = identity: no phosphor-primary cross terms): the same scale is applied to the halation matrix above.
    return vec3(mix(c.r, max(rp, 0.0), 1.0), c.g, mix(c.b, 0.011793 * c.g * s + 0.988207 * c.b, 1.0));
}
vec3 vcrt_grain_z(ivec2 cr, ivec2 cg, ivec2 cb) {
    ivec2 cc[3] = ivec2[3](cr, cg, cb);
    vec3 z;
    for (int ch = 0; ch < 3; ch++) {
        ivec2 g = cc[ch];
        if (all(greaterThanEqual(g, ivec2(0))) && all(lessThan(g, textureSize(GrainLUT, 0)))) {
            z[ch] = texelFetch(GrainLUT, g, 0)[ch] * 6.0 - 3.0;
        } else {
            uvec2 gcell = uvec2(g + ivec2(4095, 4096));
            uint h1 = (gcell.x * 0x9E3779B1u) ^ (gcell.y * 0x85EBCA6Bu) ^ (uint(ch + 1) * 0xC2B2AE35u);
            h1 ^= h1 >> 16; h1 *= 0x7FEB352Du; h1 ^= h1 >> 15; h1 *= 0x846CA68Bu; h1 ^= h1 >> 16;
            uint h2 = h1 * 0x9E3779B1u + 0x68E31DA4u;
            h2 ^= h2 >> 16; h2 *= 0x7FEB352Du; h2 ^= h2 >> 15; h2 *= 0x846CA68Bu; h2 ^= h2 >> 16;
            float u1 = (float(h1 >> 8) + 0.5) * (1.0 / 16777216.0), u2 = float(h2 >> 8) * (1.0 / 16777216.0);
            z[ch] = sqrt(-2.0 * log(u1)) * cos(6.2831853 * u2);
        }
    }
    return z;
}

// pkg137/138 PHYSICAL TAIL, continuous in time: energy of one flash still to come one frame period T after the excitation, per phosphor, T2 US5825124 Table 1 (Sony, standard P22):
//   R Y2O2S:Eu 0.25 % @ 8 ms, < 0.05 % @ 16 ms: a single exponential through the 8 ms point, tau_R = 8 ms / ln(400) = 1.335 ms (T3; it satisfies the 16 ms bound: 3.8e-6 at 16.67 ms; this replaces the pkg125 upper bound 4.55e-4), S(T) = exp(-T/tau), r = S(2T)/S(T) = exp(-T/tau);
//   G ZnS:Cu,Al 0.95 % @ 8 ms, 0.60 % @ 16 ms; B ZnS:Ag 0.90 % @ 8 ms, 0.50 % @ 16 ms: a power law S = S16 (t/16 ms)^-p, p = log2(S8/S16) (T3), r = 2^-p whatever T is.
//   T = 1000 / fps ms (pkg137 took fps from a parameter VCRT_FPS, removed in pkg138; the signal's own vertical frequency; RetroArch does not give the frame rate to shaders, so it is a parameter, default 60 = the constants of pkg125 to 0.1 %: G 0.00584, B 0.00483).
// pkg138: physical tail at T = 1/60 s (VCRT_TAILS / VCRT_FPS removed); same constants as vcrt_persist_tail.slang
const vec3 LAW1_PERSIST_S1_60 = vec3(3.79351e-06, 0.0058398, 0.00482988);   // S(T) at T = 1/60 s (R, G, B); pkg194: S1 at the content step = s194_persist_s1(u) below   // pkg141: still the total S1 = sum of the four states' c_i (0.005839796 G, 0.004829877 B): the own-window share is 1 - S1, unchanged

// at the glass to cause real, severe regressions when used in place of
// the original baseline_mesh (blurry, overblown, wrong colors, wrong
// EOTF, wrong IRE, wrong gamma). Removed entirely rather than left as
// dead, misleading code -- see the real, current baseline_mesh
// definition below for the honest state of this still-open question.


// FIX (v312.28): real, structural fix to halation's beam-current scaling.
// Real, sourced physics (CRT Controls: Analog TV Simulator): "Halation:
// light scatter within the glass envelope. Photons emitted by the
// phosphor scatter inside the glass faceplate." This confirms halation
// should scale from the real, LOCAL emitted light at each scattering
// source point. The old code already samples each tap's own ElectronPass
// RGB (correctly capturing real, local emitted light per-tap) but then
// applied a single, additional beam_scatter_gain scalar to the WHOLE
// summed contribution, derived from the CENTER pixel's own beam current
// (incoming_transit.a) -- not each tap's own. A bright neighboring tap's
// real halation contribution was being scaled by the wrong pixel's
// brightness. Fixed: each tap now reads its own alpha (beam current) and
// applies its own scatter gain individually, before summing.
// FIX (v2g): halation was being multiplied by baseline_mesh TWICE -- once per-tap here
// (mesh_factor), and again when the whole signal (electron light + halation, already summed
// into cross_fused_gm) is multiplied by baseline_mesh a second time, later, in main(). The direct
// electron contribution only gets that multiply once; halation was getting it twice, crushing its
// real contribution far below intent (confirmed: up to 59% of pixels on a real frame showing a
// >10% relative brightness deficit from this alone, whole-frame mean luminance suppressed 1.4-4.4%
// depending on content -- the deficit is real and, critically, CONTENT-DEPENDENT, varying with how
// much local BeamGridPass mesh/scanline detail sits under each halation tap. This is exactly the
// per-game-varying darkening reported at the glass.
// Fixed: removed the per-tap mesh_factor multiply. Halation's own local brightness/beam-current
// scaling is retained (rgb * tap_scatter_gain); the mesh multiply that belongs to the WHOLE signal
// happens exactly once, later, via baseline_mesh -- same as it already correctly does for the
// direct electron contribution.
vec3 halation_tap_sample(sampler2D tex_electron, vec2 pos) {
    vec4 e = texture(tex_electron, pos);
    vec3 rgb = max(e.rgb, vec3(0.0));
    float tap_beam_current = e.a;
    float tap_scatter_gain = ((1.0) > 0.5) ? 1.0 : 1.0 + tap_beam_current * 0.5;   // pkg95c: LAW1 = glass scatter is linear in the emitted light (superposition); the old current-keyed x(1 + 0.5 I) made halation grow as I^2 and steepened the whole ladder by ~4.5 pct (measured)
    return rgb * tap_scatter_gain;
}

// SMOOTHLY. The preset forces filter_linear13 = false (ElectronPass metadata texels need nearest), which made this read a NEAREST resample at a
// slightly-scaled coordinate: a buffer pixel was duplicated/dropped every 1/(m-1) pixels, shifting the baseline image by whole pixels in steps while
// Electron's scanlines moved smoothly. Measured: lit-line position error p-p 3.14 px (27-lit-line period) with zoom active vs 0.35 px without.
// v28: the same manual bilinear, one channel at a time, with a single textureGather (the 4 texels of the bilinear footprint in ONE fetch) instead of four
// texture() calls. The gather is addressed at the CENTRE of the 2x2 quad ((floor(p)+1)/sz: never on a texel boundary, so the footprint is unambiguous);
// returned order is x=(i0,j0+1) y=(i0+1,j0+1) z=(i0+1,j0) w=(i0,j0). With misconvergence on the three guns need three differently-placed reads:
// 12 fetches in v27, 3 here (3 instead of 4 with it off). Same weights, same clamp-to-edge addressing -> same value to float rounding.
// (The gather component must be a compile-time constant, hence the macro.)
#define GRID_BILINEAR_CH(NAME, CH) \
float NAME(vec2 uvg) \
{ \
    vec2 sz = vec2(textureSize(BeamGridPass, 0)); \
    vec2 p  = uvg * sz - 0.5; \
    vec2 f  = fract(p); \
    vec4 g  = textureGather(BeamGridPass, (floor(p) + 1.0) / sz, CH); \
    return mix(mix(g.w, g.z, f.x), mix(g.x, g.y, f.x), f.y); \
}
GRID_BILINEAR_CH(grid_bilinear_r, 0)
GRID_BILINEAR_CH(grid_bilinear_g, 1)
GRID_BILINEAR_CH(grid_bilinear_b, 2)


// ===== s119: RASTER GEOMETRY ERRORS + MAINS-FIELD LINE SHIMMER ======================================================================================
// Position error of the scan lines (cross-line, e_c) and of the pixels along them (along-line, e_a), in normalised raster units (full raster = 2), as a function of screen
// position (a = along-line, c = across-line, both in [-1, 1]; TATE swaps the roles).  content = screen - error.  All constants are mm/percent figures from the service
// manuals (see FINDINGS_s119.md); zero them all and this is bit-identical to s118.
const float S119_V3 = 0.0264990, S119_V5 = -0.0155810, S119_V7 = -0.0002970;     // vertical S residual: line-position error = V3 (c^3-c) + V5 (c^5-c) + V7 (c^7-c)
const float S119_VC   = 0.0000000;     // vertical linearity, C (odd) residual
const float S119_TRAP = 0.0000000;     // trapezoid
const float S119_TILT = 0.0000000;     // rad: lines not level to the bezel
const float S119_H3 = 0.0160000, S119_H5 = 0.0000000, S119_H7 = 0.0000000;     // horizontal S residual, same form
const float S119_HC   = 0.0000000;     // horizontal linearity, C residual
const float S119_PARA = 0.0000000;     // rad: vertical raster edges slanted
const float S119_AR   = 1.3333333;     // half-width / half-height of the raster
const float S119_HUM  = 0.0002469;     // peak hum displacement / half-height
const float S119_HUMH = 0.0001852;     // pkg151: along-line hum, 0.05 mm / 270 mm half-width (same stray field, horizontal component; in phase = linearly polarised field from a single source)
const float S119_BETA = 0.0780000;     // vertical blanking fraction
// folded constants (compile time): half the linearity residuals, the cross terms, and the hum phase law ph = K0 + K1*yn
const float S119_HVC = 0.5 * S119_VC, S119_HHC = 0.5 * S119_HC;
const float S119_VP0 = S119_V3 + S119_V5 + S119_V7, S119_VP1 = S119_V5 + S119_V7;   // (c^3-c)a+(c^5-c)b+(c^7-c)d = c(c^2-1)[(a+b+d) + c^2 (b+d) + c^4 d]
const float S119_HP0 = S119_H3 + S119_H5 + S119_H7, S119_HP1 = S119_H5 + S119_H7;
const float S119_TL  = S119_TILT * S119_AR, S119_PA = S119_PARA / S119_AR;
// pkg193: THE MAINS-FIELD PHASE FROM THE REAL SCAN TIMING.  The beam samples the stray mains field (and the 2 x mains supply ripple) at the instant it draws each line, so
//   phase(line, step) = f_mains x ( step / f_step + t_before + line_in_picture / f_H ),   cycles.
//   f_mains   MAINS_SEL (1 = 50 Hz EU/UK, 2 = 60 Hz JP/US, 0 = follows the field rate).
//   f_step    the rate the shader is executed = the core frame rate RetroArch hands every shader (OriginalFPS, core av_info): 59.94 NTSC video, 60.0988 NES/SNES, 59.92 Genesis, 50.00 PAL,
//             59.82 ST-V/System 32, 59.1856 Neo Geo ... (59.94 if the core reports nothing sensible).  Phase advance per step = fract(f_mains / f_step) = the BEAT.
//   f_H       line rate of the monitor mode: 15.734 kHz (15k), 24.39 kHz (24k, MS9-29 / MS-2931 manuals), 31.5 kHz (31k), from the same sync class the beam pass already detects.
//   picture   N visible lines per field (the content line count; half of it when interlaced) -> the picture spans f_mains N / f_H cycles top to bottom.  The picture is centred in the field.
// 60 Hz mains on a 59.94 Hz 15k picture: 1.001 cycle per field (a 16.7 s creep) and 0.92 cycle across the picture, as pkg191b.  50 Hz mains on a 59.94 Hz picture: -0.166 cycle per field = 10 Hz.
// 50 Hz mains on 50 Hz PAL: exactly 1 cycle per field = LOCKED, the bend stands still.
float g193_k0, g193_k1, g193_a_lo, g193_a_hi;
void s193_init(float lines, bool is_interlaced, float eff_sync) {
    float fh  = mix(15734.0, mix(24390.0, 31500.0, clamp(eff_sync - 2.0, 0.0, 1.0)), clamp(eff_sync - 1.0, 0.0, 1.0));
    float fps = global.FIELD_HZ;   // manual field rate (e.g. 50 for a PAL game); 0 = automatic
#ifdef _HAS_FRAMETIME_UNIFORMS
    if (fps < 1.0) fps = global.OriginalFPS;   // RetroArch >= the frame-time uniforms / librashader: the rate the core reports
#endif
    fps = (fps > 20.0 && fps < 130.0) ? fps : 59.94;
    float n   = is_interlaced ? 0.5 * lines : lines;
    float mains_hz = (global.MAINS_SEL < 0.5) ? ((fps > 55.0) ? 60.0 : 50.0) : ((global.MAINS_SEL < 1.5) ? 50.0 : 60.0);   // pkg267: 0 Auto = the mains of the region the field rate comes from (>55 Hz = 60 Hz mains, else 50 Hz: hum locked, as on a set built for that supply); 1 = 50 Hz (the old default, bit-identical), 2 = 60 Hz
    g193_k1   = mains_hz * n / fh;
    g193_k0   = 0.5 * (mains_hz / fps - g193_k1);
    float a   = fract(mains_hz / fps);
    g193_a_lo = a;  g193_a_hi = fract(a * 1024.0);   // the step counter is split so the phase stays exact over hours of running
}
float s193_phase(float yn) {
    uint k = params.FrameCount;
    return fract(g193_k0 + g193_k1 * yn + fract(g193_a_lo * float(k & 1023u)) + fract(g193_a_hi * float(k >> 10u)));
}
// yn = 0.5 C + 0.5

// pkg135: deflection-board pots (Nanao MS9-29 manual: H.SIZE VR285, H.POSI VR286, V.SIZE VR287, V.POSI VR288, V.LIN VR401, TRAP VR453, SPC15 VR450, PARA VR552, H.S.LIM VR452).
// All default 0 (H.S.LIM 10 = top of travel, inactive): bit-identical to pkg134.  A = along-line, C = across-line (TATE swaps the screen axes).
// Size and position are the beam deflection amplitude and offset, so they sit in the same place as the HV-sag zoom (before Warp): content = 0.5 + ((uv - 0.5) - pos) / (zoom * size).
// pkg250: THE VISIBLE WINDOW (overscan).  A set whose raster is larger than its face shows only the middle of the picture; the lines outside are still scanned (they still load the EHT) but are not seen.
// The lines that ARE seen are laid on the face at the line pitch of a raster with exactly that many lines, so the beam bookkeeping (spot against pitch, per-line energy, deflection normalisation) must use the
// VISIBLE line count, not the count the core sent.  vis = VCRT_WINDOW_LINES (0 = the whole raster: arcade chassis, T4 0 % overscan); frames of 249+ lines (PAL class, 288) and frames at or below vis are shown whole.
// Returns the magnification of the window: content lines / visible lines.
float s250_window(bool ib, float vis, float lines) { return 1.0; }   // pkg254: this chassis has no consumer overscan (T4 0 %): constant 1, the window code folds away at compile time. The windowed copy is the file without _nowin.
void s135_deflection(bool tate, out vec2 sz, out vec2 ps) {
    float hs = min(global.GEO_HSIZE, global.GEO_HSLIM);   // H.S.LIM VR452: travel limit of H.SIZE (sealed maintenance pot)
    vec2 s_a = vec2(1.0 + 0.01 * hs, 1.0 + 0.01 * global.GEO_VSIZE);   // (along-line, across-line)
    vec2 p_a = vec2(0.01 * global.GEO_HPOS, 0.01 * global.GEO_VPOS);
    sz = tate ? s_a.yx : s_a;
    ps = tate ? p_a.yx : p_a;
}
vec2 s119_uv_shift(vec2 g, bool tate) {
    float A  = 2.0 * (tate ? g.y : g.x) - 1.0;
    float C  = 2.0 * (tate ? g.x : g.y) - 1.0;
    float u  = C * C - 1.0, v = A * A - 1.0;
    // vertical: S + C linearity (Legendre P2, P1 integrated: (c^3 - c)/2, (c^2 - 1)/2), trapezoid, tilt;  along-line: horizontal linearity, parallelogram
    float C2 = C * C, A2 = A * A;
    // pkg135 pots: V.LIN VR401 = C (odd) line-pitch residual, TRAP VR453 = half the left-right size difference, tilt = yoke rotation, PARA VR552 = edge slant,
    // SPC15 VR450 = width modulated by P2 of the vertical position (side-line bow / width = 0.75 S)
    float s135_vc = 0.01 * global.GEO_VLIN, s135_tr = 0.005 * global.GEO_TRAP;
    float s135_tl = 0.017453293 * S119_AR * global.GEO_TILT, s135_pa = 0.017453293 * global.GEO_PARA / S119_AR, s135_sp = (0.01 / 0.75) * global.GEO_SPC;
    float eC = C * u * (S119_VP0 + C2 * (S119_VP1 + C2 * S119_V7)) + (S119_HVC + 0.5 * s135_vc) * u + A * ((S119_TRAP + s135_tr) * C + (S119_TL + s135_tl));
    float eA = A * v * (S119_HP0 + A2 * (S119_HP1 + A2 * S119_H7)) + S119_HHC * v + (S119_PA + s135_pa) * C + A * s135_sp * (1.5 * C2 - 0.5);
    // mains hum: the stray field is sampled at the instant this line is drawn.  t = field start + (blanking + active fraction * position) of the field period;
    // phase = 2 pi f_m t, reduced exactly: f_m / f_r = 1 + BEAT, so whole fields only advance the phase by BEAT cycles each.
    float ph = s193_phase(0.5 * C + 0.5);
    eC += S119_HUM * sin(6.2831853 * ph + 1.3);
    eA += S119_HUMH * sin(6.2831853 * ph + 1.3);   // pkg151: the same field also deflects the beam along the line (B_y x v), same beam rigidity and lever
    return 0.5 * (tate ? vec2(eC, eA) : vec2(eA, eC));
}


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
// pkg194 own-window share of the phosphor flash at the content step T = u / 60 s: S1 = the energy still to come one step after the excitation (own window = 1 - S1; the tail states carry the rest).
//   G, B: the sourced power law S(t) = S16 (t / 16 ms)^-p  (T2 US5825124 Table 1: G 0.95 % @ 8 ms, 0.60 % @ 16 ms; B 0.90 / 0.50 %; p = log2(S8 / S16))  ->  S1(u) = S1(60 Hz) u^-p.
//   R: the single exponential through the table's 0.25 % @ 8 ms (tau 1.335 ms, T3)  ->  S1(u) = S1(60 Hz)^u.   u = 1 reproduces pkg193b exactly.
vec3 s194_persist_s1(float u) {
    return vec3(pow(LAW1_PERSIST_S1_60.r, u), LAW1_PERSIST_S1_60.g * pow(u, -log2(0.95 / 0.60)), LAW1_PERSIST_S1_60.b * pow(u, -log2(0.90 / 0.50)));
}
// pkg195: the drop D of the final-anode voltage (fraction of V0) while the scan is at position f (0 = first line, 1 = last); same reader as the beam pass, so both derive the identical raster size line by line.
float s195_eht_D(float f) {
    float p = clamp(f, 0.0, 1.0) * 256.0 - 0.5;
    int i0 = int(clamp(floor(p), 0.0, 255.0));
    int i1 = min(i0 + 1, 255);
    return mix(texelFetch(EhtSagPass, ivec2(i0, 0), 0).r, texelFetch(EhtSagPass, ivec2(i1, 0), 0).r, clamp(p - float(i0), 0.0, 1.0));
}
void main() {
    vec4 s251_m = texture(SignalMetaPass, vec2(0.5));   // pkg251: ONE fetch of the scan-metadata texel per fragment (was 2-5)
    // pkg193: mains-field phase constants from the real scan timing; sync class and interlace flag come from ElectronPass's metadata texels (the pass that decides them)
    {
        float s193_lines = max((params.TATE > 0.5) ? params.SignalPassSize.x : params.SignalPassSize.y, 2.0);
        s193_init(s193_lines, texture(ElectronPass, vec2(1.5*SRC_SIZE.z, 0.5*SRC_SIZE.w)).a > 0.5, texture(ElectronPass, vec2(0.5*SRC_SIZE.z, 0.5*SRC_SIZE.w)).a * 2.0 + 1.0);
    }
    float signal_gamma_live = 1.0 / s251_m.r;

    // CORRECTED understanding of which panes are fixed (supersedes the v8 note that removed this shift):
    //  - The SHADOW MASK (triad holes, glass-fixed) is applied only in deconvergence.slang from gl_FragCoord,
    //    pure output-pixel space. It stays fixed -- correct, and untouched here.
    //  - Everything on the BEAM side moves with deflection, including the scanline raster. In this pass
    //    that is: the scanline-gap parity gate (gap_scan_pos), the baseline-mesh image read from
    //    sharp baseline. v8 left all three unzoomed while ElectronPass's content is zoomed, so these panes
    //    disagreed with it -- and the disagreement grows with CURV_H/CURV_V, because the same pre-warp shift
    //    is stretched by the warp's local gradient (observed at the glass: raising warp scaled the offset).
    //  - `uv` itself is deliberately NOT modified: the metadata-texel test, grain pattern, ElectronPass read
    //    and feedback reads below are output-space and must keep the true fragment position (the same
    //    mistake in ElectronPass produced a screen-wide blow-out; see ELECTRON_CHANGE_LOG v34).
    // HV-sag zoom, CALIBRATED FROM DATA (replaces a 5%-at-lum_eff=1 constant keyed to AvgLumPass):
    //  * MAGNITUDE: a healthy monitor's HV may drop at most 3% from a black to a full-white raster
    //    (Sencore Tech Tip #195, CM2000 monitor analyzer); the raster then grows by half that (deflection
    //    ~ 1/sqrt(V)), i.e. <=1.5% -- consistent with the independent repairfaq monitor FAQ ("greater than 1
    //    or 2 percent from a totally black image to a full white one" = defective/badly designed). The earlier
    //    5% was the unregulated consumer-TV figure (US5394067A) -- above the healthy-monitor limit.
    //  * LOAD: true frame-average linear beam current, NOT AvgLumPass (a coarse encoded-space, 0.70-compressed
    //    proxy that measured +247% median / +956% worst against real linear APL on 15 frames). ElectronPass.a
    //    is the pipeline's own modelled per-pixel beam current; normalised to its full-field-white value it
    //    tracked true linear APL at ratio 1.00 (0.98-1.05) on 13 frames. It is measured below (hv_load_new,
    //    texel 2) and read back here and in ElectronPass from the same feedback texel, so both passes derive
    //    the identical zoom.
    // pkg195: the same per-scan-line EHT drop as the beam pass (reservoir solved along the field, vcrt_eht_sag.slang) replaces the frame-mean load with its unsourced 216.7 ms EMA and the 3 % constant.
    float chroma_sag_fraction = s195_eht_D((params.TATE > 0.5) ? vTexCoord.x : vTexCoord.y);
    float chroma_crt_magnification = inversesqrt(1.0 - chroma_sag_fraction);
    vec2 uv = vTexCoord;
    vec2 s135_sz, s135_ps; s135_deflection(params.TATE > 0.5, s135_sz, s135_ps);   // pkg135 size / position pots (same as ElectronPass)
    float s250_mw = s250_window(s251_m.g < 0.35, s251_m.a, max((params.TATE > 0.5) ? params.SignalPassSize.x : params.SignalPassSize.y, 2.0));
    vec2 uv_beam = vec2(0.5) + ((uv - vec2(0.5)) - s135_ps) / (chroma_crt_magnification * s135_sz);
    vec2 warped_uv = Warp(uv_beam);
    vec2 s119_gs = s119_uv_shift(warped_uv, params.TATE > 0.5);   // s119: raster-geometry/hum displacement at this pixel (computed once)

    vec4 incoming_transit = texture(ElectronPass, uv);
    // v26: MISCONVERGENCE of the R and B beams relative to G -- STATIC (centre) + DYNAMIC (grows with deflection). No tube is, or can be, perfectly converged: the three guns sit
    // apart and the beams are steered by analogue magnetic fields. Centre error is trimmed with the 4P/6P neck magnets and stays > 0; away from the centre it grows with the
    // deflection angle and is corrected only by the yoke wedges / ferrite (service manual B-4).
    // DATA: Nanao MS9-29 service manual 2-3-2 acceptance limits: < 1.5 mm inside a circle of 60 % of the picture height, < 2.5 mm inside a circle of 100 % of the height,
    // < 3.0 mm elsewhere. Those are factory MAXIMA. A tube that passes sits at a fraction of them; consumer-class tubes are reported at 0.3-0.5 mm centre and 1.0-1.5 mm corners.
    // MODEL: separation(rho) = CENTRE + (CORNER - CENTRE) * rho^2, rho = distance from centre / distance to the corner, measured in PHYSICAL mm (29" 4:3: 590 x 443 mm).
    // Defaults 0.30 mm centre (20 % of the 1.5 mm limit) and 1.20 mm corner (40 % of 3.0 mm): inside the limit in every zone (60 %-circle edge 0.46 mm, 100 %-circle edge 0.75 mm).
    // The r^2 law and the fractions are a model, not a measurement of any one tube. Static part is a fixed, slightly tilted vector (magnet trims are never exactly horizontal).
    // Specified in millimetres of the physical screen, so the shift is the same FRACTION of the picture at any output resolution (3840: 0.30 mm = 2.0 px, 1920: 1.0 px).
    // pkg137: the tube's own useful screen (4:3, height = VCRT_SCRH; MS9-29 / MS-2931 540.8 x 405.6 mm, T1), not the nominal 29-inch outer size 590 x 443 mm; same expression in the beam passes
    vec2 CONV_SCR_MM = vec2(global.VCRT_SCRH * (4.0 / 3.0), global.VCRT_SCRH);
    // v27: IDENTICAL model to ElectronPass (v49s109 per-gun beam positions). Electron displaces each gun's BEAM (the sharp footprint); this pass displaces the
    vec2  conv_scr    = (params.TATE > 0.5) ? CONV_SCR_MM.yx : CONV_SCR_MM;
    vec2  conv_pos_mm = (uv_beam - vec2(0.5)) * conv_scr;
    float conv_rho    = length(conv_pos_mm) / (0.5 * length(conv_scr));
    vec2  conv_radial = conv_pos_mm * inversesqrt(max(dot(conv_pos_mm, conv_pos_mm), 1e-6));
    vec2  conv_sep_mm = params.CONV_CENTER_MM * ((params.TATE > 0.5) ? vec2(0.34, 0.94) : vec2(0.94, 0.34))
                      + max(params.CONV_CORNER_MM - params.CONV_CENTER_MM, 0.0) * conv_rho * conv_rho * conv_radial;
    vec2  conv_half   = 0.5 * conv_sep_mm / conv_scr;   // R sampled at +half, B at -half (uv units)
    vec3 linear_electron_raw = max(incoming_transit.rgb, vec3(0.0));

    vec3 linear_electron = linear_electron_raw;

    // FIX (v2f): "Astro City 200-5241 warm reddish-black acrylic" and its RGB gain were both discarded.
    // Investigated in full: "200-5241" matches no findable Sega part anywhere; it appears in no service
    // manual we hold. The per-channel numbers (here and in every prior variant) were derived by an
    // unsupported analogy to a Schott NG9 neutral-density PHOTOGRAPHY filter -- an unrelated product --
    // and two different past sessions computed two different, mutually contradictory results (-2.5% and
    // -13.5% blue) from that same false premise. The one real, tube-specific number we hold is overall
    // transmission = 39% (MS9-29 manual Sec 2-6-3), a scalar with no per-channel breakdown; it is also
    // already reflected in the monitor's own real-world calibration, which our cathode gain was matched
    // to, so it is not something to add back in here. Real CRT industry literature (Compton, "CRT glass --
    // not just sand," Information Display 1990; general CRT faceplate glass technical references) confirms
    // manufacturers DO sometimes use colour-selective tints, not just neutral density -- so a real per-
    // channel effect is physically plausible in principle -- but no source gives the actual curve for this
    // specific glass melt, and none was found. Set to neutral pending real measurement (a colorimeter or
    // calibrated-camera reading through the actual glass would settle this; no such measurement exists yet).
    vec3 glass_spectral_gain;
    if (params.CHASSIS_PROFILE < 0.5) {
        glass_spectral_gain = vec3(1.000, 1.000, 1.000);
    } else if (params.CHASSIS_PROFILE < 1.5) {
        glass_spectral_gain = vec3(1.000, 1.000, 1.000);
    } else {
        glass_spectral_gain = ((1.0) > 0.5) ? vec3(1.0) : vec3(1.000, 1.000, 0.935);   // pkg95 LAW1 (2026-11-18): neutral for every chassis. The 0.935 blue cut is the discarded v311.74 analogy (see the FIX v2f note above): unsourced, and left on only for profile >= 2 by oversight; LAW1 = 0 is unchanged
    }
    linear_electron *= glass_spectral_gain;

// FIX (v2f): m_astro replaced. The previous matrix (diag 0.823/1.023/1.222) was borrowed from an
    // unrelated shader author's guess -- a different Nanao model, an uncited "NTSC-J P22" primary set, and
    // a white point ("D93 Japan," x=0.281,y=0.311) that traces to a real published table, but as the
    // measured white point of an unrelated device (a KDS VS19 PC monitor), not this tube or "MS-2930 series."
    // Rebuilt from two real, tube-specific-as-possible inputs:
    //   - White point: MS9-29 manual Sec 2-3-3, directly read -- x=0.274+/-0.020, y=0.280+/-0.020,
    //     CCT~10600K. This is the monitor's own real factory white-balance target. No "at-glass" shift
    //     applied on top of it: no sourced number for that shift exists (see glass_spectral_gain above),
    //     and this is the pre-glass, factory-calibrated point, which is the monitor's own real reference.
    //   - Primaries: real, measured P22-phosphor chromaticities from two actual named CRT monitors
    //     (NEC MultiSync C400 and KDS VS19, per a cited academic reference table), averaged. Neither is
    //     this specific Matsushita M68JUA068X tube -- no public source gives that tube's own primaries --
    //     but both are real measurements of the same phosphor family/class, a better-justified stand-in
    //     than a generic broadcast standard (EBU/SMPTE-C) borrowed from an unrelated application.
    // Method: primaries+white -> RGB-to-XYZ, Bradford CAT (white point -> D65), -> XYZ-to-sRGB@D65.
    // White check verified: [1,1,1] -> [1,1,1] exactly.
    // HONEST, STILL OPEN: this is the best-justified matrix buildable from real, publicly available data --
    // it is not a verified measurement of this exact tube. A real colorimeter reading of the actual
    // hardware would supersede it.
    mat3 m_astro = mat3(
         0.927726,  0.026839, -0.006561,
         0.055154,  0.945648, -0.025632,
         0.017120,  0.027513,  1.032193
    );
    mat3 m_jpn = mat3(
         0.831014,  0.011488, -0.006113,
         0.134417,  0.960563, -0.024640,
         0.034569,  0.027950,  1.030753
    );
    mat3 m_blast = mat3(
         1.019886, -0.000107, -0.006727,
        -0.037639,  0.990509, -0.018231,
         0.017753,  0.009599,  1.024958
    );
    mat3 real_chassis_gamut_matrix;
    if (params.CHASSIS_PROFILE < 0.5) {
        real_chassis_gamut_matrix = m_astro;
    } else if (params.CHASSIS_PROFILE < 1.5) {
        real_chassis_gamut_matrix = m_jpn;
    } else {
        real_chassis_gamut_matrix = m_blast;   // 2 = Eizo MS-2931 (a legacy saved value of 5 lands here too)
    }
    // pkg96 LAW1 (2026-11-18): GUN-BALANCED, PRIMARIES-ONLY matrices (no chromatic adaptation). The matrices above include a Bradford adaptation of the tube's own white (10600 K / D93 / 9700 K) to D65.
    // That adaptation rotates every primary toward yellow and adds the other two channels to a pure blue / green / red (Astro blue 200 -> R 30 G 37; Sony green 200 -> R 72). On a panel whose white is D65 by decision, the white of
    // the tube is set by the gun gains (the NANAO_*_DRIVE pots) and does not move the phosphor chromaticities, so the correct matrix is phosphor primaries -> sRGB with white = D65 by gun gain.
    // This is the fix of 2026-10-27 (FINDINGS_s143_m2_colour_saturation_gamut_gating: "Bradford 10600K->D65 adaptation in m_astro was the cause of the colour leak, not the tube gamut"), which the single-law rebuild re-introduced.
    // Primaries for these tubes are not published; the EBU P22 set below is a stand-in used for all LAW1 chassis.
    if ((1.0) > 0.5) {
        // EBU Tech 3213 P22-type phosphors (R 0.640 0.330, G 0.290 0.600, B 0.150 0.060), white = D65 by gun gain: the sourced standard phosphor set, and the one the glass-approved pkg94 look corresponds to (FINDINGS 2026-10-27, m2Q).
        // Alternatives measured and NOT used (unsourced for these tubes): Astro implied tube R(.6175,.345) G(.296,.600) B(.150,.065) (average of NEC C400 / KDS VS19) = [1.023 -0.017 -0.006 / 0.035 0.954 0.011 / 0.003 0.005 0.993]; Sony SMPTE-C (assumed) = m_pvm.
        const mat3 m_ebu_gb = mat3( 1.044043,  0.000000,  0.000000,
                                   -0.044043,  1.000000,  0.011793,
                                    0.000000,  0.000000,  0.988207);
        real_chassis_gamut_matrix = mat3(1.0) * (1.0 - 1.0) + m_ebu_gb * 1.0;   // pkg121 TEST: VCRT_MXK 1 = pkg120 (exact), 0 = identity (no phosphor-primary cross terms)
    }
    linear_electron = max(linear_electron, vec3(0.0));


    float scalar_beam_current = incoming_transit.a;

    // REMOVED: independent_cutoffs used to be added here, post-gamma-decode,
    // in linear-light space -- mathematically wrong (see CathodePass, where
    // NANAO_R/G/B_CUTOFF now lives, added correctly BEFORE the gamma exponent,
    // matching the established L=K*(cutoff+gain*raw_in)^gamma formula).
    // v32: CHASSIS_BRIGHT and SUB_BRT removed from here. They were a linear-light add ahead of the mesh multiply: wrong domain, and deleted at black (mesh = 0).
    // They now live in CathodePass's drive-voltage sum (with G2 and the cutoffs), so they shift the signal in the right domain and reach black via the pedestal floor below.
    vec3 final_mix = max(linear_electron, vec3(0.0));
    vec3 s135_direct = max(linear_electron, vec3(0.0));   // v32i: the beam's own (direct) signal, before halation is added

    // v32b: steps in units of the half-viewport grid (the physical halation / edge length scale), not of this
    // buffer's pixel: identical to v32 when this buffer is 0.5 x 0.5 viewport, unchanged in screen units when the
    // beam buffer is taller (line-structured Electron).
    // s143 r8: Chroma now runs on the fixed 2160-row grid, so the halation step is fixed in physical screen units (2 rows of 2160), independent of output size. Identical to r6c at 2160p.
    vec2 hv_px = vec2((2.0/2160.0) * params.FinalViewportSize.y * params.FinalViewportSize.z, 2.0/2160.0);
    vec2 step_x1 = vec2(hv_px.x, 0.0);
    vec2 step_y1 = vec2(0.0, hv_px.y);
    vec2 step_x3 = vec2(hv_px.x * 3.0, 0.0);
    vec2 step_y3 = vec2(0.0, hv_px.y * 3.0);
    bool is_interlaced_real = (texture(ElectronPass, vec2(1.5*SRC_SIZE.z, 0.5*SRC_SIZE.w)).a > 0.5);

    // v19: halation is light scattered inside the glass faceplate AFTER the phosphor emits;
    // it does not depend on the scan rate. v18 keyed it to the detected sync class
    // (15k 0.060/0.090 ... 31k 0.117/0.175), which gave 480p twice the halation of 480i
    // (+19 vs +9.5 nits at white) and was the main part of the prog-vs-interlaced gap.
    // Fixed at the Astro/Nanao native 24 kHz class values (previously fitted, v312.20).
    const float halation_tight = 0.1133;
    const float halation_wide  = 0.1699;

    {
        const float TAP_WEIGHT_HAL = 4.0 + 4.0 * 0.707106;
        vec3 tight_h = vec3(0.0), wide_h = vec3(0.0);
        tight_h += halation_tap_sample(ElectronPass, uv - step_x1);
        tight_h += halation_tap_sample(ElectronPass, uv + step_x1);
        tight_h += halation_tap_sample(ElectronPass, uv - step_y1);
        tight_h += halation_tap_sample(ElectronPass, uv + step_y1);
        tight_h += halation_tap_sample(ElectronPass, uv + (step_y1-step_x1)) * 0.707106;
        tight_h += halation_tap_sample(ElectronPass, uv + (step_y1+step_x1)) * 0.707106;
        tight_h += halation_tap_sample(ElectronPass, uv + (-step_y1-step_x1)) * 0.707106;
        tight_h += halation_tap_sample(ElectronPass, uv + (-step_y1+step_x1)) * 0.707106;
        wide_h += halation_tap_sample(ElectronPass, uv - step_x3);
        wide_h += halation_tap_sample(ElectronPass, uv + step_x3);
        wide_h += halation_tap_sample(ElectronPass, uv - step_y3);
        wide_h += halation_tap_sample(ElectronPass, uv + step_y3);
        wide_h += halation_tap_sample(ElectronPass, uv + (step_y3-step_x3)) * 0.707106;
        wide_h += halation_tap_sample(ElectronPass, uv + (step_y3+step_x3)) * 0.707106;
        wide_h += halation_tap_sample(ElectronPass, uv + (-step_y3-step_x3)) * 0.707106;
        wide_h += halation_tap_sample(ElectronPass, uv + (-step_y3+step_x3)) * 0.707106;
        tight_h /= TAP_WEIGHT_HAL;
        wide_h  /= TAP_WEIGHT_HAL;
        // beam_scatter_gain now applied per-tap inside halation_tap_sample,
        // not as a single center-pixel-based scalar here.
        // pkg97 INTEGRATION (2026-11-18) LAW1: the 0.4 / 1.1 mm halation taps are NOT run (PARITY agent): they are not faceplate halation. The faceplate Monte Carlo (13.3 mm glass, n 1.52, tint 39 pct, rho 0.5)
        // puts 0.5 pct of the halo flux inside 4 mm; the physical halo is cm-scale and is the veil passes (stray light at 2..64 mm equals the MC kernel). The weights were sized to an old flat-field level (unsourced stand-in).
        // Derived value under LAW1 = 0 (T3). No gain compensation is needed because the VOLTAGE patch makes line normalisation exact (VCRT_GAIN 1.0) and halation was energy-conserving there. HAL_LIGHT stays a pkg94-path switch.
    }
    vec3 cross_fused_signal = final_mix;

    // REMOVED (v312.25): this was a second, complete, correctly chassis-aware
    // gamut matrix selection -- confirmed, via direct grep, NEVER applied to
    // anything, dead code. Its real, intended function is now correctly
    // fulfilled earlier (real_chassis_gamut_matrix, applied to
    // linear_electron) -- see that fix's own real, complete explanation.
    // RESTORED (v312.37): stage2_knee reverted back in. v312.33's own
    // "M51387P has only one white-peak stage" reasoning is still real and
    // correct about that specific chip's own architecture -- but direct,
    // confirmed evidence (user-provided, confirmed-working file copy)
    // shows this exact combination (wp_knee=0.5667 in CathodePass, this
    // stage2_knee=0.75 here) is where the real Lambert falloff and real
    // phosphor trails were both simultaneously confirmed working. With
    // wp_knee restored to 0.5667 (much less aggressive than tonight's own
    // 0.4789 re-tuning), the earlier "two knees over-compressing" concern
    // may no longer even apply at these real, working values -- but
    // either way, the confirmed-working combination takes precedence over
    // a since-reverted, self-inflicted knee re-tuning's own reasoning.
    vec3 cross_fused_gm = max(cross_fused_signal, vec3(0.0));

    // UPDATED (v312.38): stage2_knee's own real position in the signal
    // chain (after halation is added, before baseline_mesh) places it
    // physically adjacent to this file's own, later, real, sourced
    // phosphor-saturation modeling (g_sat_knee/b_sat_knee, US Patent
    // 5712691) -- confirmed via that same source: RED is approximately
    // LINEAR at real excitation levels (negligible real saturation),
    // only G/B genuinely saturate. stage2_knee, unlike g_sat/b_sat, was
    // compressing all three channels including R -- inconsistent with
    // this file's own, already-sourced real per-channel data. R excluded
    // here, matching that real, established pattern. Directly, harness-
    // tested against the confirmed-working falloff before applying:
    // real, modest change (5.2%->4.6%), not the kind of clear regression
    // found when testing gun_matrix_drives' own "obvious fix" earlier in
    // this same audit -- kept as a real, sourced, low-risk improvement.
    // stage2_knee's own position/magnitude (0.75) remains otherwise
    // unsourced, per this file's own, existing, honest flag.
    const float stage2_knee = 0.75;
    // v13: stage2_knee MOVED INTO ElectronPass (v41), where it is evaluated on the continuous scanline profile (alias-free). Disabled here.
    vec3 stage2_mask_early = step(vec3(stage2_knee), cross_fused_gm) * vec3(0.0, 0.0, 0.0);
    cross_fused_gm = mix(cross_fused_gm,
                          vec3(stage2_knee) + (1.0 - stage2_knee) * tanh((cross_fused_gm - vec3(stage2_knee)) / (1.0 - stage2_knee)),
                          stage2_mask_early);

    // itself reverted -- directly, clearly confirmed at the glass
    // (twice) to cause real, severe regressions (blurry, overblown,
    // wrong colors, wrong EOTF, wrong IRE, wrong gamma). My own dimensional
    // reasoning for that fix may still have been correct in principle,
    // but the specific implementation was wrong and I don't yet have a
    // properly-verified real fix -- reverting to the original, known
    // baseline rather than continuing to defend a change confirmed
    // broken at the glass. This progressive-content path once again
    // uses BeamGridPass's own real, direct, raw detail (an absolute
    // value, not a ratio) -- the real, dimensional-consistency concern
    // remains honestly open, but is not resolved by this attempt.
    // v18: interlaced content now uses the SAME baseline as progressive (BeamGridPass^2.4). The old interlaced branch used a local
    // sharpness ratio (~1.0), which skipped the per-channel colour compression and level: harness gold (1,0.7,0.2) at 480 lines came out
    // (0.95,0.94,0.65), hue 84.6 deg vs 44.8 deg at 240p, 2x too bright (confirmed at the glass: blown out, weird colours).
    vec3 grid_rgb = vec3(0.0);
    vec3 baseline_mesh;
    if ((1.0) > 0.5) {
        baseline_mesh = vec3(1.0);
    } else {
        baseline_mesh = pow(max(grid_rgb, vec3(0.0)), vec3(signal_gamma_live));
    }
    // v32i: tone gain on the DIRECT signal only (halation glow and persistence trails are emitted light, not signal-driven at this pixel, so they are not lifted).
    // v32k: the gun law acts on the DRIVE (per source pixel), before the spot convolution -- key it on the unshaped content signal (SignalMetaPass), not on the
    vec3 phosphor       = cross_fused_gm * baseline_mesh;
    vec3 law1_floor = vec3(0.0);   // pkg95c


    // v17: MESH_GAIN_CURVE luminance compensation REMOVED (preset ran it at 1.0 = identity; its pow(0,0) was undefined for black pixels).


    {
        float eff_sync_meta_2 = texture(ElectronPass, vec2(0.5*SRC_SIZE.z, 0.5*SRC_SIZE.w)).a;
        float eff_sync_decoded_2 = eff_sync_meta_2 * 2.0 + 1.0;
        float step_sync_1 = clamp((eff_sync_decoded_2 - 1.0) / 1.0, 0.0, 1.0);
        float step_sync_2 = clamp((eff_sync_decoded_2 - 2.0) / 1.0, 0.0, 1.0);
        // v14: PHYSICAL INTER-FRAME CARRY-OVER (energy basis). Source: US5825124 Table 1 (Sony, standard P22, measured to 16 ms): fraction of a pixel's
        // emitted energy still to come after t:  red 0.25% @8 ms, 0% @16 ms;  green 0.95% @8, 0.6% @16;  blue 0.9% @8, 0.5% @16.  The energy that lands in the
        // FOLLOWING frame is S(16.7 ms) - S(33.4 ms): red ~0; green 0.6% - ~0.22% (8->16 ms slope extended one frame) = ~0.38%; blue 0.5% - ~0.15% = ~0.35%
        // (bounded above by S(16): green <= 0.6%, blue <= 0.5%).  Replaces the v13 floors (R 2.19%, G/B 0.129%), which were tau/T_frame duty ratios
        // (369 us / 16.8 ms and 21.7 us / 16.8 ms), not an energy carry-over, and which had red 5x ABOVE green/blue (opposite of the measured ordering).
        // Kuhn 2002's power-law fit is NOT used here: it is extrapolated beyond its ~2 ms measured window and implies ~40% of green/blue energy after one frame,
        // contradicting the measured table by ~70-90x. Independent of sync rate (frame period ~16.7 ms in every mode).
        // v15 HYBRID (user-valued look + physical tails):
        //  RED   = the original STYLISED floor (2.19% / 2.12% / 2.22% by sync mode; tau_R/T_frame). NOT physical: US5825124 Table 1 gives red 0% after 16 ms. Kept because it is
        //          the valued warm trail / warm colour weight of the look (v312.37 note: Truxton 2 bullet trails); survey of the libretro slang CRT shaders shows visible frame-level
        //  GREEN/BLUE = PHYSICAL next-frame energy carry-over (green 0.38%, blue 0.35%; US5825124 Table 1, 8->16 ms slope extended one frame; bounds <= 0.6% / 0.5%).
        float floor_R = mix(0.02194, mix(0.02123, 0.02221, step_sync_2), step_sync_1);
        float floor_G = 0.0038;
        float floor_B = 0.0035;
        // WHITE-BALANCE PRESERVATION: a static image settles at L/(1-f). The chassis white balance (x 0.274, y 0.280 at the glass) was calibrated with the OLD floors
        // present (static red +2.2%), so removing them would shift the calibrated white point. The operator calibrates with gains, so the old static level is
        // re-expressed as a gain: comp = (1-f_new)/(1-f_old) per channel (R 1.0224, G 0.9975, B 0.9978 at 15 kHz; follows the old per-sync values).
        float old_floor_R = mix(0.02194, mix(0.02123, 0.02221, step_sync_2), step_sync_1);
        float old_floor_G = mix(0.00129, mix(0.00125, 0.00131, step_sync_2), step_sync_1);
        vec3 persist_wb_comp = (vec3(1.0) - vec3(floor_R, floor_G, floor_B)) / (vec3(1.0) - vec3(old_floor_R, old_floor_G, old_floor_G));
        // pkg97 PARITY (2026-11-18) LAW1 ONLY: ENERGY-CONSERVING INTERLACE_LINES-frame carry. Real phosphor emission MOVES energy into the next frame, it does not create it: a fraction f of a pixel's emitted energy lands in the
        // following 16.7 ms window and (1 - f) in its own, so a static image reads exactly the drive (L = (1-f) E + f L -> L = E). The pkg94 wb-comp (1-f_new)/(1-f_old) made a static image read drive / (1 - f_old): red +2.24 pct
        // over green and blue (measured in the LAW1 chain at W255, see REPORT_parity), a stylised red value baked in as a 'white balance'.
        // f per phosphor, T2 US5825124 Table 1 (Sony, standard P22, energy still to come after 16 ms): red ~0 (table: 0 %), green 0.6 %, blue 0.5 % bounds; next-frame share G 0.38 %, B 0.35 % as coded above (slope 8->16 ms extended one frame).
        // pkg98 PERSIST (LAW1 only). S1 = energy of one flash still to come one frame period (16.67 ms) after the excitation, per phosphor. T2: US5825124 Table 1 (Sony, standard P22 phosphors: afterglow as a fraction of the level
        // at cessation, which for a linear phosphor under sustained excitation is the energy still to come): G ZnS:Cu,Al 0.95 % @ 8 ms, 0.60 % @ 16 ms; B ZnS:Ag 0.90 % / 0.50 %; R Y2O2S:Eu 0.25 % / 0 % (< 0.05 %). T3: the tail between
        // the two points is a power law S ~ t^-p, p = ln(S8/S16)/ln 2 = 0.663 (G), 0.848 (B); S(16.67 ms) = S16 (16.67/16)^-p = 0.584 % (G), 0.483 % (B). RED = 0: the table gives 0 % at 16 ms (bound < 0.05 %, below one 8-bit code);
        // the old 2.19 % red floor (tau_R/T_frame stylisation) is not carried. T(frame) = 1/60 s (RetroArch presents at the core rate).
        // pkg125: red is the T3 upper bound of the table's '0 (< 0.05 %)' at 16 ms (S(16.67) = 4.55e-4), not 0; pkg129: VCRT_TAILS = 1 selects the T4 stand-in = pkg94's own single-step trail (S1 0.165 / 0.0723 / 0.0679; was the red-only 0.0219, a mis-measurement). Same constants as vcrt_persist_tail.slang.
        // Tail state from vcrt_persist_tail.slang (alpha marker 2.0). Valid -> two-state heavy-tail model (tail added to the direct emission, before the matrix); not valid -> one-pole fallback on the previous output.
        vec4 law1_tail_t = ((1.0) > 0.5) ? texture(BeamGridPass, uv) : vec4(0.0);   // pkg141: states 1 and 2 (G1, B1, G2, B2) x TAIL_SCALE
        vec4 law1_tb = ((1.0) > 0.5) ? texture(TailPassB, uv) : vec4(0.0);           // pkg141: state 3 (G3, B3), red, marker alpha 2.0; x TAIL_SCALE
        bool law1_tail_ok = ((1.0) > 0.5) && (law1_tb.a > 1.5);
        if ((1.0) > 0.5) {
            vec3 s194_s1 = s194_persist_s1(s194_u());
            floor_R = s194_s1.r; floor_G = s194_s1.g; floor_B = s194_s1.b;
            vec3 f_eff = vec3(floor_R, floor_G, floor_B);   // pkg125: interlaced content persists like any other (the phosphor does not know the scan mode); was 0 on interlaced = a hard zero
            persist_wb_comp = vec3(1.0) - f_eff;   // a static image reads exactly the drive: L = (1-S) E + S L
        }
        phosphor *= persist_wb_comp;
        if (law1_tail_ok) {
            // pkg141: the tail is the sum of three exponential states per colour (power-law remaining energy, see vcrt_persist_tail.slang), stored as TAIL_SCALE x T in half float
            vec4 law1_ta = max(law1_tail_t, vec4(0.0));
            vec3 law1_tc = max(law1_tb.xyz, vec3(0.0));
            vec3 law1_tail_sum = vec3(law1_tc.z, law1_ta.x + law1_ta.z + law1_tc.x, law1_ta.y + law1_ta.w + law1_tc.y) * (1.0 / 4096.0);
            phosphor += law1_tail_sum;   // T: energy of earlier flashes landing in this window (clean linear tube-RGB, matrix and grain applied below like any emitted light)
        }   // T: energy of earlier flashes landing in this window (clean linear tube-RGB, matrix and grain applied below like any emitted light)

        // REVERTED (v312.41): v312.40's own gamma-encode removal is
        // itself reverted (see that fix's own site for full reasoning)
        // -- ChromaPassFeedback again carries real, gamma-encoded output,
        // restoring the real decode this term needs.
        vec3 prev_gamma    = law1_tail_ok ? vec3(0.0) : max(texture(ChromaPassFeedback, uv).rgb, vec3(0.0));   // pkg98: no read of the dirty output texture when the clean tail state carries the persistence (saves one full-size fetch)
        vec3 prev_phosphor = pow(prev_gamma, vec3(1.0 / V40_EXP));   // V40: feedback holds display-linear D = Lc^V40_EXP

        vec3 floor_spatial = prev_phosphor * vec3(floor_R, floor_G, floor_B);
        if (law1_tail_ok) floor_spatial = vec3(0.0);   // pkg98: the two-state tail replaces the one-pole carry on the output texture

        // v11 TATE FIX: the gap-fill edge detector must look ACROSS the scan lines (that is where scanline structure lives). In landscape that is
        // the screen vertical (step_y1); in TATE the lines run vertically, so across-line neighbours are screen-horizontal (step_x1). Previously the
        // detector always used step_y1: in TATE it saw no edges, edge_gate stayed open and the persistence floor leaked into the scanline gaps
        // (gap luminance +9% vs the identical landscape tube, measured).
        vec2 step_cross = (params.TATE > 0.5) ? step_x1 : step_y1;
        vec3 edge_n = max(texture(ElectronPass, uv + step_cross).rgb, vec3(0.0));
        vec3 edge_s = max(texture(ElectronPass, uv - step_cross).rgb, vec3(0.0));
        vec3 edge_here = linear_electron;
        float local_edge_strength = max(max(
            abs(edge_here.r - edge_n.r) + abs(edge_here.r - edge_s.r),
            abs(edge_here.g - edge_n.g) + abs(edge_here.g - edge_s.g)),
            abs(edge_here.b - edge_n.b) + abs(edge_here.b - edge_s.b));
        float edge_gate = 1.0 - clamp(local_edge_strength * 3.0, 0.0, 1.0);

        float gap_field_offset = mod(float(params.FrameCount), 2.0);
        vec2 s119_gp = warped_uv - s119_gs;   // s119: displaced content coordinate, as in ElectronPass
        if (s250_mw != 1.0) s119_gp = (params.TATE > 0.5) ? vec2(0.5 + (s119_gp.x - 0.5) / s250_mw, s119_gp.y) : vec2(s119_gp.x, 0.5 + (s119_gp.y - 0.5) / s250_mw);   // pkg250: visible window, applied after the tube geometry (as in ElectronPass)
        float gap_scan_pos = mix(s119_gp.y * params.SignalPassSize.y,
                                  s119_gp.x * params.SignalPassSize.x,
                                  params.TATE);
        float gap_row_parity = mod(floor(gap_scan_pos), 2.0);
        float gap_gate = (gap_row_parity == gap_field_offset) ? 0.0 : 1.0;

        // REVERTED (v312.37): v312.34's "universal scaling" is itself
        // reverted -- direct, confirmed evidence (user-provided,
        // confirmed-working file copy) shows the real, working phosphor
        // trail effect (e.g. bright bullets in Truxton 2) depended on
        // floor_spatial being UNSCALED for progressive content, exactly
        // as it was before v312.34. v312.34's own physics reasoning (P22
        // luminous decay alone, honestly computed, is negligible past one
        // frame) is still real and correct on its own terms -- but the
        // visible, desired trail effect this codebase actually produces
        // is not modeling strict luminous decay; it's a legitimate,
        // own, separately much-larger AfterglowPass defaults. Scaling it
        // down to true physical accuracy silently deleted a real,
        // confirmed, valued visual feature. REAL_P22_GAP_RETENTION_SCALE
        // stays is_interlaced-only, matching its own real, original, narrower
        // purpose (interlaced gap-filling) -- not applied to progressive
        // content at all.
        const float REAL_P22_GAP_RETENTION_SCALE = 0.000002644;
        if (is_interlaced_real) {
            floor_spatial *= edge_gate * gap_gate * REAL_P22_GAP_RETENTION_SCALE;
        }

        if ((1.0) > 0.5) law1_floor = floor_spatial;   // pkg95c: panel-RGB term, added after the matrix
    }


    // FIX (v312.27): real, confirmed backwards physics found and corrected,
    // then properly re-derived with real, sourced, PER-CHANNEL data (the
    // v312.26 uniform-knee version was itself an unsourced approximation,
    // corrected here on direct request for a proper investigation).
    // Real, direct, quantitative source (US Patent 5712691, CRT blue-phosphor
    // defocusing/color-balance art, citing real, measured P22-family
    // saturation curves): RED is confirmed approximately LINEAR ("a very
    // good approximation") -- negligible real saturation in normal range.
    // GREEN follows a real, measured SQUARE-ROOT saturation curve. BLUE
    // saturates at a real, confirmed MUCH LOWER threshold than red/green,
    // also square-root-shaped, with luminance approaching constant at
    // saturation ("even as current density increases, blue luminance
    // remains approximately constant"). This directly confirms phosphor
    // saturation is NOT a single, uniform effect across channels -- the
    // v312.26 fix's uniform tanh-knee (same value for R/G/B) was itself an
    // unsourced simplification. Implemented here as: R unchanged (real,
    // sourced near-linear response); G and B compressed via a real
    // sqrt-based saturation, with B's saturation point set lower than G's,
    // matching the real, documented, differential threshold. HONEST, NOT
    // FULLY DERIVED: the real patent confirms the FUNCTIONAL FORM (sqrt)
    // and RELATIVE ordering (B saturates before G, R least) directly and
    // quantitatively -- the exact saturation thresholds in this codebase's
    // own normalized [0,1] space are not given by the source (real
    // measurements were in absolute beam current, Amps/cm2, not portable
    // without this tube's own real current calibration) -- these specific
    // threshold values (0.85 G, 0.55 B) are a reasoned starting point
    // honoring the real, sourced ordering and functional form, not a
    // precisely-sourced number, and need real, harness + at-the-glass
    // validation.
    float g_sat_knee = 0.85;
    float b_sat_knee = 0.55;
    // v32r: the sqrt knee was INVERTED (k + sqrt((x-k)(1-k)) >= x for x <= 1: a lift of up to +17 % in blue, only compressive above 1.0). Replaced by the C1 sqrt-law
    // saturation f = k + (sqrt(1 + 2 u) - 1), u = x - k: slope 1 at the knee (continuous), sqrt asymptote above, always <= x. Same thresholds (G 0.85, B 0.55), R linear.
    // VOLTAGE 2026-11-18 (LAW1 only): the G/B knees above are the v32r 'reasoned starting point' (unsourced magnitude, see comment above). Applied to the white field they remove 2.4 % of B and 0.1 % of G at full white
    // (measured, W255 R/G/B 0.931/0.922/0.900 with, 0.931/0.923/0.922 without) while the chassis grey-scale (service-menu drive, T1) balances the guns TO neutral at the white window, so a static per-colour
    // droop at white is cancelled by the drive setting. T3: white-balanced. The differential phosphor saturation below white (H1) is OPEN: needs a current-density law with a sourced Js (see REPORT_voltage.md).
    const bool law1_no_knee = ((1.0) > 0.5);
    if (phosphor.g > g_sat_knee && !law1_no_knee) {
        phosphor.g = g_sat_knee + (sqrt(1.0 + 2.0 * (phosphor.g - g_sat_knee)) - 1.0);
    }
    if (phosphor.b > b_sat_knee && !law1_no_knee) {
        phosphor.b = b_sat_knee + (sqrt(1.0 + 2.0 * (phosphor.b - b_sat_knee)) - 1.0);
    }

    // REVERTED (v312.41): v312.40's "double-encode" diagnosis was wrong,
    // confirmed via a real, severe at-the-glass regression (gamma
    // overshoot, raised blacks, wrong white point, wrong IRE, wrong
    // colors) that directly contradicted the harness's own, positive
    // reading -- properly debugged rather than blindly reverted. Direct,
    // complete trace of deconvergence.slang's own real code (not just
    // the final PANEL_GAMMA line originally focused on) confirms: its
    // very first operation on "color" (line 807, pow(color, mask_gamma/
    // gamma_in)) directly, explicitly assumes gamma-encoded input, and
    // its entire real, internal processing chain (mask multiply, bloom/
    // glow addition, brightboost, dark_compensate) is built to operate
    // in that same, gamma-encoded space throughout. The final PANEL_GAMMA
    // re-encode (line 893) is not a duplicate of this pass's own encode
    // -- it is a genuinely separate, later, real display-calibration
    // correction, applied AFTER that entire real gamma-space processing
    // chain is complete. There was never a real double-encode; there
    // were two different, correctly-placed real operations, and v312.40
    // removed the one everything downstream genuinely depends on.
    // Restored to its real, original, correct form.
    vec3 gamma_output = pow(max(phosphor, vec3(0.0)), vec3(V40_EXP));   // V40: display-linear D = Lc^(2.2/2.4/2.4); the old double encode (Lc^(1/2.4) here, ^(1/2.4) in deconvergence, panel ^2.2) collapsed into one exponent; deconvergence now encodes once (PANEL_GAMMA 2.2)
    if ((1.0) > 0.5) gamma_output = vcrt_gamut_ebu(max(gamma_output, vec3(0.0))) + law1_floor;   // pkg95c: tube phosphor RGB -> panel RGB, once, on the total emitted light
    vec3 v40_enc = pow(gamma_output, vec3(1.0 / 0.916667));   // the old encoded value (D^(1/0.9167) = Lc^(1/2.4)), kept only to key the toe/shoulder/mask-alpha exactly as before
    // s142 PHOSPHOR-DOT GRAIN (replaces the GRAIN parameter; CRT physics only).
    // PHYSICS: the screen is a mosaic of phosphor dots, one per colour per triad, each a layer of ~8 um particles (P22: 7.5 / 8 / 8 um median, Phosphor Technology).
    // The number of emitting particles in a dot is finite, so dot luminance varies dot to dot by 1/sqrt(N) (Poisson). The pattern is fixed on the glass
    // (identical every frame) and independent for R, G and B (different dots). Beam shot noise is negligible (~6e7 electrons per dot dwell, 0.013 %), so there is
    // no brightness-dependent term and no per-frame noise.
    //   dot diameter 0.30-0.40 mm (mask hole ~0.3 mm, dot 'somewhat larger than the hole shadow'), one particle layer (screen weight 3-4 mg/cm2 of 6-8 um particles)
    //   -> N ~ 1000-1800 emitting particles -> sigma_dot = 2.4-3.2 %; taken as 2.8 % (MID of the range; dot diameter and layer count are the two UNSOURCED inputs).
    // CELL: one cell per triad, 0.72 mm pitch (MS9-29 tube M68JUA068X), delta rows 0.72*sqrt(3)/2 apart, odd rows shifted half a pitch. Screen height 405 mm, so
    //   mm per output pixel = 405 / min(viewport w, h) -- the pattern is fixed to the glass and does not change with output resolution or TATE.
    // INJECTION: the Chroma exit value reaches the display with a measured local gain of ~0.93-1.05 in light (bench, flat fields 25-50 %, per channel; the downstream transfer is
    //   compressive), so sigma_exit = sigma_dot / 0.95 puts the dot variation on the screen at its physical strength. At white the stock Deconvergence
    //   hard clip removes the positive half (measured 0.5-0.7 %).
    const float DOT_SIGMA_LIGHT = 0.028;
    const float DOT_SIGMA_EXIT  = DOT_SIGMA_LIGHT / 0.95;
    const float TRIAD_PITCH_MM  = 0.72, TRIAD_ROW_MM = 0.72 * 0.8660254, SCREEN_H_MM = 405.0;
    // V40 rev 5: the cell is the mask lattice's own cell (same coordinate as deconvergence.slang: output height or VCRT_MRES, lattice scaled up to VCRT_MPXMIN px per triad, laid in the
    // warped glass coordinate). Delta mask: one cell per triad (all three colours). Slot mask: one cell per colour stripe per slot period (stripes staggered half a period). Grille: one
    // cell per colour stripe per VCRT_PV of its length. A colour's own cell index is used for its own channel.
    int   gmt = int(params_mt() + 0.5);
    float g_ph = (gmt == 0) ? TRIAD_PITCH_MM : global.VCRT_PH;
    // pkg249: the lattice is laid on the tube face (this pass renders the face: OutputSize.y rows), not on the viewport the face sits in (same rounding as vcrt_output.slang s249_face)
    vec2  s249_want  = vec2(floor(params.OutputSize.y * ((params.TATE > 0.5) ? 0.75 : (4.0 / 3.0)) + 0.5), params.OutputSize.y);   // pkg256: the face = this pass's own rows x the tube aspect (same rounding as s249_face in vcrt_output.slang)
    float s249_k     = min(1.0, min(params.FinalViewportSize.x / s249_want.x, params.FinalViewportSize.y / s249_want.y));
    vec2  s249_face  = (s249_k < 1.0) ? floor(s249_want * s249_k + 0.5) : s249_want;
    float mm_per_px  = global.VCRT_SCRH / (global.VCRT_MRES > 0.5 ? global.VCRT_MRES : min(s249_face.x, s249_face.y));
    if (global.VCRT_MPXMIN > 0.0) mm_per_px = min(mm_per_px, g_ph / global.VCRT_MPXMIN);
    vec2  mm_w0;   // Change 13 (V40 maskgeo experiment; VCRT_MGEO = 0 default: unchanged)
    if (1.0 > 0.5) mm_w0 = (params.TATE > 0.5) ? MaskGlass(uv.yx, global.VCRT_MPG, global.VCRT_MPGY, global.VCRT_MRAD).yx : MaskGlass(uv, global.VCRT_MPG, global.VCRT_MPGY, global.VCRT_MRAD);
    else                           mm_w0 = mix(uv, Warp(uv), 1.0);
    vec2  mm_pos     = mm_w0 * s249_face * mm_per_px;
    if (params.TATE > 0.5) mm_pos = mm_pos.yx;   // tube turned 90 degrees: lattice axes swapped
    vec3  dot_z;
    if (gmt == 0) {
        float trow       = floor(mm_pos.y / TRIAD_ROW_MM);
        float tcol       = floor((mm_pos.x - 0.5 * TRIAD_PITCH_MM * mod(trow, 2.0)) / TRIAD_PITCH_MM);
        ivec2 hc = ivec2(tcol + 1.0, trow);
        dot_z = vcrt_grain_z(hc, hc, hc);   // all three colours share the triad cell
    } else {
        ivec2 gc[3];
        for (int ch = 0; ch < 3; ch++) {
            float xr = mm_pos.x - (float(ch) + 0.5) * (1.0 / 3.0) * g_ph;
            float ii = floor(xr / g_ph + 0.5);
            float yr = mm_pos.y - ((gmt == 1) ? mod(ii, 2.0) * 0.5 * global.VCRT_PV : 0.0);
            float jj = floor(yr / global.VCRT_PV + 0.5);
            gc[ch] = ivec2(ii + 1.0, jj + 1.0);
        }
        dot_z = vcrt_grain_z(gc[0], gc[1], gc[2]);
    }
    gamma_output *= max(1.0 + DOT_SIGMA_EXIT * clamp(dot_z, -3.0, 3.0), vec3(0.0));

    // v32v: LIVE AUTOMATIC BRIGHTNESS LIMITER from the frame's own beam current (hv_load_prev = frame-mean linear beam current / full-field-white value,
    // measured every frame in this pass, EMA tau 13 frames). SOURCE: MS9-29 manual, service step I-2/I-3 and spec 2-3-5: 42 +-2 ft-L in a 180x180 mm window
    // (14.77 % of the 540.8x405.6 mm raster) against 21 +-1 ft-L full field (ABL VR205): window:field = 2:1 (MS-2931 manual: 60:30, same ratio). Law
    // s(A) = 1 / (1 + K max(0, A - A_w)), K = (2 - 1) / (1 - A_w) = 1.173, through both manual points. MECHANISM (EIZO MS-2931 p.IV-3): the sensed cathode current
    // lowers the video gain ahead of the cathode, so it is a light multiplier on EVERY pixel of the frame, driven by the frame's APL -- a small bright
    // object on a dark frame keeps its full light, the same object in a bright frame loses up to half. The per-pixel brightness that drives the mask (out_alpha) is
    // taken AFTER this multiply, so the triad mask follows the limited light. Before v32v the window:field ratio of the cascade was 1.05:1 (bench).


    // lum_eff_new now computed once at the top of main() (see there) -- moved, not duplicated.

    // FIX (v312.29): real, root-cause fix, found on direct correction that
    // own, original pass -- reads Source's (this pass's) alpha channel
    // expecting real, per-pixel brightness (its own mx0/mx1/mx2 logic,
    // used to make the shadow mask correctly weaken/bloom with real
    // brightness). This pass was instead passing through
    // "true_interlace_alpha" (BeamGridPass's own alpha) for every
    // ordinary pixel -- confirmed, directly, to be entirely unused
    // downstream (checked every real read of this pass's own output and
    // feedback texture; nothing, anywhere, reads it for ordinary pixels).
    // Confirmed via direct harness probe this caused a real, severe
    // brightness overstatement (57x at 10% IRE), incorrectly weakening
    // the mask's real contrast structure exactly where it should be
    // strongest, and was the real, root cause of "washed out, flat, dull"
    // reported at the glass. Fixed at the source: ordinary pixels now
    // output real brightness (matching deconvergence.slang's own igc()
    // computation: pow(max(r,g,b), gamma_c)) instead of unused metadata.
    // REMOVED (v312.37): v312.35/36's NANAO_DRIVE-as-final-stage
    // architecture (and its resulting IRE-monotonicity clamp) is reverted
    // -- both were built to solve a saturation conflict that only existed
    // because of this session's own combined_gain/wp_knee re-tuning in
    // CathodePass, now itself reverted. NANAO_DRIVE is restored to its
    // real, original, confirmed-working position (CathodePass, folded
    // into combined_gain via subcontrast_deviation).

    // core output: alpha x1.05 -> 104,217 NaN pixels). His core never exceeds 1.0 in either. alpha is used directly as a mix() factor
    // (mx/mxg) throughout his mask/brightboost logic, where values outside [0,1] extrapolate. Clamped at the source.
    // s143 r6c: TOE LIFT (1.40) and SHOULDER (0.13), both LOCKED constants (no OSD parameter), keyed on the pixel's brightest channel and applied as ONE common gain to R, G and B, before out_alpha.
    // The r5t toe worked per channel and after out_alpha: it lifted the weak channels of saturated colours (bleaching) and left the mask alpha that Deconvergence reads out of step with
    // the colour. Both curves are built the other way: channel ratios (hue, saturation) are kept and the alpha matches the final colour.
    // TOE (7-45 % IRE): raises the band toward the service-manual black set-up (video black at cut-off, b ~ 0), where the chain sat ~40-55 % under CRT-centre light.
    //   hump = smoothstep(0.0002,0.0015,m) * exp(-m/0.035) * (1 - smoothstep(0.08,0.20,m)),  gain = 1 + 1.40 * hump.   Zero (gain exactly 1) for m >= 0.20.
    //   hump = smoothstep(0.55,0.75,m) * (1 - smoothstep(0.75,0.92,m)) (0.92 = just above the Astro white drive 1/brightboost1 = 0.909),  gain = 1 - 0.13 * hump.   Zero below m = 0.55.
    // The two bands never overlap (toe ends at 0.20, the toe's own lift peaks well under 0.55), so both read the same m and ONE gain multiplies once.
    // Each hump is exactly 0 (gain exactly 1.0) outside its band: toe for m <= 0.0002 and m >= 0.20, shoulder for m <= 0.55 and m >= 0.92. Black, mid-tones (0.20-0.55) and the
    // top end (>= 0.92) therefore skip the maths entirely with identical results; the branch is spatially coherent (picture regions), so whole GPU waves skip together.
    // Bit-identical to the r6 two-step form (verified on the rig): where one gain is exactly 1.0 the other is unchanged, and the old second max() returned m unchanged.
    {
        // pkg70 TONE_KEY_OWN (0.0): 0 = r6c, ONE gain keyed on max(R,G,B) (bit-identical to pkg68b); 1 = each gun keyed on its OWN encoded level (independent guns:
        // a gun's toe/shoulder gain must not depend on the other two guns). 0.5 = blend of the two keys. The band shapes, amplitudes and the 0.916667 exponent are unchanged.
        float m_max = max(max(v40_enc.r, v40_enc.g), v40_enc.b);
        vec3  m_k   = mix(vec3(m_max), v40_enc, 0.0);
        vec3  g_t   = vec3(1.0);
        for (int tc = 0; tc < 3; ++tc) {
            float m_t = m_k[tc];
            float g_c = 1.0;
            if (m_t > 0.0002 && m_t < 0.20) {
                g_c = 1.0 + 1.40 * (smoothstep(0.0002, 0.0015, m_t) * exp(-m_t * (1.0 / 0.035)) * (1.0 - smoothstep(0.08, 0.20, m_t)));
            } else if (m_t > 0.55 && m_t < 0.92) {
                g_c = 1.0 - 0.13 * (smoothstep(0.55, 0.75, m_t) * (1.0 - smoothstep(0.75, 0.92, m_t)));
            }
            g_t[tc] = g_c;
        }
        g_t = mix(vec3(1.0), g_t, (0.0));   // pkg85: 0 removes the post-spread tone hump (moved to the gun domain, TN_ON)
        gamma_output *= pow(g_t, vec3(0.916667)); v40_enc *= g_t;   // gain on the encoded value g_t == gain^0.9167 on D
    }
    // pkg195 LIGHT OF THE LINE = (field rate) x (EHT of the line).
    //  FIELD RATE (Talbot-Plateau): the beam charge written per pixel per field is fixed by the video level, so the time-averaged luminance is proportional to the number of fields per second: tp = f / 59.94 (T2 law, 1 at the 59.94 Hz default
    //   the chain is calibrated at; 50 Hz = 0.834).  The panel shows each field as a frame, so the average light is the gain on the frame.
    //  EHT: the anode voltage while this line is written is V0 (1 - D).  Phosphor efficiency goes as V^N, N = V / (V - V_dead) = 1.06 (T3: V_dead 1.6 kV for the aluminised P22 phosphors, V 28.5 kV) and the same beam energy is spread over the
    //   larger raster (area 1 / m^2 = 1 - D), so the light of a line goes as (1 - D)^(N + 1) = (1 - D)^2.06 (T3); pkg196 carries the vertical half of the area term in the beam core (spot fixed on the glass), so here the exponent is N + 1/2 = 1.56 with the mean-sag vertical factor restored.  The calibration of the chain (42 ft-L window, 21 ft-L field, flat fields) is the load-weighted mean state of the field, so the gain
    //   is the DEVIATION from that mean: ((1 - D_line) / (1 - D_mean))^2.06.  A flat field is unchanged to the +-1 % of its own top-to-bottom sag; a bright line after a dark band is brighter than one in the middle of a bright block.
    {
        float s195_D  = s195_eht_D((params.TATE > 0.5) ? vTexCoord.x : vTexCoord.y);
        float s195_Dm = texelFetch(EhtSagPass, ivec2(257, 0), 0).r;
        float s195_lam = texelFetch(EhtSagPass, ivec2(258, 0), 0).r * pow((1.0 - s195_D) / (1.0 - s195_Dm), 1.56) * inversesqrt(1.0 - s195_Dm) / ((params.TATE > 0.5) ? s135_sz.y : s135_sz.x);   // pkg197: the H size pot dilutes the light of a line over a longer scan (area 1 / size_along); the cross-line size is in the beam core's pitch. 1.0 at the default pots   // pkg196: the vertical 1/m of the area dilution is now in the beam core (fixed spot, unit-energy lines over the larger pitch): efficiency 1.06 + horizontal 0.5 here, and the reference level of the vertical part restored at the mean sag
        gamma_output *= pow(s195_lam, 0.916667); v40_enc *= s195_lam;   // light gain lam: D = enc^0.916667 as in the toe / shoulder block above
    }
    float real_brightness_for_mask = clamp(pow(max(max(v40_enc.r, v40_enc.g), v40_enc.b), 1.0), 0.0, 1.0);

    bool is_metadata_texel = (uv.x < SRC_SIZE.z) && (uv.y < SRC_SIZE.w);
    bool is_il_texel = (uv.x >= SRC_SIZE.z) && (uv.x < SRC_SIZE.z * 2.0) && (uv.y < SRC_SIZE.w);
    // (metadata texel 2, the frame-mean HV load and its EMA, is retired in pkg195: the EHT drop is solved per scan line in vcrt_eht_sag.slang)

    // pkg144: ABL LOOP, completed as the chassis circuit. State = TWO feedback texels: 3 (alpha) = G, the video gain at the contrast pin (1 = no limiting; what the cathode passes read),
    // 4 (alpha) = V, the SENSE NODE (the RC voltage that tracks the average beam current, units of full-field white at the calibrated contrast). THE CHASSIS LOOP (T1 mechanism: MS-2931 p.IV-3,
    // CXA2069P pin 27 via R225 / C234; MS9-29 VR205/R245/D212/C22x/Q204/Q205 -> M51387P CONT): the cathode current is sensed, filtered by the node RC, thresholded and lowers the video gain AHEAD of the gun:
    //   node          C dV/dt = (I - V)/R           tau = RC (frames; MS-2931 C234 x (R226||R227) = 7.6-10 frames, T3)
    //   control law   V14 = min(V14_pot, Vc0 - S V),  G = 10^((g14(V14) - g14(V14_pot))/20)   (pin voltage, M51387P datasheet gain curve; see the pkg185 block below)
    //   the picture   I = A_d G^p                    A_d = the current the same frame would draw at G = 1 (demand), p = 2.6 (LAW_A1)
    // Why a node and not just "G relaxes": with the loop gain of the clamp (steep: 9 dB/V below 6.7 V) the closed loop settles (1+L) times FASTER than the bare RC, but only once V has charged up to the
    // onset, so a bright flash is drawn at full gain first and then pulled down (the chassis' flash-then-dim); a plain relaxation of G has neither. The node equation is solved IMPLICITLY
    // (backward Euler, h = e^(1/tau) - 1 so the open-loop case is the exact exponential): F(V) = (1+h) V - V_prev - h I(V) is monotone in V, bisection, unconditionally stable at any L.
    // The pot VR205 sets where the full-field point lands: 21 ft-L at MAX contrast+brightness (T1) against 42 ft-L in the 14.8 % window at the calibrated contrast; the max-contrast point is the pot at the top of its range (gain 15 dB).
    // Sensed current = the beam core's own per-pixel payload (ElectronPass.a = (R+G+B)/3 of the linear gun drive, AFTER the limiter): the unweighted sum of the three gun currents, as the chassis
    // senses it (a saturated blue draws as much as a white of the same gun drive; equal gun currents at white assumed, T4), on a 64x36 grid.
    bool is_abl_texel  = (uv.x >= 3.0 * SRC_SIZE.z) && (uv.x < 4.0 * SRC_SIZE.z) && (uv.y < SRC_SIZE.w);
    bool is_ablv_texel = (uv.x >= 4.0 * SRC_SIZE.z) && (uv.x < 5.0 * SRC_SIZE.z) && (uv.y < SRC_SIZE.w);
    float abl_new = 1.0;
    float ablv_new = 0.0;
    if (is_abl_texel || is_ablv_texel) {
        const float ABL_P = 2.6;                                        // gun exponent above the knee (LAW_A1); shapes the approach only, not the fixed point
        float g_prev = texture(ChromaPassFeedback, vec2(3.5 * SRC_SIZE.z, 0.5 * SRC_SIZE.w)).a;
        g_prev = (g_prev < 0.05) ? 1.0 : min(g_prev, 1.0);
        float v_prev = max(texture(ChromaPassFeedback, vec2(4.5 * SRC_SIZE.z, 0.5 * SRC_SIZE.w)).a, 0.0);   // the sense node (0 on the first frame: the RC starts discharged)
        float g_used = mix(1.0, g_prev, global.VCRT_ABL);              // the gain this frame was actually drawn with
        float acc = texelFetch(AblSumPass, ivec2(0), 0).r;   // pkg182: the 64 x 36 point sum (2304 points), formed by the two small passes before this one
        // pkg152: ONE switch (VCRT_ABL 0 = limiter bypassed, 1 = the chassis loop). The loop's constants are the chassis' own and are fixed per tube, not knobs:
        //   onset I_th 0.35 (T4 bracket 0.15..0.46), knee 0.15 x onset (T4), VR205 full-field point 21 ft-L (T1 manual: pot at its set position),
        //   REF / SAT / TAU per chassis (T3 harness-measured current-vs-light at white; loop time constant frames: MS9-29 chassis 3, Sony 8, Eizo 8).
        const float ABL_KNEE_V = 0.05, ABL_FF = 21.0, ABL_VC0 = 12.0, ABL_V14_REF = 7.53, ABL_C_REF = 0.86;
        float abl_ref, abl_sat, abl_tau, abl_c;   // abl_c = the contrast (CHASSIS_CONTRAST) of the preset at which abl_ref was measured: the reference state of the current units
        if (params.CHASSIS_PROFILE > 1.5)      { abl_ref = 1.0431; abl_sat = 1.2417; abl_tau = 8.0; abl_c = 0.909; }   // Eizo MS-2931
        else if (params.CHASSIS_PROFILE > 0.5) { abl_ref = 1.0431; abl_sat = 1.0889; abl_tau = 6.6; abl_c = 0.899; }   // Sony KV-32XBR48; pkg202: tau 6.6 frames = 110 ms = R376 10k x C373 1uF (10 ms, T1 parts) + C376 10uF x 10k (pin-27 filter, T2 datasheet, which of 10k / 1.2k is the filter R not stated) (T3); was 133 ms
        else if (params.CHASSIS_SYNC > 1.5 && params.CHASSIS_SYNC < 2.5) { abl_ref = 1.0431; abl_sat = 1.0825; abl_tau = 3.0; abl_c = 0.899; }   // Nanao MS9-29, 24 kHz (Aero)
        else                                   { abl_ref = 1.0275; abl_sat = 1.0748; abl_tau = 3.0; abl_c = 0.886; }   // Nanao MS9-29, 15 kHz / auto (Astro)
        // pkg195 TALBOT-PLATEAU: the chassis senses the AVERAGE beam current; at a fixed beam current per line the average is proportional to the field rate (the beam is on for the same share of each field, more fields per second).
        // tp = f / 59.94 (1 at the default); the calibration of abl_ref is at 59.94 Hz.
        float i_m = (acc / 2304.0) / abl_ref * texelFetch(EhtSagPass, ivec2(258, 0), 0).r;      // 1 = a full-field white at the calibrated contrast (mean payload measured per tube, T3)
        float ff  = clamp(ABL_FF / 42.0 / abl_sat, 0.2, 1.0);   // the manual's 21 ft-L full field, in current units (light 21/42 of the window level, divided by the tube's light-per-current at white)
        // pkg185 THE CONTRAST DOMAIN IS THE CONT PIN (pin 14 of the video IC), IN VOLTS. Everything the limiter does is a voltage on that one node:
        //   gain          g14(V14) dB, M51387P datasheet (T2 points: 3.0 V -24.4 dB, 6.7 V 9.0 dB, 10 V 15.0 dB = maximum gain; straight in dB between them, T3)
        //   the pot       VR283 (+ the VR204 trim) sets V14_pot = the voltage whose gain is the preset's contrast: V14_REF (7.53 V, the 42 ft-L state, T3) + 20 log10(CHASSIS_CONTRAST / 0.86) dB + the sub-contrast dB.
        //                 (Pot circuit, T3 from the 600 dpi drawing: 12 V - VR283 5k - R288 2.2k - GND, V14 3.67 .. 12 V, centre click 7.83 V; the presets sit at 7.67 .. 7.80 V = the centre click.)
        //   the clamp     the ABL transistors Q204 / Q205 pull the SAME pin down from the supply side: V14 = min(V14_pot, V_cl), V_cl = Vc0 - S * V_sense (an emitter-follower chain: V_cl follows the sense node
        //                 one for one). V_sense is the RC-filtered average beam current (units of a full-field white at the calibrated contrast).
        // The manual fixes ONE point of the clamp (VR205 set for 21 +- 1 ft-L, brightness and contrast at MAX, step I-3): there the pot is at the top (gain 15 dB) and the clamp holds V14 at V_ff, the voltage at which the
        // video gain is ff^(1/p) of the calibrated gain (so I = ff, the 21 ft-L current). The clamp's own ceiling at zero current, Vc0, is bounded: it cannot be below 10 V (the pot's max-gain region would be unreachable)
        // nor above the +12 V rail it is fed from (T4 for the exact value; the limiter is then as stiff as the supply allows, which is the gentlest the circuit can be). S follows: S = (Vc0 - V_ff) / ff.
        // Consequences, all from that one geometry (no onset, knee or loop-gain constant is left to fit): the limiter starts where the clamp meets the pot (I_on = ff - (V14_pot - V_ff) / S), and the gain falls at the datasheet's
        // 1.8 dB/V above 6.7 V and 9.0 dB/V below it. Tier: points T2, interpolation and Vc0 T3/T4. NOT sourced: the sense resistor (hence S); the VR205 position is the manual point itself.
        float g_cal = vcrt_g14(global.CHASSIS_CONTRAST_V) + global.NANAO_SUBCON;   // the pot IS the pin-14 voltage now (pkg186): no ratio -> volts conversion left
        float v_pot = vcrt_g14_inv(g_cal);
        float g_ref = vcrt_g14(ABL_V14_REF) + 6.0206 * log2(abl_c / ABL_C_REF);   // the gain at which a full-field white is 1.0 current unit (the preset's calibrated contrast): the chassis constant, NOT the live pot
        float v_ff  = vcrt_g14_inv(g_ref + 6.0206 * log2(ff) / ABL_P);
        float s_cl  = (ABL_VC0 - v_ff) / ff;
        float g_pot = vcrt_g14(v_pot);
        float dem = i_m * pow(1.0 / g_used, ABL_P);           // demand: the current this frame would draw at G = 1
        float h   = exp(s194_u() / max(abl_tau, 0.1)) - 1.0;   // pkg194: abl_tau is frames at 60 Hz (MS9-29 3 = 50 ms, Sony / Eizo 8 = 133 ms), a fixed time; h = e^(step/tau) - 1
        float lo = 0.0, hi = max(v_prev, dem);
        for (int bi = 0; bi < 24; ++bi) {
            float mid = 0.5 * (lo + hi);
            float v_e = v_pot - abl_excess(v_pot - (ABL_VC0 - s_cl * mid), ABL_KNEE_V);          // V14 = min(pot, clamp), diode-knee smoothed
            float ge  = mix(1.0, exp2((vcrt_g14(v_e) - g_pot) * 0.16609640), global.VCRT_ABL);   // 10^(dB/20)
            float cur = dem * pow(ge, ABL_P);
            if ((1.0 + h) * mid - v_prev - h * cur > 0.0) hi = mid; else lo = mid;
        }
        ablv_new = 0.5 * (lo + hi);
        {
            float v_e = v_pot - abl_excess(v_pot - (ABL_VC0 - s_cl * ablv_new), ABL_KNEE_V);
            abl_new  = (global.VCRT_ABL > 0.001) ? max(exp2((vcrt_g14(v_e) - g_pot) * 0.16609640), 0.05) : 1.0;
        }
    }
    float out_alpha = is_metadata_texel ? 0.0
                     : is_il_texel   ? (is_interlaced_real ? 1.0 : 0.0)
                     : is_abl_texel      ? abl_new
                     : is_ablv_texel     ? ablv_new
                     : real_brightness_for_mask;

    // perturbing his own core output: x1.02 -> 14,411 NaN pixels; every other perturbation tested -> 0). The grain multiplier
    // above (x0.94..1.06) is applied AFTER the exit encode and pushes ~12% of pixels past 1.0 on saturated/bright content, so the
    // clamp must be the LAST operation before the write. No floor is added: exact zeros (black, pure primaries) stay exactly zero.
    // v31: G2 / CUTOFF BLACK FLOOR, added in the ENCODED OUTPUT domain.
    // PHYSICS: grid bias above cutoff passes beam current at zero signal, so the phosphor emits a floor of light that does not depend on the picture
    // and is the same in every pixel (it still passes the shadow mask, which deconvergence.slang applies afterwards, exactly like any other light).
    // WHY HERE, and not in linear phosphor light (v29/v30, retired): this cascade's display emission IS the encoded value -- deconvergence.slang
    // applies the mask, brightboost and halation to the encoded colour in place and writes pow(color, 1/PANEL_GAMMA), so the screen emits ~ the
    // value written here. Adding the floor before the encode puts it where the encode's slope near zero is ~1e5x larger than at signal levels, so
    // the SAME light raised the channels that were off and barely moved the channel that was on: a magenta lift on green, cyan on red, yellow
    // on blue (measured on dark colour patches, Astro preset, G2 = 0.001, v15 + v30: Δ in the off channels ~3.5e-4, in the on channel ~3e-5).
    // Here every channel and every pixel receives the same absolute increment, so the lift is neutral by construction for equal bias.
    // Magnitude: Cathode v15 writes the zero-signal pedestal light pow(bias, 2.4) (drive-free; = fraction of white light, white drive ~ 1.0) to
    // texel (1,0), alpha 0.5 = valid. FLOOR_WHITE converts it to this pass's encoded units: the encoded white level, measured 0.90 (Chroma output
    // at 100% grey, Sony and Astro presets). mask alpha (out_alpha) is computed from the signal only, so mask behaviour is unchanged.
    // No raster structure on the floor (a flat veil): at the realistic floors (< ~0.5 % of white) the raster is invisible; modulating it would
    // need a pedestal-only beam profile that this stage does not have.
    // Exact no-op when the pedestal is 0 (G2 = cutoffs = 0, or negative bias): gamma_output + 0 -> bit-identical to v28.
    const float FLOOR_WHITE = 0.90;
    vec3 floor_enc = vec3(0.0);
    {
        vec2 csz = vec2(textureSize(CathodePass, 0));
        vec4 ped_t = texture(CathodePass, vec2(1.5, 0.5) / csz);
        // floor counted the same bias light a second time.  Measured (Astro, harness, black input, Brightness +0.22, G2 -0.04): raster 0.0418 of the output white with the floor, 0.0185 without; the floor alone is 0.0233 =
        // (0.90 x 0.01843)^0.9167 and signal 0.0185 + floor 0.0233 = 0.0418 (the double count).  Without it the raster is 0.816 ft-L at the 42 ft-L white state, = the Nanao manual I-1 raster of ~0.8 ft-L at Brightness max (T1),
        // and the gun law (v^2.5) gives 0.775.  Same bias, same light: a pedestal and an equal signal now agree.  At G2 = -0.04 and Brightness 0 (all presets) the floor was below 1e-12: bit-identical there.
        // (the Cathode pass still writes texel (1,0); nothing reads it.)
        // if (abs(ped_t.a - 0.5) < 0.01) floor_enc = pow(max(ped_t.rgb, vec3(0.0)) * FLOOR_WHITE, vec3(0.916667));
    }
    // limit, and a CRT has no ceiling at the panel's white: the beam core delivers scanline peaks 1.10-1.65 x the line mean at white (measured, 4 tubes), and this clamp cut them inside the chain, before VCRT_GAIN could make
    // room. Measured (Sony 1080p, flat 255): white mean 0.924 vs 0.998 x V^2.5 (7.4 % low, independent of GAIN), line Michelson 0.069 at any GAIN; with the clamp removed the same field gives 0.9255 at GAIN 1.0 (the
    // output ceiling still acts) and 0.835 / 0.691 at GAIN 0.85 / 0.70 = 98.5 / 99.0 % of GAIN x law, Michelson 0.118 / 0.127. The only ceiling left is the panel's, applied once, last (vcrt_output min(color, 1)).
    FragColor = vec4(min(gamma_output + floor_enc, vec3(8.0)), out_alpha);   // 8.0 = float guard only
}

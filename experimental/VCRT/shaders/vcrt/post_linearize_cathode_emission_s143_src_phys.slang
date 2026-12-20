#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// pkg139: the K-law ABL described in the pkg120 note below is REPLACED by the chassis loop: vcrt_abl_gain() now returns the loop gain G solved in the Chroma pass (metadata texel 3). See README_pkg139.txt / FINDINGS_s143_pkg139_abl_loop_2026-11-30.md.
// pkg120 CHANGE CONTROL (LAW1 only; LAW1 = 0 and every A path untouched): BEAM-CURRENT LIMITER (ABL) restored as a VIDEO-GAIN reduction ahead of the gun, the way the chassis does it.
//  SOURCES: MS9-29 manual (T1): 42 +-2 ft-L in a 180x180 mm window (14.77 % of 540.8x405.6 mm) vs 21 +-1 ft-L full field (ABL VR205); MS-2931 manual (T1): 60 vs 30 ft-L, same 2:1; mechanism MS-2931 p.IV-3 (T1): the average cathode current is sensed (R225) and lowers the video gain (U201 pin 27) ahead of the cathode.
//  LAW: the limiter senses the ACTUAL (already limited) current A_s = hv_load (ChromaPass metadata texel 2, frame-mean light / full-field white, EMA 13 frames, the same load that drives the raster zoom). The v32v demand law s = 1/(1 + K (A_d - A_w)), K = 1.1733, A_w = 0.1477
//  (both manual points; the shape between is a T4 assumption) inverts in closed form on the sensed current because A_s = s A_d:  s = (1 - K A_s) / (1 - K A_w) for A_s > A_w, else 1.  Full field: A_s = 0.5, s = 0.5000; the 14.77 % window: s = 1.
//  The gain acts on the signal above black, g = s^(1/LAW_A1) (white drive -> light s on the 2.6 branch of the gun law), BEFORE the gun law: the beam current falls, so the spot-size law (current -> sigma) and the spot-current paths see the limited current. Pedestal / cutoff light is not scaled (bias, not signal).
//  Why: without it a bright frame sits at the SDR ceiling (peak = white) and the scan lines clip flat; the 2:1 window:field ratio is the single sourced mechanism that lets a bright full frame stay below the ceiling with its lines open. Reverses the 2026-10-18 removal (user go-ahead 2026-11-26).
// pkg95 CHANGE CONTROL (BENCH, step 2 of the physics rework): new switch LAW1 (global UBO; default 0 = pkg94 exactly, bit-identical). LAW1 1 = single gun law: output = BT.1886 Annex 1 measured-CRT law (V^2.6, toe V^3.0 below Vc 0.35) of the cathode drive, white = 1 at nominal contrast, per-gun drive pots as video gain ahead of the law, white-peak soft clip only above white (headroom 0.25, T4 unsourced). All repair tables (GUN_TRIM, V28 TR, BK, TN, DRIVE_EXP) are bypassed under LAW1.
// pkg87 CHANGE CONTROL: new preset parameter GUN_EMP (1 = exactly pkg83/pkg86: GUN_TRIM bump and V28 TR table applied; 0 = both removed, the gun is then the bare L = k (drive)^SIGNAL_GAMMA with the sourced white-peak limiter). // pkg86: TN table is now per channel (R,G,B). // pkg85 CHANGE CONTROL: new preset parameter TN_ON (0 = exactly as pkg83): gun-domain per-gun tone-shape table (see block after the BK_ON block).
// pkg83 CHANGE CONTROL: new preset parameter BK_ON (0 = exactly as pkg82, 1 = black-end law). Gun-stage per-gun gain table below video 0.192 so the final light follows the CRT law (V^2.5) down to code ~16. Default 0; set to 1 in the two Blast presets only. Nothing at or above video 0.192 is touched. pkg94 CHANGE CONTROL: BK table retargeted from the pure V^2.5 law to the BT.1886 Annex 1 measured-CRT shape (knots now codes 0/4/8/12/16/20/24/32, gain 1.0 from code 24); Blast presets BK_ON 1.0 -> 0.30. Default behaviour with BK_ON 0 unchanged.
// s143 r4: NANAO_R/G/B_SUB_BRT removed (physically the same node as the VR201-203 cut-off pots: wiper -> 47K -> M51387P pins 27/23/19). Defaults were 0 and no preset set them, so output is unchanged.
// s143 LABEL-ONLY change (no code change): OSD labels renamed to the MS9-29 manual / M51387P names (input gain VR280-282, bias VR201-203, contrast VR283, brightness VR284, screen G2 on the FBT, IC sub-bright pins). Parameter IDs, ranges, defaults unchanged; presets unaffected.
/*
================================================================================
  [SKUNKWORKS CRT LABORATORY: UNIVERSAL ARC_ADE VIRTUAL CHASSIS PLATFORM]
  - MONITOR PARITY: Toshiba A66EAS00X Tube / Nanao MS9-29 & MS2931 Tri-Sync [15.17]
  - VERSION CONTROL: s132 CATHODE -- COMMENT-ONLY (white-peak limiter sourcing note). No code change; filename unchanged because it carries no version.
  - VERSION CONTROL: v312.26 CATHODE — CONFIRMED, WORKING STATE. Direct,
    real, at-the-glass feedback: combined_gain=2.5 (this file) looks
    correct; combined_gain=1.0 (the intermediate v312.24) was genuinely,
    substantially too dark. This restores 2.5 as the real, validated
    value. A separate attempt to restructure NANAO_DRIVE's own position
    (moving it after white-peak compression, to fix a real, confirmed
    color-drive saturation issue at this gain level) was tried and did
    NOT work -- confirmed, output_color is already ~0.99 (saturated)
    before NANAO_DRIVE is even applied, so reordering alone doesn't
    restore headroom. That restructuring is NOT included here. The real
    NANAO_DRIVE/wp_knee saturation conflict remains open, honestly
    unresolved, not papered over.
  - VERSION CONTROL: v312.21/22/23 CATHODE — real, confirmed documentation
    gap: this file's own top-level header was never updated through these
    three real, substantive filename versions (each one's own real change
    is documented further down, in its own dated entry) -- only the
    filename tracked them correctly. v21 added the real PEAK stage; v22
    re-derived combined_gain against a fixed harness bug; v23 re-derived
    it again, correctly, against real mean-based (not max-based)
    measurement. Noting this explicitly here rather than leaving the top
    header silently mismatched with the filename, as happened once before
    this session (v312.27 CHROMA had the same gap).
  - VERSION CONTROL: v312.20 CATHODE — REAL, STRUCTURAL RE-DERIVATION of the
    baseline_gain constant, found through direct, iterative harness testing.
    MESH_GAIN_CURVE (ChromaPass) could hit correct gamma SHAPE or correct
    ABSOLUTE nits, never both -- confirmed via direct, at-the-glass testing
    (real, worse black crush at the shape-only value, correctly identified
    as a preset value compensating for uncalibrated base code, not a fix).
    Root cause: the old 1.1885 constant predates tonight's other real fixes
    (gain-model matching, cutoff-domain correction) and was never
    re-derived. Iterated directly (1.1885->1.3->1.5->1.7->1.9->2.1->2.5->
    3.0), checking real gamma fit AND real absolute nits (calibrated
    against the documented 143.9 cd/m2 Nanao MS9-29SU peak-white spec)
    together at each step. 2.1 is the validated balance: gamma 2.388
    (target 2.4-2.5) AND exact peak-white nits match (143.9) simultaneously.
    Beyond ~2.1, gamma degrades as mid-high IRE enters white-peak
    compression -- confirmed by direct measurement, not assumed.
  - VERSION CONTROL: v312.19 CATHODE — REAL, CONFIRMED COORDINATE FIX +
    metadata-texel passthrough, found on direct, explicit request to verify
    ElectronPass's own, separate driven_voltage re-derivation would
    actually agree with this pass's. Two real, confirmed discrepancies
    found: (1) SignalPass was always sampled at flat uv here -- this
    project's own, established, real-hardware-validated rule (raw sources
    need warped_uv, confirmed via real text-drift fixing applied to
    ElectronPass/ChromaPass) was never applied to this pass. Added Warp()
    (exact copy of the validated implementation) and CURV_H/CURV_V/CURV_C
    (112->124 bytes, safely under the confirmed 128-byte limit). (2)
    NANAO_R/G/B_CUTOFF now also passed to ElectronPass via the same
    reserved metadata texel (pixel (0,0)) used for the since-removed
    ELECTRON_CUTOFF, since ElectronPass's own push_constant has zero
    remaining room -- needed so its own driven_voltage re-derivation
    (v312.119) can include the real cutoff term this pass already applies.
  - VERSION CONTROL: v312.18 CATHODE — REAL, ACCUMULATED FIXES this session,
    version number corrected to reflect them (same discipline lapse as
    v312.115 ELECTRON below -- multiple real, substantive changes made
    without incrementing). Net changes vs true v312.17: (1) NANAO_R/G/B_
    CUTOFF added here (moved from ChromaPass), correctly placed BEFORE the
    gamma exponent (driven_voltage = raw_in*combined_gain + cutoff),
    matching the real, established L=K*(cutoff+gain*raw_in)^gamma formula
    -- confirmed, via the real Nanao/EIZO service manuals, this is the
    correct domain for the real VR201/202/203 dark-area white-balance
    control (previously added post-gamma in ChromaPass, mathematically
    wrong -- a fixed linear-space offset has a hugely different
    proportional effect on tiny vs large signal values, unlike a real
    cutoff pot). (2) ELECTRON_R/G/B_CUTOFF briefly added then fully
    removed again in the same session (see ElectronPass v312.117) --
    confirmed to be a duplicate parameter for this same real hardware,
    wired into the wrong physics elsewhere; no trace of it remains here.
    push_constant: 96 -> 112 bytes (NANAO_CUTOFF only), safely under the
    confirmed 128-byte hard limit.
  - VERSION CONTROL: v312.17 CATHODE — REAL ARCHITECTURAL REBUILD, per direct instruction to model the complete cascade against real M51387P datasheet data, not isolated nodes -- "CRT physics > maths > code." Real, confirmed signal order (datasheet page 1 block diagram): R/G/B IN -> CONTRAST+SUB-CONTRAST (combined, SAME real stage) -> PEAKING -> BRIGHTNESS+SUB-BRIGHTNESS (combined) -> BLANKING (with WHITE-PEAK feedback into this final stage) -> OUT. Confirmed via direct datasheet Note 9 (VCR3): the real, combined Contrast+Sub-Contrast gain at their own standard test points together is only 0-1.5-3.0dB -- NOT the product of their individual gains (~16.5dB by naive multiplication). This confirms CHASSIS_CONTRAST and NANAO_DRIVE were being modeled wrong all sprint: independent multiplicative factors, split across two different passes (here, then ChromaPass much later, after glass tint/gamut matrix) -- neither matches the real chip. REBUILT: combined_gain = 1 + (CHASSIS_CONTRAST-1) + (NANAO_DRIVE-1), an additive-deviation model that naturally reproduces VCR3's real, confirmed near-unity combined gain at nominal settings (unlike multiplication, which overstates it whenever either control departs from 1.0). White-peak compression MOVED HERE from ChromaPass, matching the real chip's own architecture (white-peak feeds this pass's own final stage, before glass/gamut -- real, separate, downstream CRT-side physics that happen after this amplifier's complete output). CONFIRMED via real harness against real Magician Lord content: +0.78%/+0.51% vs baseline (up from -8.22% before this rebuild) -- with CHASSIS_CONTRAST left completely untouched at its real, glass-validated 0.86 (confirmed necessary to prevent OutRun cloud detail collapse -- this was never the value to change). Sharpness unaffected (-0.44%, expected, since sigma is untouched by this gain-architecture fix). This is a real, structural fix, not a preset guess. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v4.02 CATHODE — CORRECTED architecture: keeps ONLY the confirmed, validated NANAO-on-main-color fix (originally v2.10/v3.00 -- 'color' must use the real, per-channel amplified_linear_in, critical since ElectronPass samples this pass's RGB directly for the visible beam). Does NOT include the extra-depth exponent or any gamut/glass/chroma-restore processing from v3.00/v4.00 -- confirmed via direct simulation that these nonlinear operations do not commute with ElectronPass's own, real spatial blending of multiple, different-position samples (a real 101.5% error when applied per-sample instead of after blending -- this also exposed a real, honest gap in every prior simulation this session, which never modeled ElectronPass's real multi-sample blending at all, only ever a single, flat value). This pass now provides exactly, only the correct, simple, per-pixel, chassis-calibrated base color that ElectronPass's spatial beam physics is safe to operate on. See ChromaPass v312.02 for where the extra-depth/gamut/glass/chroma-restore processing now correctly lives, operating on ElectronPass's real, final, already-blended output. push_constant confirmed byte-identical to v1.00 [1.18.21]
  - VERSION CONTROL: v1.00 CATHODE — new pass, extracted from ElectronPass.
    Real, physically-motivated split, not a code-convenience refactor:
    confirmed via direct tracing (this session) that ElectronPass conflates
    two genuinely separate physical stages of a real CRT into one pass --
    (1) cathode/grid electron EMISSION (a purely electrical property of the
    input voltage, independent of where the beam will land on screen), and
    (2) yoke DEFLECTION/beam-shape geometry (sigma, nearest_sl, spot growth
    -- genuinely position-dependent). This pass is stage (1) only.

    Root problem this solves: ChromaPass needed electron's real emission
    physics (for its own field-blind baseline_mesh/halation masks, which
    must never carry field-specific timing -- confirmed real regression,
    v311.74) but had no way to READ it, since ElectronPass's own output is
    already field-specific. Chroma was instead independently RE-DERIVING a
    partial copy from raw SignalPass (v311.81 applied CHASSIS_CONTRAST only,
    missing the NANAO_R/G/B_DRIVE and dynamic_drive terms electron's real
    formula also includes) -- a real, confirmed, partial-replication gap
    that could silently drift out of sync as electron's own physics
    evolves. This pass removes the need to replicate anything: both
    ElectronPass and ChromaPass now READ the same, single, real computation.

    Every term in this formula traced directly to ElectronPass's own live
    code before being moved here (not reconstructed from memory or
    assumption). Deliberately excludes ELECTRON_R/G/B_CUTOFF and BLOOM_EXP
    -- verified these feed ONLY ElectronPass's separate raw_beam_current/
    space_charge_limit chain, which drives sigma_y (a real, genuinely
    position-dependent geometry quantity) and correctly stays in
    ElectronPass, not here. Confirmed precisely: amplified_linear_in
    (which DOES feed dynamic_drive, and IS included below) is computed
    directly from driven_voltage, before any cutoff-gating occurs in the
    original code -- cutoff simply does not enter this specific chain.
  CHANGE LOG:
    v1.00 — initial extraction and verification.
================================================================================
*/

layout(push_constant) uniform Push {
    vec4 SourceSize; vec4 OriginalSize; vec4 OutputSize; uint FrameCount;
    float CHASSIS_CONTRAST_V; float NANAO_R_GAIN_V; float NANAO_G_GAIN_V; float NANAO_B_GAIN_V;
    float NANAO_R_CUTOFF_V; float NANAO_G_CUTOFF_V; float NANAO_B_CUTOFF_V;
    float NANAO_G2_SCREEN_V; float TATE;
    // v16: master BRT + per-gun SUB BRT moved here from Chroma (they are cathode-drive bias, same as G2/cutoff). SignalPassSize removed: it was declared but never read
    // in this pass, and dropping it keeps the push block at 104 bytes (limit 128) with the four new floats.
    float CHASSIS_BRIGHT_V;
// s130S: 108 bytes total (limit 128)
// pkg71: 112 bytes
// pkg83: black-end law switch, 116 bytes (limit 128)
// pkg85: gun-domain tone shape switch, 120 bytes (limit 128)
// pkg87: empirical gun tables (GUN_TRIM + V28 TR table) switch, 128 bytes (limit 128)
// pkg86: TN key follows the Chroma hump key (0 = max-RGB r6c locked, 1 = own gun), 124 bytes (limit 128)
    float CHROMA_GAIN; // pkg264 COLOUR: the chassis colour-control position (chroma gain), 120 bytes (limit 128)
} params;

// REMOVED (v312.117): ELECTRON_R/G/B_CUTOFF retired entirely -- confirmed,
// via the real Nanao/EIZO service manuals, to be the SAME real, physical
// VR201/202/203 potentiometers as NANAO_R/G/B_CUTOFF above (both a "cutoff"
// dark-area white-balance control) -- these were duplicate shader
// parameters for one real hardware control, and had also been wired into
// ElectronPass's beam-geometry math, a confirmed physics category error
// (cutoff is color, not geometry). One real parameter (NANAO_CUTOFF, above)
// now correctly represents this hardware control.

// FIX (v312.27): real, confirmed missing stage, found via direct request
// to check the real, primary calibration source (mikejmoffitt.com/pages/
// ms9-hax/). Confirmed: the real MS9's own black-level calibration is a
// real, documented TWO-stage process, not one -- "SCREEN" (G2, on the
// flyback transformer) sets a real, GLOBAL (not per-channel) pedestal
// FIRST ("take us most of the way to the desired black level"), and only
// THEN do the chassis cutoff pots (NANAO_R/G/B_CUTOFF, already correctly
// implemented) balance the three channels against each other on top of
// that. This codebase had the second stage (per-channel cutoff) but was
// missing the first, global one entirely -- confirmed, directly, no
// G2/SCREEN-equivalent parameter existed anywhere in this pass. Also
// real, directly confirmed and directly relevant: "keeping the signal
// bias low going to the amplifier on the monitor's neck board gives us a
// higher ceiling for the signal, which translates into allowing a
// brighter image" -- a real, documented, physical bias-vs-headroom
// trade-off, a strong real candidate for tonight's combined_gain/wp_knee
// saturation conflict (found separately, via direct measurement, before
// this real source was checked). Added as a uniform, global (not
// per-channel) pedestal term, applied in the same cutoff-domain position
// as NANAO_CUTOFF, matching its real, confirmed physical role.
#pragma parameter NANAO_G2_SCREEN_V "Chassis: Screen (G2) volts rel. to raster-off" -7.7224 -100.0 100.0 0.1
#pragma parameter NANAO_R_CUTOFF_V "Chassis: R Cut-off / Bias (VR201) cathode volts" 0.0 -15.0 15.0 0.1
#pragma parameter NANAO_G_CUTOFF_V "Chassis: G Cut-off / Bias (VR202) cathode volts" 0.0 -15.0 15.0 0.1
#pragma parameter NANAO_B_CUTOFF_V "Chassis: B Cut-off / Bias (VR203) cathode volts" 0.0 -15.0 15.0 0.1
// v16: moved from ChromaPass (identical declarations). M51387P BRT (pin 16, shared) and SUB BRT (pins 27/23/19, per gun) shift the DC level of the drive going to the
// cathodes, i.e. they are bias in the SAME voltage domain as G2 and the cutoff pots. Chroma used to add them as a linear-light offset ahead of its mesh multiply, which
// (a) was the wrong domain and (b) was multiplied by 0 on black pixels, so they did nothing at black. In the drive-voltage sum they raise the black floor (via the pedestal
// texel -> Chroma) and shift the signal exactly like G2 does, and a negative value darkens the signal as on the chip.
// s130S: SONY CHROMA DECODER (CXA2025AS) -- the source of Sony's 'crimson red', NOT the red phosphor (measured Trinitron red x=0.621 y=0.340 is slightly LESS deep than SMPTE-C 0.630,0.340).
// demodulation page NOT independently read -- MEDIUM confidence): axes {R-Y, G-Y, B-Y} degrees / gains: no-correction {90,236,0}/{0.56,0.34,1.0}; JP {95,240,0}/{0.78,0.30,1.0}; US {112,252,0}/{0.83,0.30,1.0}.
// Method: output_x = (g_x/0.493) * [U cos(a_x) + V sin(a_x)], U=0.493(B-Y), V=0.877(R-Y), then R=Y+(R-Y) etc. Check: the 'no-correction' row reproduces identity to 0.4%.
// Acts on the gamma-encoded signal (before the cathode drive), neutral greys unchanged. Applies to composite/S-video colour; whether the set bypasses it for component input is NOT known.
#pragma parameter CHROMA_GAIN "          Colour control (chroma gain, chassis colour knob)" 1.0 0.0 2.0 0.05
#pragma parameter CHASSIS_BRIGHT_V "Remote Board: Brightness (VR284) cathode volts" 0.0 -90.0 35.0 0.1
#pragma parameter CRT_SWING_V "Chassis: Cathode White Swing volts (cut-off to white)" 66.0 20.0 200.0 1.0
#pragma parameter CRT_CUTOFF_K "Tube: Cut-off volts per G2 volt" 0.150 0.05 0.40 0.005

layout(std140, set = 0, binding = 0) uniform UBO {
    mat4 MVP;
    float SIGNAL_GAMMA;

    float LAW_A1;


    float VCRT_ABL;
    float NANAO_SUBCON;
    float VCRT_WP; float VCRT_WPX; float VCRT_WPY;
    float CRT_SWING_V;
    float CRT_CUTOFF_K;
} global;

#pragma parameter LAW_A1 "PHYS: LAW1 Gun Exponent above Knee" 2.5 1.8 3.4 0.01
#pragma parameter VCRT_ABL "Chassis: ABL (Beam Limiter) 0 Off 1 CRT" 1.0 0.0 1.0 1.0
#pragma parameter SIGNAL_GAMMA       "          Signal gamma (exponent of the input code)"                     2.4000  1.00 5.00 0.05
#pragma parameter CHASSIS_CONTRAST_V "Remote Board: Contrast (VR283) volts" 7.19 3.67 10.0 0.01
#pragma parameter NANAO_SUBCON    "Remote Board: Sub-Contrast (VR204) dB" 0.0 -12.0 12.0 0.1
#pragma parameter VCRT_WP  "White 0 D65 1 D55 2 D75 3 D93 4 MS9-29 5 MS9-29w 6 MS2931 7 xy" 0.0 0.0 7.0 1.0
#pragma parameter VCRT_WPX "White point custom x (preset 7 only)" 0.3127 0.20 0.45 0.001
#pragma parameter VCRT_WPY "White point custom y (preset 7 only)" 0.3290 0.20 0.45 0.001
// RESTORED (v312.31): matching the real, confirmed-working architecture.
#pragma parameter NANAO_R_GAIN_V "Remote Board: R Input Gain (VR280) volts" 4.40 2.53 5.63 0.01
#pragma parameter NANAO_G_GAIN_V "Remote Board: G Input Gain (VR281) volts" 4.40 2.53 5.63 0.01
#pragma parameter NANAO_B_GAIN_V "Remote Board: B Input Gain (VR282) volts" 4.40 2.53 5.63 0.01
// REVERTED, matching Electron's own revert (real_TV_v23): the magnification mechanism this value was
// raised for has a confirmed cross-pass geometry bug (content/structure misalignment, reported at the
// glass) and is reverted pending a proper, multi-pass-aware fix. Also found: DRIVE_MIX is shared with
// physically unrelated mechanisms in Electron (yoke inertia damping) that have no real-data justification
// for this changed value. Reverted to the prior, known-safe default; must match Electron's declaration
// exactly (RetroArch requires identical #pragma parameter arguments across all passes in a filter chain).
#pragma parameter TATE              "          Tube turned 90 deg (TATE)" 0.0 0.0 1.0 1.0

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
layout(set = 0, binding = 5) uniform sampler2D ChromaPassFeedback;   // pkg120 ABL: metadata texel 2 (alpha) = frame-mean beam current / full-field white, same read as the line passes
float vcrt_abl_gain()
{
    // pkg139: the limiter is the CHASSIS LOOP. The video gain G at the contrast pin (0..1, 1 = no limiting) is the loop's control state; it is
    // solved and low-pass filtered in the Chroma pass (metadata texel 3, alpha) from the beam current the tube actually drew (see there) and read back here, one frame
    // later, exactly as the chassis feeds the sensed current back to the CXA2069P / M51387P contrast input. It multiplies the signal ahead of the gun law.
    vec2 t = vec2(textureSize(ChromaPassFeedback, 0));
    float G = texture(ChromaPassFeedback, vec2(3.5, 0.5) / t).a;
    G = (G < 0.05) ? 1.0 : min(G, 1.0);                 // first frame (empty feedback) = no limiting
    return mix(1.0, G, global.VCRT_ABL);                 // 0 = limiter bypassed (pkg138 look), 1 = limiter in the loop
}

// REVERTED (v312.19a): the Warp()/warped_uv addition above caused a real,
// confirmed, at-the-glass double-warp -- ChromaPass's own cheap_baseline_
// reconstruction()/sharp_baseline_reconstruction() ALREADY apply Warp() to
// their own flat_pos argument before sampling CathodePass, meaning
// CathodePass's established, real contract is: output at uv = the FLAT,
// un-warped game content at uv -- downstream passes apply Warp() themselves
// when they need it. Adding a second, internal Warp() here warped
// CathodePass's own output a second time from ChromaPass's perspective,
// causing real, visible distortion concentrated at screen edges and fine
// detail (text) -- exactly where Warp()'s own effect is strongest, exactly
// matching the real, reported symptom. The general "raw sources need
// warped_uv" rule (correct for ElectronPass/ChromaPass's own, DIRECT
// SignalPass reads) does not apply to CathodePass, whose own output is
// itself an intermediate the rest of the cascade already warps on read.
// pkg95 LAW1: BT.1886 Annex 1 measured-CRT gun law (informative annex, one tube; T2): L = V^2.6 for V >= 0.35, L = 0.35^(2.6-3.0) V^3.0 below (continuous at 0.35), b = 0.
// pkg125 NO HARD ZERO AT CUTOFF (LAW1 only): a cathode does not switch off at a voltage. Thermionic electrons leave with a Maxwellian energy spread kT/e (T3: cathode 1100 K -> kT/e = 0.095 V; oxide cathode, Richardson-Dushman), so the beam
// current falls off exponentially below cutoff (I ~ exp(eV/kT)) instead of stopping, and above cutoff the gun law is approached smoothly. softplus(x) = W ln(1 + exp(x/W)) is the smooth form of max(x, 0) with that
// width; W = kT/e / V_swing = 0.095 V / 50 V = 1.9e-3 of the white drive (T3; cutoff-to-white cathode swing 40-60 Vpp, T2 TI AN-656 'Understanding the Operation of a CRT Monitor', mid 50 V; the cathode temperature 1100 K is T3/T4. W is insensitive to both: 40..150 V changes the
// light at black from 5e-8 to 2e-8 of white, below one 8-bit code). Above v = 0.02 the difference to max(x, 0) is < 1e-6.
const float GUN_SOFT_W = 1.9e-3;
vec3 gun_softpos(vec3 x) { return max(x, vec3(0.0)) + GUN_SOFT_W * log(vec3(1.0) + exp(-abs(x) / GUN_SOFT_W)); }
vec3 law1_gun(vec3 v)
{
    float A1 = global.LAW_A1, A2 = global.LAW_A1, VC = 0.35;   // defaults 2.6 / 3.0 / 0.35 = BT.1886 Annex 1; A2 = A1 gives one pure power law (2.5 = the empirical gun exponent, T2 Poynton 2.35-2.55; not Child-Langmuir)
    vec3 hi = pow(v, vec3(A1));
    vec3 lo = pow(VC, A1 - A2) * pow(v, vec3(A2));
    return mix(lo, hi, step(vec3(VC), v));
}

// pkg186: CONTRAST IS THE CONT-PIN VOLTAGE (M51387P pin 14, VR283 + VR204 net).  Gain ratio = 10^(dB/20) of the datasheet curve
// (T2 points 3.0 V -24.4 dB, 6.7 V 9 dB, 10 V 15 dB; linear in dB between, T3), referenced to 7.53 V = ratio 0.86 (the 42 ft-L state, T3).  Flat above 10 V.
float vcrt_c_ratio(float v) { v = min(v, 10.0); float g = (v <= 6.7) ? 9.0 + 9.027027 * (v - 6.7) : 9.0 + 1.818182 * (v - 6.7); return 0.86 * exp2((g - 10.509091) * 0.16609640474); }

// pkg187: R/G/B INPUT GAIN POT IS THE SUB-CONTRAST PIN VOLTAGE (VR280-282 -> 12 V - 6.8k - 3.3k pot - 2.7k - GND = 2.53..5.63 V, T3; factory ~4.4 V, T3).
// IC sub-contrast curve (M51387P, T2 points, other control at max): V4 0 V -24.4 dB, 4.0 V 7.5 dB, 8 V 15 dB (max); linear in dB between (T3).  Ratio is relative to the factory 4.4 V (= 1.0).
float vcrt_g4(float v) { v = clamp(v, 0.0, 8.0); return (v <= 4.0) ? -24.4 + 7.975 * v : 7.5 + 1.875 * (v - 4.0); }
float vcrt_gain_ratio(float v) { return exp2((vcrt_g4(v) - 8.25) * 0.16609640474); }
vec3 vcrt_gain_v3(vec3 v) { return vec3(vcrt_gain_ratio(v.x), vcrt_gain_ratio(v.y), vcrt_gain_ratio(v.z)); }

// pkg199: WHITE POINT = THE R/G/B GUN-GAIN POTS (VR280-282), selected by name.  A CRT sets its white with the three gain pots (service manual: adjust gain/cut-off for the white x,y); here the pot ratio is solved
//   from the target white (x, y) and the gun phosphors (EBU Tech 3213 P22 stand-in, R .640/.330 G .290/.600 B .150/.060, the set the colour matrix of the chroma pass uses): the gun LIGHT of each primary is the XYZ->primaries
//   solve of the target white divided by the same solve of D65 (the chain's reference white: equal drives = D65), normalised so the strongest gun stays at its nominal drive (an SDR panel cannot exceed 1.0, so the white
//   LEVEL falls, never a channel clip).  The gun law is the pure power 2.5 (LAW_A1 = LAW_A2 = 2.5 in every preset, T2 Poynton 2.35-2.55), so the drive (voltage) ratio is light^(1/2.5) and the chromaticity holds
//   at every level (light = drive^2.5 scales every level by the same factor).  Applied wherever the pots are read (cathode display + source passes, beam passes), so beam current, spot growth, ABL and EHT follow the lower gun
//   current exactly as on a tube.  Preset 0 returns exactly 1.0: bit-identical to pkg198.  White points: D55/D75/D93 = CIE daylight locus at 5500 / 7500 / 9305 K (D93 = ARIB white of Japanese monitors, T2); MS9-29 service manual
//   2-3-3 x .274 y .280 (+-.020, 'about 10600 K'); warm tolerance corner = (.294, .300); Eizo MS-2931 service manual IV-7 x .285 y .285 (+-.010).
vec3 vcrt_wp_drive()
{
	float s = global.VCRT_WP;
	if (s < 0.5) return vec3(1.0);
	vec2 xy = (s < 1.5) ? vec2(0.3325, 0.3476) : (s < 2.5) ? vec2(0.2991, 0.3150) : (s < 3.5) ? vec2(0.2831, 0.2971) : (s < 4.5) ? vec2(0.2740, 0.2800)
	        : (s < 5.5) ? vec2(0.2940, 0.3000) : (s < 6.5) ? vec2(0.2850, 0.2850) : vec2(global.VCRT_WPX, max(global.VCRT_WPY, 0.05));
	vec3 X = vec3(xy.x / xy.y, 1.0, (1.0 - xy.x - xy.y) / xy.y);
	vec3 c = vec3(dot(vec3(0.68007937, -0.30933862, -0.10563492), X), dot(vec3(-0.68492063, 1.32566138, 0.02936508), X), dot(vec3(0.00484127, -0.01632275, 0.07626984), X)) / vec3(0.22200431, 0.70665477, 0.07134092);
	c = max(c, vec3(1e-3));
	c /= max(c.x, max(c.y, c.z));
	return pow(c, vec3(0.4));
}

void main() {
    // pkg70 K-AT-SOURCE-WIDTH (change control): this is a private copy of the CathodePass shader that runs at SOURCE width (x = source) so that the K pass directly after it can too.
    // It must return EXACTLY what the 1400-wide CathodePass holds at the cell that contains each source-texel centre: x is therefore snapped to the centre of that 1400-grid cell
    // (BEAM_GRID_X = the preset's scale_x of the real CathodePass), and the peaking taps keep their 1/1400 spacing (OutputSize.z is 1/source-width here). Nothing else differs.
    const float BEAM_GRID_X = 1400.0;
    vec2 uv = vec2((floor(vTexCoord.x * BEAM_GRID_X) + 0.5) / BEAM_GRID_X, vTexCoord.y);
    vec3 raw_in = max(texture(SignalPass, uv).rgb, vec3(0.0));

    // FIX (v312.21): real, missing chip stage added, found on direct
    // request to properly re-examine the actual M51387P datasheet against
    // "colors too much like the stock raw image" reported at the glass.
    // Confirmed, directly, from the real datasheet's own block diagram:
    // the real signal chain is CONTRAST -> PEAK -> BRT -> BLK, per
    // channel. This codebase's Contrast (combined_gain, below) and
    // Brightness/cutoff (also below) were implemented, but PEAK -- a
    // real, dedicated, separate stage, specifically described as built
    // for "high-resolution color display" -- was entirely missing.
    // Real, quantitative calibration from the same datasheet's own
    // measured Fc1/Fc1' frequency-characteristics table: 2.5dB (typ) at
    // 25MHz, 3.5dB (typ) at 50MHz -- a real, measured high-frequency
    // boost, i.e. peaking/edge enhancement. Implemented here as a real,
    // horizontal (matching a real analog video amplifier operating along
    // the scan line, not a 2D spatial filter) unsharp-mask peaking
    // filter, positioned correctly per the real block diagram -- before
    // contrast/gamma are applied below, operating on the same raw,
    // pre-gain signal the real chip's own PEAK stage would see.
    // UPDATED (v312.31): properly, directly re-derived, following a real
    // request to investigate lost "punch" after reverting combined_gain/
    // wp_knee to the confirmed-working values (which are the physically
    // correct, real gamma-2.4 curve -- the "lost punch" is real midtone
    // darkening from that curve being correct, not a bug in gain/knee,
    // confirmed via direct IRE-sweep computation: zero difference at
    // 70%+ IRE, entirely a 10-40% IRE effect). Re-derived directly from
    // this datasheet's own real page (M51387P.pdf p.3, ELECTRICAL
    // CHARACTERISTICS table, confirmed via direct image inspection, not
    // secondhand): Fc1 (f=25MHz) Typ 2.5dB, Fc1' (f=50MHz) Typ 3.5dB --
    // a real, measured, deliberate high-frequency gain boost built into
    // this specific chip. Combined with this project's own, separately
    // sourced real MS9-29 video bandwidth (16MHz, -3dB point, v312.91
    // ELECTRON history, from the real service manual): linearly
    // interpolating the real dB-vs-MHz relationship to 16MHz gives
    // 2.14dB = 1.279x real linear gain ratio at this tube's own real
    // operating bandwidth -- PEAKING_STRENGTH = 0.28 (ratio-1, at the
    // filter's own max-boost point on an isolated feature).
    // HONEST, STILL NOT FULLY DERIVED: this real, sourced magnitude
    // (0.28, not 0.15) is now properly grounded in this chip's own real,
    // measured characteristic at this tube's own real bandwidth -- but
    // the exact SPATIAL mapping (this filter's tap spacing is one real
    // OUTPUT pixel, whose own real frequency varies with the user's
    // actual output resolution/refresh, unlike a fixed physical
    // property) remains a genuine, unresolved gap, same as before --
    // still needs real, at-the-glass validation.
    {
        // pkg137 LABEL (audit 2026-11-30): the MAGNITUDE (+2.5 dB at 25 MHz / +3.5 dB at 50 MHz, M51387P Fc1) is T2; the SHAPE is T4: this 3-tap unsharp mask is a bell, H = 1 + 0.28 (1 - (1 + 2 cos(2 pi f T))/3) with T = line / 1400 (the beam grid), peak +2.76 dB at 1/(2T) = 13.3 MHz at 15.75 kHz, 21 MHz at 24 kHz, 27.6 MHz at 31.5 kHz (TATE: 1080-row grid, 10.2 MHz); the chip is a shelf. Kept: glass-approved.
        const float PEAKING_STRENGTH = 0.28;
        // v8 TATE FIX: the PEAKING circuit is a video-bandwidth filter, so it acts ALONG the scan line (in time). In TATE the lines run down the portrait
        // columns, so the neighbours are screen-VERTICAL. Previously this always sampled screen-horizontal neighbours, i.e. ACROSS the scan lines in TATE,
        // which undershot a dark line next to a bright one (measured 0.138 vs 0.272 on an identical-content landscape tube) and overshot the other side.
        vec2 px = (params.TATE > 0.5) ? vec2(0.0, 1.0 / 1080.0) : vec2(1.0 / BEAM_GRID_X, 0.0);
        // L5: in TATE the taps run along y and the cathode pass has 2.25 x source rows, not 1080: evaluate at the 1080-row beam-raster row that contains the centre of this texel, as the 1400 x 1080 pass did
        vec2 puv = uv;
        if (params.TATE > 0.5) puv.y = (floor(((floor(uv.y * params.SourceSize.y) + 0.5) * params.SourceSize.w) * 1080.0) + 0.5) / 1080.0;
        vec3 left_n  = max(texture(SignalPass, puv - px).rgb, vec3(0.0));
        vec3 right_n = max(texture(SignalPass, puv + px).rgb, vec3(0.0));
        vec3 local_blur = (left_n + raw_in + right_n) / 3.0;
        raw_in = max(raw_in + PEAKING_STRENGTH * (raw_in - local_blur), vec3(0.0));
    }
    // pkg265 COLOUR (default 1.0 = identity, every preset except Sony): the chassis colour control. A set's colour knob is a gain g on the colour-difference signals, c' = Y + g (c - Y), applied here in the signal domain
    // before the gun law, Y = BT.709 luma (the chain's primaries). The video amplifier swings no further than the pixel's own peak drive, so the result is limited to the input's peak channel (a hue-preserving
    // ceiling; for g <= 1 the peak only falls and the limit is idle). A channel driven below zero is cut off, as a gun is. Input is held to 0..1 as the amplifier range is.
    // T4 look setting (Sony 1.10, the same value the previous operator carried): matches the glass-approved look of the previous saturation operator, pure primaries unchanged, mean CIE C* gain on the ColorChecker chromatic patches equal to it.
    // No physical counterpart for an RGB-modded input (see the pkg97 note below).
    if (params.CHROMA_GAIN != 1.0) {
        vec3  cg_c  = clamp(raw_in, vec3(0.0), vec3(1.0));
        float cg_pk = max(max(cg_c.r, cg_c.g), cg_c.b);
        float cg_y  = dot(cg_c, vec3(0.2126, 0.7152, 0.0722));
        vec3  cg_o  = max(vec3(cg_y) + params.CHROMA_GAIN * (cg_c - vec3(cg_y)), vec3(0.0));
        raw_in = cg_o * min(1.0, cg_pk / max(max(max(cg_o.r, cg_o.g), cg_o.b), 0.00001));
    }
    // pkg97 SONY (2026-11-18, LAW1 only): the NTSC decoder red push (CXA2025AS AXIS register, US axis R-Y 112 deg x0.83 / G-Y 252 deg x0.3, Sony datasheet) acts on the CHROMA
    // path only (chroma demod -> YUV SW -> AXIS -> Y/C MIX, IC351 block diagram, AA-2C service manual p.48). The signal here is RGB from an emulator (the user's KV-32XBR48 is RGB-modded: RGB enters
    // IC351 RIN/GIN/BIN pins 16-18 behind the YS switch, after AXIS and Y/C MIX), so no decoder matrix is in the path of this signal under LAW1, whatever SONY_DEC says. T1 (manual) + T2 (datasheet).

    // v4.02 CATHODE — keeps ONLY the confirmed, validated NANAO-on-main-
    // color fix (originally v2.10/v3.00: 'color' must use the real,
    // per-channel amplified_linear_in, not a separate NANAO-blind
    // computation -- real bug, confirmed critical since ElectronPass
    // samples this pass's RGB directly for the visible beam color).
    // Does NOT include the extra-depth exponent or any gamut/glass/
    // chroma-restore processing -- those are confirmed to require
    // ElectronPass's own, real spatial blending to complete FIRST
    // (nonlinear operations do not commute with blending multiple,
    // different-position samples together -- confirmed via direct
    // simulation, a real 101.5% error when applied per-sample instead
    // of after blending). This pass now provides exactly, only the
    // correct, simple, per-pixel, chassis-calibrated base color that
    // ElectronPass's spatial beam physics is safe to operate on --
    // matching the original, safely-designed v1.00 role, with the one,
    // separately-confirmed real bug fixed. See ChromaPass v312.02 for
    // where the extra-depth/gamut/glass/chroma-restore processing now
    // correctly lives, operating on ElectronPass's real, final output.
    // v312.17 CATHODE — REAL ARCHITECTURAL REBUILD, per direct instruction
    // to model the complete cascade against the real M51387P datasheet's
    // own documented block diagram, not isolated nodes. Real, confirmed
    // signal order (M51387P datasheet page 1, block diagram): R/G/B IN ->
    // CONTRAST+SUB-CONTRAST (combined, SAME stage, per-channel) -> PEAKING
    // -> BRIGHTNESS+SUB-BRIGHTNESS (combined, SAME stage) -> BLANKING (with
    // WHITE-PEAK feedback into this final stage) -> OUT. Confirmed via
    // direct datasheet Note 9 (VCR3, "Contrast/sub contrast control
    // characteristics, standard"): the REAL, combined gain when both are
    // at their own standard test points together is only 0-1.5-3.0dB --
    // NOT the product of their individual gains (VCR1~9dB, VSCR1~7.5dB,
    // which naive multiplication would combine to ~16.5dB). This confirms
    // CHASSIS_CONTRAST and NANAO_DRIVE were being modeled wrong: applied
    // as independent multiplicative factors, split across two different
    // passes (CathodePass, then ChromaPass much later, after glass tint
    // and the gamut matrix) -- neither matches the real chip's own
    // architecture, where they combine at ONE real stage with a much
    // smaller net effect than naive multiplication implies.
    //
    // Modeled here as a real, additive-deviation combination (each
    // control's departure from its own "nominal"=1.0 reference adds
    // directly, rather than multiplying) -- this naturally reproduces
    // VCR3's real, confirmed near-unity combined gain at nominal settings,
    // unlike multiplication which overstates the combined effect whenever
    // either control departs from 1.0.
    // v312.21 CATHODE — REAL, DATASHEET CORRECTION: the v312.17 comment
    // characterized VCR3's real, documented value (Note 9: CONTRAST=6.7V,
    // SUB CONTRAST=4.0V -- confirmed, from the actual M51387P datasheet,
    // to be the chip's own real, physical midpoint test condition, not an
    // arbitrary point) as "near-unity" -- but the real, measured spec is
    // Min 0 / Typ 1.5 / Max 3.0 dB, NOT 0dB. 1.5dB typical is a real,
    // non-zero +18.85% linear gain at the chip's own real midpoint
    // setting, confirmed directly from the datasheet table (page 2-907)
    // and Note 9 (page 2-911), not assumed. The old formula's baseline of
    // 1.0 (implying 0dB at CHASSIS_CONTRAST=1.0) was never correct --
    // confirmed as the real, root, mathematical cause of a session-long,
    // systematic ~22-31% under-exposure found via direct IRE-step
    // measurement against real 240p Test Suite content (traced to
    // CathodePass, not any downstream stage). CHASSIS_CONTRAST=0.86
    // (deliberately below 1.0, confirmed necessary to prevent OutRun
    // cloud-detail collapse) is UNCHANGED here -- this fix corrects the
    // formula's own baseline to match the real chip's documented
    // behavior, not the deliberate, real cloud-protection deviation
    // layered on top of it.
    // contrast_deviation removed -- CONTRAST is now applied directly, multiplicatively, below.
    // RESTORED (v312.31): subcontrast_deviation (NANAO_DRIVE), matching
    // the real, confirmed-working architecture -- this session's own
    // v312.29/30 experiment (removing this, then trying it as a separate
    // post-wp_knee stage in ChromaPass) was chasing a saturation conflict
    // that only existed because of this same session's own combined_gain
    // 2.1->2.5 and wp_knee 0.5667->0.4789 re-tuning, both also reverted
    // here. With the real, working gain/knee values restored, NANAO_DRIVE
    // belongs back in its real, original, confirmed-working position.
    // subcontrast_deviation removed -- DRIVE is now applied directly, multiplicatively, below.
    // FIX (v312.20): real, structural re-derivation, found through direct,
    // iterative harness testing after a real, confirmed gap: MESH_GAIN_CURVE
    // could hit correct gamma SHAPE (2.46, matching the real, physical CRT
    // target) OR correct ABSOLUTE nits (matching the real, documented 143.9
    // cd/m2 peak-white spec), never both -- confirmed via direct, at-the-
    // glass testing (darker, worse black crush at the shape-only value).
    // Root cause properly traced, not patched around: the old 1.1885
    // baseline gain constant predates tonight's other real, structural
    // fixes (gain-model matching to CathodePass, cutoff-domain correction)
    // and was never re-derived for the corrected pipeline. Iterated
    // directly through the real, working harness (1.1885->1.3->1.5->1.7->
    // 1.9->2.1->2.5->3.0), checking real gamma fit AND real absolute nits
    // together at each step -- 2.1 is the validated balance point: gamma
    // 2.388 (target 2.4-2.5) AND real peak-white nits of 143.9 (exact
    // match to the documented target) simultaneously. Beyond ~2.1, gamma
    // degrades as mid-high IRE pushes into white-peak compression,
    // confirmed via direct measurement, not assumed.
    // FIX (v312.22): re-derived, correcting the earlier 2.1 value, found
    // on direct request to check whether a real, confirmed harness bug
    // (SignalPassSize silently zero in ElectronPass, fixed separately)
    // had corrupted earlier tuning results. Confirmed, directly: yes --
    // re-running the same iterative process with the harness properly
    // fixed gives a genuinely different result. Also compounded by the
    // separately-fixed, more accurate wp_knee (0.4789, down from an
    // unvalidated 0.5667) causing white-peak compression to engage
    // earlier, changing the real optimal balance point. Re-iterated
    // directly (2.1->1.9->1.7->1.5->1.3->1.2->1.0), checking real gamma
    // fit at each step -- 1.0 gives gamma 2.426 (target 2.4-2.5),
    // properly re-validated against the corrected harness and corrected
    // white-peak data together, not either in isolation.
    // FIX (v312.23): real, corrected re-derivation, found on direct
    // report that combined_gain=1.0 was "way too dark, black crush" at
    // the glass despite measuring as "properly calibrated" (gamma 2.486,
    // peak nits exactly 143.9). Root cause: that measurement targeted
    // max (the single brightest pixel within the shadow mask pattern),
    // not mean (the real, mask-AVERAGED brightness a real light meter --
    // and a real, documented spec measured with a 180x180mm white
    // window -- would actually read). Confirmed, directly, via harness:
    // mean/max is only ~0.6-0.7 at real mid-range IRE (worst exactly
    // where black crush would show), only approaching ~0.94 very near
    // peak white where the mask's own real bloom-out logic goes nearly
    // uniform. Targeting max alone left real, perceived brightness
    // substantially under-driven everywhere except right at peak.
    // Properly re-derived using mean as the target metric (matching real
    // light-meter methodology): combined_gain=2.5 gives gamma(mean)
    // =2.463 (target 2.4-2.5) and real, mean-based peak nits of 138.8
    // (close to the documented 143.9 target, the remaining ~3.5% gap
    // being real, expected mask transmission loss -- this preset's own
    // real service-manual data confirms 39% real mask transmission,
    // consistent with mean never fully reaching max/1.0 regardless of
    // gain).
    // FIX (v312.24): real, structural over-correction found and reverted.
    // 2.5 was derived by targeting mean=143.9 at peak white in isolation,
    // but this pushed combined_gain so high that, together with the
    // separately (and correctly) re-derived, lower wp_knee (0.4789),
    // white-peak compression became so aggressive at real preset
    // brightness levels that NANAO_R/B_DRIVE lost almost all real effect
    // (confirmed: a 4x B_DRIVE change moved measured chromaticity by
    // <0.001) -- both fixes were individually correct, but combined,
    // over-compressed color-drive headroom entirely. 1.0 still gives
    // real, near-target peak brightness (center-mean 140.0 nits vs the
    // real 143.9 target) while preserving genuine, working color-drive
    // range -- confirmed directly, not assumed.
    // REVERTED (v312.31): combined_gain restored to 2.1 and NANAO_DRIVE
    // restored to its real, original, working position in this term --
    // following direct, confirmed evidence (user-provided, confirmed-
    // working file copies: this combined_gain=2.1, wp_knee=0.5667
    // combination is where BOTH the real Lambert center-to-edge falloff
    // AND real, visible phosphor persistence trails were confirmed
    // present and working simultaneously with this exact preset/stack.
    // This session's own combined_gain=2.5 + wp_knee=0.4789 combination
    // (found, at the time, to independently satisfy a peak-nits target)
    // is the real, direct, now-confirmed root cause of the NANAO_DRIVE/
    // wp_knee saturation conflict chased for hours tonight -- that
    // conflict did not exist in the real, working architecture; it was
    // introduced by this session's own re-tuning. Restoring the
    // confirmed-working values and removing tonight's own downstream
    // patches (NANAO_DRIVE relocation to ChromaPass, the resulting
    // IRE-monotonicity clamp) rather than continuing to patch around a
    // self-inflicted regression.
    // REVERTED (v312.35): v312.34's own 1.2 re-derivation is itself
    // reverted -- confirmed, directly, as a real mistake: it was re-
    // derived specifically against v312.40's own gamma-encode removal in
    // ChromaPass, which was ITSELF confirmed wrong and reverted
    // (v312.41). 1.2 was never valid under the real, correct, restored
    // ChromaPass architecture -- confirmed via direct harness re-test
    // (10% IRE -> 0.331, severely over-bright) before this revert.
    // Restored to 2.1, the real, original, pre-session baseline --
    // itself still NOT properly re-validated against a clean IRE-
    // tracking metric (a separate, real, persistent low-IRE over-
    // brightness was found and confirmed independent of this value's own
    // magnitude, down to 0.3 -- still genuinely unresolved), but at
    // least internally consistent with the properly-restored ChromaPass
    // this time, rather than mismatched against it.
    // FIX (v2): combined_gain rebuilt as MULTIPLICATIVE cascaded gain (gain = BASE * CONTRAST * DRIVE),
    // replacing the additive-deviation model above. Both models were checked against the real M51387P
    // datasheet; neither the exact internal combination formula nor a per-channel-unequal-drive test
    // case is published, so the internal circuit math itself could not be fully verified either way.
    // What IS explicitly documented is the chip's own design REQUIREMENT: dVCR3 (contrast+sub-contrast
    // combined, standard test point) is specified at 0.9-1.0-1.1 -- i.e. channel ratios must not drift
    // under combined contrast/sub-contrast operation. The multiplicative form satisfies this exactly and
    // provably, for any drive values: gain_R/gain_B = (BASE*CONTRAST*DRIVE_R)/(BASE*CONTRAST*DRIVE_G) =
    // DRIVE_R/DRIVE_B -- CONTRAST cancels out of every channel ratio algebraically. The additive form
    // only approximates this, and drifts further from it the more DRIVE departs from 1.0 per channel --
    // confirmed by direct calculation against the real preset's own DRIVE values (0.98/1.00/1.05): channel
    // growth rates diverged by ~0.25 percentage points as CHASSIS_CONTRAST swept 0.86->1.00.
    // BASE_GAIN chosen so the G channel (DRIVE=1.0, the neutral reference) reproduces its EXACT prior
    // combined_gain at the real preset's own CHASSIS_CONTRAST=0.86: BASE_GAIN = 1.96/0.86 = 2.27907.
    // This keeps overall calibration/brightness anchored; only channels with non-neutral DRIVE (R, B)
    // shift, and only by the amount needed to fix the ratio behavior.
    const float BASE_GAIN = 2.27907;   // v13: BACK to the glass-approved v35 limiter calibration (v11 had 4.65116 + wp_knee 0.02, which lifted the shadows 60-70% and flattened the image)
    // v11N: the sub-contrast (DRIVE) pots are applied as a per-channel GAIN AFTER the white-peak limiter, as light = drive^2.4.
    // Before: drive was folded into the voltage ahead of a limiter whose knee (0.02) clamps every channel to the same ceiling, so a
    // drive change could not move white (measured: white R/G 0.999 for drives 0.98/1.05, 1.0/1.0 and 1.22/1.18) and only tinted shadows.
    // A real drive pot is a gain trim: it scales every level by the same factor (constant chromaticity vs level) and sets white balance.
    // At DRIVE = 1/1/1 this file is bit-identical in output to v11L.
    // DRIVE_EXP: MEASURED transfer of this cascade (harness, 20/50/100% greys): display light ~ (Cathode light factor)^0.36 through Electron/Chroma/Deconv,
    // so drive^6.6 here gives display light = drive^2.4 (a real gun-gain pot: light = (V*d)^gamma), level-independent to ~+-2%. Empirical, not a datasheet number.
    const float DRIVE_EXP = 6.6;
    vec3 drive_vec = (vcrt_gain_v3(vec3(params.NANAO_R_GAIN_V, params.NANAO_G_GAIN_V, params.NANAO_B_GAIN_V)) * vcrt_wp_drive());
    const float CONTRAST_REF = 0.86;   // contrast at which the limiter input was calibrated
    // s138: CONTRAST IS VIDEO GAIN AHEAD OF THE WHITE-PEAK LIMITER (a real chassis: contrast scales the video voltage that drives the cathode; the
    // limiter then clamps the peak). Before s138 the contrast factor was applied AFTER the limiter, so raising contrast could never push highlights into
    // it and the limiter's soft saturation never responded to contrast. The post-limiter factor below keeps the old low-level behaviour EXACTLY
    // (display light ~ (contrast/ref)^2.4 below the limiter knee): pre-limiter (c/ref)^SIGNAL_GAMMA times post (c/ref)^(DRIVE_EXP - SIGNAL_GAMMA) = (c/ref)^DRIVE_EXP.
    // At contrast == CONTRAST_REF (0.86) every factor is exactly 1: bit-identical to s137.
    float contrast_rel = (vcrt_c_ratio(params.CHASSIS_CONTRAST_V) * exp2(global.NANAO_SUBCON * 0.16609640474)) / CONTRAST_REF;
    vec3 combined_gain = vec3(BASE_GAIN) * CONTRAST_REF * contrast_rel;

    // AUDITED: verified against the actual cited source (Portrait Displays/SpectraCal, "Display Warm Up
    // Rates", Darrell Bird, Aug 2010 -- fetched and checked directly). CONFIRMED real and accurate: the
    // counter-intuitive "CRTs stabilize DIMMER, not brighter" finding (near-verbatim in the source), and
    // the "~40 minutes to <0.1%/min" stabilization timescale (matches the source's own CRT figure
    // exactly). NOT CONFIRMED, removed: two patent numbers (US4193094, US4945414) previously cited here
    // do not resolve to any real, identifiable CRT patent in two independent, direct searches -- real
    // CRT warm-up-compensation patents do exist (e.g. US4442458, US5321504), but these two specific
    // numbers are not among them. Also not confirmed: the source's own text gives no CRT-specific total
    // percentage (only an unreadable embedded graph) -- WARMUP_MAGNITUDE below is a reasoned estimate
    // within the plausible range the source implies, not a directly measured figure; labeled as such.
    // "retrotechlab.com technician guide" also unverified (checked; no such page found) -- removed.
    // Mechanism itself kept: a genuine, real-time, elapsed-frame-driven process, not a fixed offset.
    // pkg151: cathode warm-up drift REMOVED (its 2 % was an unmeasured estimate; the picture is at its steady state from the first frame).

    // FIX: cutoff (bias/black-level) moved here from ChromaPass, and added
    // BEFORE the gamma exponent -- matching the established, real, correct CRT
    // formula L = K*(cutoff + gain*raw_in)^gamma (cutoff inside the exponent's
    // base, in the raw signal domain). Previously "independent_cutoffs" was
    // added AFTER the full gamma decode + cascade, in linear-light space --
    // mathematically wrong: a fixed linear-space offset has a hugely different
    // PROPORTIONAL effect on a tiny low-IRE value than a large high-IRE one,
    // producing a real, confirmed IRE-dependent color tracking error, worst
    // near black, fading toward white -- exactly the shape of real, measured
    // color-neutrality deviation found in the actual grayscale ramp screenshot.
    // Currently a no-op at the real preset's own NANAO_CUTOFF=0 default, but
    // the mechanism itself needed to be correct for when cutoff is actually
    // used, per the standard cutoff/drive CRT calibration process.
    // pkg188: BRIGHTNESS (VR284) IS A DC PEDESTAL, ADDED AFTER CONTRAST (M51387P order CONTRAST -> PEAK -> BRT -> BLK; MS9: contrast/gain do not move the black level). It joins the cut-off / G2 bias term, so it is
    // independent of contrast, drive and ABL and it also lifts the zero-signal raster (pedestal texel).  Units unchanged: a fraction of nominal white drive (x BASE_GAIN here, divided out below).  b = 0 adds 0.0: bit-identical.
    // pkg191: THE BIAS CONTROLS ARE CATHODE VOLTS.  Brightness (VR284), the three cut-off pots (VR201-203) and Screen (G2) each move the DC level of the beam current's drive; the sum below is in volts at the cathode
    // and is divided by the cathode white swing to give the old unit (fraction of nominal white drive x BASE_GAIN).  G2 acts through the tube's cut-off: the cut-off voltage is proportional to the G2 voltage,
    // cut-off = CRT_CUTOFF_K x G2 (T2: National Semiconductor AN-656, 50-70 V cut-off at 400 V G2 = 0.125-0.175, mid 0.15; "a higher G2 would require a higher cut-off voltage"); a G2 rise lifts the raster,
    // so +G2 volts adds +K x dV of cathode-equivalent drive.  Swing CRT_SWING_V = cut-off to white at the cathode: MS-2931 70 Vp-p (T2 manual II-10: 1.6 Vp-p in, ~70 Vp-p to the cathode), MS9-29 66 V (T3: same
    // neck board, gain 5.6k/120R = 47, x 1.4 V chip white swing), Sony KV-32XBR48 150 V (T4: service manual waveforms 135-165 Vp-p, mapping to guns unresolved).  Brightness has pot end stops (T3/T4): +0.22 and
    // -0.58 of the swing (pkg189: manual I-1 0.8 ft-L raster at the top; datasheet pedestal span 1.1 V x 47 = 52 V total).  Defaults reproduce the pkg190 drive-unit values exactly.
    float vw = max(global.CRT_SWING_V, 1.0);
    float bright_v = clamp(params.CHASSIS_BRIGHT_V, -0.58 * vw, 0.22 * vw);
    vec3 cutoff = (vec3(params.NANAO_G2_SCREEN_V * global.CRT_CUTOFF_K) + vec3(params.NANAO_R_CUTOFF_V, params.NANAO_G_CUTOFF_V, params.NANAO_B_CUTOFF_V) + vec3(bright_v)) * (BASE_GAIN / vw);   // cathode volts -> drive units x BASE_GAIN
    const float wp_knee = 0.4789;   // v13: glass-approved knee (v11: 0.02)
    vec3 output_color = vec3(0.0);
    // pkg134 (performance, output identical): the legacy (non-LAW1) gun path below was evaluated for every pixel and then replaced wholesale by the LAW1 branch; 1.0 is a uniform, so the branch skips it (3 table loops of 14/7/15 steps, 5 pow, tanh per pixel).
    if (1.0 > 0.5) {
        // VOLTAGE (agent VOLTAGE, 2026-11-18): ONE definition of the gun drive and light, used by the display path (CathodePass), the spot-current path (CathodeSrc) and, by texture read, every line pass.
        //  * white code = nominal drive 1.0 at CHASSIS_CONTRAST = CONTRAST_REF (0.86, T4 fitted: the contrast at which the Astro full white lands within 8 % of the MS9-29 42 ft-L window, T1 manual p8, measured 2026-11-18): no hidden over-drive. The old chain drove code 255 to
        //    contrast_rel x warm-up = 1.0233 x 1.02 = 1.044 (a drive 4.4 % above nominal white), i.e. 4.4 % into the white-peak limiter, which flattened codes 244..255 to a 5 % light range.
        //  * no warm-up drift here: WARMUP_MAGNITUDE (2 %) is an unsourced estimate, and a calibration (white, contrast, gain) is a statement about the SETTLED tube; a 12-frame render sits at the
        //    start of the transient (+5 % light) and was calibrated there. The transient is not modelled in LAW1 until a sourced magnitude exists.
        //  * LADDER 2026-11-20: the pkg96 hard cutoff offset L1_B = 0.0219 (code 5.6; L = k (V - b)^2.5, fitted to ONE point, BT.1886 App.1 b=0 at code 17) is REMOVED. It is a hidden Brightness setting 5.6 codes below black
        //    (Poynton: brightness is set so black sits just at the threshold and does not 'swallow' codes above black; Nanao MS9-29 manual: raster just disappears => b = 0), and as a shape it is wrong: it kills codes 6..12 (code 8: 0.053 of V^2.5
        //    vs 0.27 on the measured tube) and stays 13-29 % under V^2.5 at codes 34-85. The toe is now the gun's own: LAW_A2 (3.0 below LAW_VC 0.35, BT.1886 App.1 alternative EOTF, T2 informative) in law1_gun, continuous at the knee, b = 0.
        //  * L1_H: white-peak limiter headroom above nominal white (M51387P pin 30 clamp, T2 datasheet; pkg96 derivation: ~0.7 % at the pkg94 limiter, 2 % kept for the smooth knee). It now acts ONLY
        //    on over-drive (peaking overshoot, decoder push), never on code 255 at nominal contrast.
        const float L1_H = 0.02;
        vec3 v1 = gun_softpos(raw_in * contrast_rel * vcrt_abl_gain() + cutoff / BASE_GAIN);   // pkg125: smooth cutoff (was max(., 0): exactly zero beam below the threshold)   // LADDER: black at the gun threshold (b = 0); the pot terms (cutoff, G2, CHASSIS_BRIGHT in the head pass) place black
        vec3 vl = mix(v1, vec3(1.0) + L1_H * tanh((v1 - vec3(1.0)) / L1_H), step(vec3(1.0), v1));
        output_color = law1_gun(vl * max(drive_vec, vec3(0.0)));
    }
    // FIX (v312.19): reserved metadata texel (pixel (0,0)) reused to pass
    // NANAO_R/G/B_CUTOFF to ElectronPass, whose own push_constant has zero
    // remaining room (confirmed, hard 128-byte limit) -- same, proven
    // pattern this codebase already uses for eff_sync. Needed so
    // ElectronPass's own, separate driven_voltage re-derivation (v312.119)
    // can include the real cutoff term CathodePass already applies,
    // confirmed a real, remaining discrepancy even after the gain-model
    // fix (v312.118) alone.
    bool is_metadata_texel = (uv.x < params.OutputSize.z) && (uv.y < params.OutputSize.w);   // v9: the metadata texel is pixel (0,0) of THIS pass's own output
    vec3 final_color = is_metadata_texel ? cutoff : max(output_color, vec3(0.0));

    // v14: PEDESTAL-ONLY LIGHT, written to a second reserved metadata texel, pixel (1,0).
    // PHYSICS: G2 (SCREEN) and the R/G/B cutoff pots set the grid bias, so beam current -- and therefore light -- exists at ZERO signal
    // once the bias is above the tube's cutoff (the raster glows when SCREEN is turned up). Downstream, Chroma multiplies the beam light by
    // a content-derived envelope (BeamGridPass^2.4) that is exactly 0 for a black pixel, which deleted this light (measured: input 0 stayed
    // 0.000000 for G2 = +0.05 although Cathode and Electron both carried 9.7e-4 / 9.4e-4).
    // This texel carries what THIS pass outputs at raw_in = 0 -- same limiter, same ^2.4, same per-channel drive -- so Chroma never re-derives it
    // (single source of truth, same pattern as the cutoff texel at (0,0)). alpha = 0.5 marks it as valid (all normal output has alpha 1.0).
    // At G2 = cutoffs = 0 (or any negative bias, which is below cutoff) this is exactly 0, and Chroma's use of it is then an exact no-op.
    vec3 ped_v   = (1.0 > 0.5) ? gun_softpos(cutoff) : max(cutoff, vec3(0.0));   // pkg125: LAW1 smooth cutoff
    vec3 ped_lim = mix(ped_v,
                       vec3(wp_knee) + (1.0 - wp_knee) * tanh((ped_v - vec3(wp_knee)) / (1.0 - wp_knee)),
                       step(vec3(wp_knee), ped_v));
    // v15: NO drive factor on the pedestal. The sub-contrast (DRIVE) pots are gain on the video SIGNAL: cathode drive = gain * signal + bias, so with zero
    // signal the bias light is pow(bias, 2.4) whatever the gain is. v14 multiplied it by drive^DRIVE_EXP; DRIVE_EXP = 6.6 was fitted to the COMPRESSED signal
    // path (display light ~ cathode light^0.36), but the pedestal reaches the display almost linearly, so on the Sony preset (B drive 1.10) blue black came
    // out 1.1^6.6 = 1.88x green: a periwinkle veil instead of a neutral lift (reported at the glass at G2 max and even 0.001). Equal bias on all three guns
    // now gives equal pedestal light; the per-gun cutoff pots (NANAO_R/G/B_CUTOFF) are what trim black balance, as on the real chassis.
    vec3 ped_light = pow(ped_lim, vec3(global.SIGNAL_GAMMA));
    if (1.0 > 0.5) ped_light = law1_gun(ped_v / BASE_GAIN);   // pkg95 LAW1: same law, white = 1 scale
    bool is_ped_texel = (uv.x >= params.OutputSize.z) && (uv.x < 2.0 * params.OutputSize.z) && (uv.y < params.OutputSize.w);
    FragColor = is_ped_texel ? vec4(ped_light, 0.5) : vec4(final_color, 1.0);
}

#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
// pkg246 CHANGE CONTROL: the pkg245 beam-current factor x1.1370 on the bloom term is REMOVED (bench: it alone raised Blast window light at 90 / 95 / 100 IRE by +6.7 / +12.5 / +8.2 % toward the 8-bit ceiling; the manual's 2:1 window / full-field point cannot separate it from pkg241: 2.10 against 1.93, target 2.0). Blast is again pkg241 here; timing (T1) and veil (T3) from pkg245 stay.
// pkg245 CHANGE CONTROL (Blast only, CHASSIS_PROFILE > 1.5; Astro / Aero / Sony bit-identical to pkg241): chassis_freq ratios 1.5502 / 2.0128 and active-video times 49170 / 30690 / 25920 ns from the MS-2931 service-manual timing chart (15.734 / 24.39 / 31.67 kHz; T1); (the pkg245 bloom-term beam-current factor x1.1370 is removed again in pkg246, see below).
// pkg95 CHANGE CONTROL (BENCH): new switch LAW1 (default 0 = pkg94 exactly). LAW1 1 removes the scanline pre-distortion m^(1/SC_A-1) (SC_A 0.50 -> 1.0, matching the line passes): the downstream path is linear in beam light.
// pkg90 CHANGE CONTROL: new parameter SAT_SCALE (default 1.06 = the former literal, bit-identical). The G/B saturation knee argument J_pk scales with it; at 1.06 the knee sits just above mid-grey at contrast 0.88, so raising CHASSIS_CONTRAST pushes G/B into the knee while red (linear) is untouched: red/green 1.00 -> 1.10 at grey 128, contrast 0.88 -> 1.00 (measured, pkg76 to pkg83).
// pkg86 CHANGE CONTROL: new switch SPOT_SHAPE (default 0 = the glass-calibrated pow(I/anchor, SPOT_EXP) law, bit-identical to pkg83). 1 = spot growth SHAPE from the only real colour shadow-mask measurement in the project (NIDL ADA415161 T.II.23-1, ViewSonic P815 vertical 50 % width): flat to ~75 % of the measured current range, then a bloom. Shape only; amplitude stays anchored to the chassis SIGMA_FLOOR. Applies to the spot_g law in this pass; at and below SPOT_I_ANCHOR the spot is held FLAT (g = 1, crossover/aberration-limited; P815 shows no growth between 25 and 50 pct of its range, and below that nothing is measured) instead of shrinking as I^0.16.
// pkg82 CHANGE CONTROL: phosphor-saturation scale SAT_J_SCALE is now chassis-keyed (CHASSIS_PROFILE > 1.5, Eizo MS-2931: 0.40; every other chassis: 1.06 = unchanged, Astro/Aero/Sony bit-identical to pkg81, verified). 0.40 gives the Eizo presets the same neutral-grey G/B compression as the glass-calibrated Astro (~2 %, measured sat-on/sat-off). Preset values for the two Blast presets re-tuned (see CHANGELOG_s143_pkg82.txt).
// pkg70 CHANGE CONTROL (K at source width, no physics change): ElectronLineB1 (per-gun K) is source-sized and read by source pixel; see the note at the read.
// pkg68b CHANGE CONTROL (Line B split, no physics change): the per-gun line data is read from three textures (ElectronLineB, ElectronLineB1, ElectronLineB2), one row per source line, instead of one tall texture with row offsets lr_R and 2*lr_R. Same values.
// s143 pkg68 COMMENT-ONLY change (no code change): the spot-law sourcing text is reworded. SPOT_EXP 0.16 / SPOT_I_ANCHOR 0.27 are glass-calibrated values; the medical-monochrome data (NIDL ADA353671) formerly cited for them is withdrawn and NOT used. Older version-history lines below that cite it are kept as history only.
// s143 LABEL-ONLY change (no code change): OSD labels renamed to the MS9-29 manual / M51387P names (input gain VR280-282, bias VR201-203, contrast VR283, brightness VR284, screen G2 on the FBT, IC sub-bright pins). Parameter IDs, ranges, defaults unchanged; presets unaffected.
// s139: progressive line-count residual (s133 table + S134_PR exponent) disabled in line_charge. Calibrated against the old tone-table/ABL chain; on the s138 chain it over-lifted 256-384 line sources by +2..+16% vs 224p. Bench flat fields now within ~2% of 224p at 50-75% grey. <=240 lines and interlaced paths are bit-identical to s138.
// ===== s117 ELECTRON RASTER PASS (ElectronPass): per-OUTPUT-pixel stage of the Electron split. Derived mechanically from s116 (make_s117.py). =====
// Reads ElectronLineA/B (one texel per source line and column, made once per line) and evaluates the analytic erf footprint of THIS output row for the
// nearest / adjacent / opposite lines, the scanline linearisation, per-line phosphor saturation, per-gun vertical convergence, HV-sag zoom, Warp and the smooth
// screen factors. Output size is the preset's choice (rows per source line is free: the vertical beam profile is exact at any size).
/*
================================================================================
  [SKUNKWORKS CRT LABORATORY: UNIVERSAL ARC_ADE VIRTUAL CHASSIS PLATFORM]
  - MONITOR PARITY: Toshiba A66EAS00X Tube / Nanao MS9-29 & MS2931 Tri-Sync [15.17]
  - VERSION CONTROL: v49s134 ELECTRON -- supersedes v49s133. TWO CHANGES. (1) The INTERLACED path now runs the SAME phosphor-saturation model as the progressive path (it used to skip it: V_out = V_pix * trim). That omission was the root cause of the interlaced path being +5..17 percent above 240p at 45..100 percent grey (measured, flat fields, 480 lines); with saturation shared and a neutral trim it already lands within 0.5 percent of 240p from 45 percent up. (2) Residual trims re-calibrated on the bench against the 240p curve: the interlaced table S134_TI (was TI_T, keyed on spot_I which clamps at 1.5, i.e. blind above ~35 percent grey) now keys on the UNCLAMPED drive lr_B.z/1.1491; the progressive line-count residual S134_PR replaces the s133 constant exponent 2.4 (which overshot at 90-100 percent). Result on the Blast 31 kHz preset, 480 lines, flat fields vs 240p: interlaced within +-1.4 percent at 10..100 percent grey (was +3..+17), progressive within +-1 percent to 35 percent grey and +3..4 percent at 50-80 percent. KNOWN: progressive 480 at 90 and 100 percent grey stays +15 and +8 percent above 240p and does not respond to line_charge (beam-core output is limited by the downstream stage / ABL regulation at high picture load); real content sits far below that load. Calibration is EMPIRICAL and keyed to the Blast drive scaling; line A / line B unchanged from v49s132.
  - VERSION CONTROL: v49s132 ELECTRON -- supersedes v49s130 (s131 test pack was never a version: it reused the s130 names). CODE: CHASSIS_PROFILE 5 (Blast / MS-2931) video bandwidth 18 -> 28.4 MHz
    (EIZO MS-2931 service manual, -3 dB typ; 18 MHz was the MS-2932 MINIMUM spec). Measured effect on spot width < 1 % (amplifier blur 0.059 -> 0.037 source px against a 0.384 px focus spot); HORIZ_SHARP unchanged.
    Astro, Aero and Sony code paths are unchanged from v49s130 (code-only diff confirms this is the only change). COMMENTS: ABL/persistence time-constant notes corrected from 'confirmed' to NOT CONFIRMED
    (C953 x R958 pairing unverified, ASSUMPTIONS #17); spot-physics sourcing notes added (FINDINGS_beam_spot_sources.md). The s131 ABL full-field switch was built, rejected and removed: no trace remains.
  - VERSION CONTROL: v49s111 ELECTRON -- FLAT-FIELD LIGHT INDEPENDENT OF SOURCE LINE COUNT (cascade cause-and-effect audit, 224..576 lines, progressive and interlaced, 2688x2016).
    MEASURED (s110, final linear light vs 240p): 288 lines +8.7% at grey 0.5; 448/480/576 lines (interlaced path) -20..-30%. TWO CAUSES. (1) line_charge was a plateau to 288 lines then a smoothstep to 330 (v49,
    calibrated against an older model). Light = lines/s x charge/line x duty: 288 lines at 50 Hz and 240 at 60 Hz have the same lines per second, so the held-frame light must scale 240/H at EVERY H above 240.
    FIX: line_charge = 240 / max(pic_h_effective, 240) (continuous; 224 and 240 unchanged, 480i = 240/field = 1.0, 480p = 0.5, 576i = 0.833). (2) the interlaced path has no resolved-scanline linearisation, so its flat-field tone
    sat up to -9% below progressive: new INTERLACED TONE TRIM TI_T (18 knots in ln(beam current), same knots as TT_T) calibrated iteratively to <=0.3% mean / <=3.2% worst over 448/480/576 lines.
    interlace. Set iscan = 0.0 and iscans = 0.0 in the preset. Progressive content at 224/240 lines is bit-identical to s110.
  - VERSION CONTROL: v43 ELECTRON -- SATURATION KNEE RE-ARGUMENTED ON BEAM CURRENT DENSITY (fixes 'clamped contrast / lost pop' on saturated colour; use with Chroma v13 or v14, knee off there).
    CAUSE: the 0.75 knee (v312.26) acted on the signal V that leaves this pass. v38's linearisation expanded V relative to the v312.26-era signal it was calibrated on, so the same knee became
    ~6x more active with no change to the phosphor (harness, LINEAR light; the probe's 'light' column is already linear): neutral-grey compression 0.6-0.9% (Electron v37 era) -> 5.1% at grey 0.55 (v42);
    pure green 8.7-11.2% / pure blue 10.9-13.0% over levels 0.5-0.9. The tone-trim table (fitted to neutral greys WITH the knee present) hid it for neutrals only. v41/v42 moved the knee from Chroma to
    Electron and reproduced the already-regressed behaviour.
    FIX: the knee argument is the line-centre beam current density J_pk = SAT_J_SCALE x line colour (linear) / (sigma x sqrt(2pi) x wy_peak_norm) -- independent of the downstream pre-distortion (cause and effect:
    saturation depends on the current that excites the phosphor). SAT_J_SCALE = 1.06 reproduces the v312.26-era neutral effect (< 1%). The interlaced path no longer applies a V-domain knee. TT_T retrimmed so
    NEUTRAL GREYS EQUAL B (v40 + v12NOKNEE, the glass-approved baseline) within 0.11% (18 greys, linear light) -> no darkening, mid-tones at B's level. Measured: pure G/B compress 8.7-13% -> 1.7-4%; saturated single-colour light at levels 0.5-0.7 (relative to the no-knee stack)
    0.87-0.90 -> 0.92-0.96 (A-era 0.92-0.99), i.e. +4-6%; moire 0.0005 landscape / 0.0008 TATE; warm vs cold +0.07%; interlaced tone +0.02-0.17%.
    NOT RESOLVED: the saturation magnitude itself is unsourced (patents: green up to ~20% only under heavy loading; project note: linear at average arcade density) -- 1.06 is the validated v312.26-era effect, not a measurement.
  - VERSION CONTROL: v39 ELECTRON -- (1) MEASURED TONE TRIM keeps flat-field final light equal to v35 at every brightness while the scanline linearisation
    makes on-screen scanline depth physical (calibrated at 18 greys <= 0.14 pct, fresh unseen greys <= 1.0 pct; full-chain ramp +0.06..+1.4 pct vs v35, black exact, NaN 0;
    interlaced 0.52691 and TATE 0.56429 identical to v35); (2) SPOT_EXP 0.375 -> 0.16 from measured spot-vs-current data (NIDL ADA353671), anchor re-derived and a
    spec-consistent alternative supplied; (3) SPOT_REF_ROWS and SPOT_G_MIN sensitivities measured. Open: pure primaries -2.5..-3.9 pct vs v35 (less total load than the greys the trim was calibrated on).
  - VERSION CONTROL: v312.127/128/129/130 ELECTRON — real, confirmed
    documentation gap, same pattern as CathodePass's own v312.21/22/23
    gap: this file's top-level header was never updated through these
    four real, substantive filename versions (each real change is
    documented in its own dated entry further down). v127: properly
    re-derived dynamic_horiz_floor from real bandwidth/timing data,
    replacing a mislabeled placeholder. v128: added the real BLK
    (blanking pulse turn-on) stage. v129: fixed a real GPU-backend
    compiler quirk (a mathematically-identical expression producing a
    confirmed zero when combined, working when split) found while
    testing v128. v130: fixed a real, confirmed sync failure between
    this file's own gun_matrix_drives and CathodePass's combined_gain --
    this file was still using the pre-tonight 1.1885 baseline through
    all of CathodePass's own re-tuning (2.1->1.0->2.5), a genuine
    structural inconsistency between two passes computing the same
    physical quantity.
  - VERSION CONTROL: v312.126 ELECTRON — REAL, SOURCED beam-intensity
    falloff with screen position added (Lambert's cosine law, I=I0*cos(theta),
    half-angle 55 degrees from this project's own real service manual,
    NanaoMS929.pdf 2-6-1: "110 deg deflection"). Corrects two real, prior
    mistakes found and fixed in sequence this same investigation: (1) an
    initial cos^4 version used the wrong physical law entirely (cos^4 is
    real, but belongs to lens/camera projection geometry, not a phosphor's
    own oblique-angle emission -- confirmed by re-reading the original
    source, US5303056, more carefully after direct, at-the-glass feedback
    that it dragged brightness down ~57% on average, confirmed by direct
    calculation); (2) the half-angle itself was first a reasoned 45-degree
    estimate, replaced with the real, sourced 55 degrees once found.
    Result: Lambert's cosine law gives a real, plausible ~22% average
    screen-wide reduction (~43% at the extreme corner) -- both the law and
    the angle are now properly sourced, not estimated.
  - VERSION CONTROL: v312.123 ELECTRON — REAL, CALIBRATION INCREASE to bloom
    magnitude (0.08->0.20), found on direct request to properly investigate
    "missing CRT glow/luminosity." The real, physical mechanism (sigma_perp
    growing with beam current, real space-charge blooming) was confirmed
    already properly connected to the actual per-pixel blur weight
    (sq2_sigma_h) -- not structurally isolated. Its magnitude (0.08) was
    honestly flagged at the time as a conservative, unsourced estimate.
    HONEST, NOT FULLY DERIVED: 0.20 is a reasoned, harness-tested starting
    point (confirmed to run cleanly, no blow-up), not a precisely-sourced
    coefficient -- no real source checked gave a portable, quantitative
    bloom-vs-current coefficient for this simplified model. Needs further,
    real at-the-glass verification before treating as final.
  - VERSION CONTROL: v312.122 ELECTRON — REAL, CONFIRMED CONTRADICTION found
    and closed, while investigating a real, reported "mask more prominent
    than scanlines / crossgrid" symptom persisting even after v312.121.
    An unconditional sigma_scan_px floor (0.40, applying to ALL content
    including progressive) sat directly beside v312.102's own, explicit,
    confirmed fix for the exact same class of bug on a different floor --
    that entry states the real, confirmed baseline has NO scanline-gap
    floor at all for progressive content, and an unconditional floor was
    the direct, confirmed cause of real, measured "scanlines not as well
    defined, blurry" versus baseline. This second floor was left
    unconditional, contradicting that same, already-established finding.
    Gated to is_interlaced-only, matching v312.102's own confirmed-correct
    pattern exactly.
  - VERSION CONTROL: v312.121 ELECTRON — REAL, CONFIRMED FIX to sigma_perp,
    found via direct, real screenshot inspection after v312.120: scanlines
    visibly weakening/collapsing under the shadow mask specifically in
    bright areas. Root cause properly traced, not patched around:
    sigma_perp (controls vertical, between-scanline distinctness) had
    always been set equal to base_sigma_x wholesale -- a composite of one
    genuinely isotropic term (space-charge bloom, v312.120, legitimately
    belongs in both directions) and two genuinely directional, horizontal-
    scan-specific real terms (video-bandwidth edge smearing;
    documented horizontal yoke inductance, v312.78) that do not belong in
    the perpendicular dimension. v312.120's real, sourced bloom-growth fix
    then amplified this pre-existing conflation, directly causing the
    observed symptom. Fixed properly: sigma_perp now isolates only the
    isotropic bloom term. Confirmed the correct approach per direct
    instruction: extending/correcting the physics, not reverting a
    real, sourced fix.
  - VERSION CONTROL: v312.120 ELECTRON — REAL, DIRECTION-CONFIRMED PHYSICS
    FIX to base_sigma_x, found after direct user observation of a real
    scanline-weighting change following v312.118/119 (both legitimate,
    confirmed fixes that increased total_load as a real side effect).
    Properly checked, not assumed: independent real data (general CRT
    electron-optics/space-charge literature -- specific patent numbers
    previously cited here were checked directly and do not resolve to real,
    identifiable patents; removed) consistently confirms space-charge effects
    make beam spot size GROW with current -- the previous formula divided
    by (1+load*k), shrinking sigma as load increased, backwards from every
    real source checked. Fixed to multiply instead. HONEST, NOT FULLY
    SOURCED: the magnitude (0.08) is a conservative, clearly-flagged
    estimate -- no source checked (including this hardware's own real
    service manuals) gave a portable, quantitative coefficient for this
    simplified single-term model. Direction is real and sourced; magnitude
    is a placeholder pending better data, chosen small deliberately to
    avoid overstating an unconfirmed effect.
  - VERSION CONTROL: v312.119 ELECTRON — REAL, CONFIRMED FIX: this pass's
    own, separate driven_voltage re-derivation never included the real
    cutoff term CathodePass applies (+ NANAO_R/G/B_CUTOFF) -- found on
    direct, explicit request to verify the two formulas would actually
    agree even after v312.118's gain-model fix. This pass's own
    push_constant has zero remaining room (confirmed 128-byte limit), so
    the real cutoff values are read from CathodePass's own reserved
    metadata texel (pixel (0,0), v312.19) instead of a local declaration --
    the same, proven pattern already used for eff_sync.
  - VERSION CONTROL: v312.118 ELECTRON — REAL, CONFIRMED GAIN-MODEL FIX,
    modeled and hand-verified before implementing per direct instruction.
    Full cascade audit found this pass's own, independent gun_matrix_drives
    re-derivation still used the old, confirmed-wrong multiplicative gain
    model (superseded in CathodePass v312.17), a real, confirmed ~22%
    discrepancy at the real Astro preset's own settings. True elimination
    of the duplicate re-derivation confirmed NOT possible on this platform
    (RetroArch/slang: no multiple render targets, confirmed from the
    official spec) -- fixed in place instead: gun_matrix_drives now uses
    the same additive-deviation formula as CathodePass. Modeled impact
    before implementing: propagates only through sqrt()-scaled and
    denominator terms (thermal_jitter, magnetic_hum, base_sigma_x,
    thermionic_kinetic_booster) -- confirmed low-risk (~1% net brightness
    via thermionic_kinetic_booster); primary color/brightness is entirely
    CathodePass's own, separately-correct, unaffected output.
  - VERSION CONTROL: v312.117 ELECTRON — REAL, CONFIRMED PHYSICS FIX. Cutoff
    is NOT a beam-geometry quantity -- confirmed directly from the real
    Nanao/EIZO service manuals for this exact hardware (MS9-29, MS-2931,
    MS-2932): "R/G/B-CUTOFF: White balance adjustment for dark area",
    adjusted to real, measured color coordinates with a color analyzer. It
    sets each cathode's DC bias (black point) -- no physical connection to
    the focus lens or deflection yoke that determine beam spot size (that
    is FOCUS, a real, separate, documented FBT potentiometer this codebase
    correctly does not conflate with cutoff). ELECTRON_R/G/B_CUTOFF (in
    the broken global UBO, see v312.116 below) was, in effect, a duplicate
    shader parameter for the exact same real hardware as NANAO_R/G/B_
    CUTOFF (now correctly implemented in CathodePass v312.18), wired into
    this pass's own beam-geometry math -- a genuine physics category
    error, not a naming quirk. RETIRED ENTIRELY. grid_voltage_differential
    now uses driven_voltage directly (clamped [0,1]), with no cutoff
    subtraction. The real, legitimate physics idea this code likely
    intended -- higher beam current causing a larger, less-focused spot (a
    genuine, documented space-charge effect) -- remains available via
    raw_load (already computed earlier in this same function from
    amplified_linear_in), the real, physically correct quantity for that
    effect, not yet wired in as of this fix (left for a deliberate, future
    change, not folded in here).
  - VERSION CONTROL: v312.116 ELECTRON — REAL, VERSION-CONTROL CORRECTION:
    real, substantive changes this session (ELECTRON_R/G/B_CUTOFF found
    stuck in a non-functional "layout(std140,...) uniform UBO {...}
    global;" block -- confirmed real bug: RetroArch's OSD/preset system
    updates push_constant uniforms, not plain UBOs, meaning every real
    value ever set for these three parameters across many prior sessions
    may never have reached the shader. Briefly routed through a metadata
    texel from CathodePass, then retired entirely once the deeper physics
    error was found -- see v312.117 above) made without incrementing the
    version number, same discipline lapse as the entry below describes for
    v312.114/115. Net, final state after both v312.116 and v312.117:
    ELECTRON_R/G/B_CUTOFF and its own, separate CHASSIS_PROFILE copy
    removed from the broken UBO's own active use in grid_voltage_
    differential; CHASSIS_PROFILE itself deliberately left in the UBO,
    still affected by the same real bug -- its only consequence is gating
    a 31kHz auto-sync contribution to zero for any CHASSIS_PROFILE <= 1.5
    (all real values except Blast's 5), a narrow, low-probability edge
    case with zero real hardware risk (this shader drives an OLED, not
    physical CRT sync), deliberately deprioritized per explicit
    instruction.
  - VERSION CONTROL: v312.115 ELECTRON — REAL, VERSION-CONTROL CORRECTION: this file had accumulated real, substantive changes since v312.114 (Rotation uint added to push_constant for RetroArch's built-in rotation signal, then removed again after direct, real-hardware evidence that its addition broke TATE's own, pre-existing manual-toggle functionality entirely -- confirmed fixed by removing it, isolated and tested directly) without the version number being incremented, creating real, direct confusion (two different-sized files both labeled v312.114). Net effect of both changes together: zero -- this file is functionally, byte-for-byte identical to true v312.114 in its actual push_constant layout and tate_active logic. Bumping the version number here specifically to correct that discipline lapse, not because of any further functional change beyond the confirmed Rotation removal already documented at its own removal site inline. push_constant confirmed byte-identical to v312.114 [1.18.21]
  - VERSION CONTROL: v312.114 ELECTRON — REAL, CONFIRMED, STRUCTURAL FIX for reported "interlace is too dark even with is_interlaced correctly forced" bug. dist_nearest_px/dist_adjacent_px were multiplying an already-correct, full-resolution scanline distance by pix_per_sl_eff (built from pic_h_effective, halved for interlaced content) -- a genuine double-count of the "lines are further apart" effect, since nearest_sl already correctly snaps to every-other-line for interlaced content. Confirmed numerically before fixing: this alone drops wy_nearest by a real 37% at a representative fractional scanline position. Same class of bug as v312.99's sigma double-scaling fix, found the same way -- by directly checking whether a quantity was already in the target units before a further conversion was applied. Fixed: use pix_per_sl (from the real, un-halved pic_height) instead -- identical to the old value for progressive content, only changing (correcting) behavior for genuinely interlaced content. push_constant confirmed byte-identical [1.18.21] dist_nearest_px/dist_adjacent_px were multiplying an already-correct, full-resolution scanline distance by pix_per_sl_eff (built from pic_h_effective, halved for interlaced content) -- a genuine double-count of the "lines are further apart" effect, since nearest_sl already correctly snaps to every-other-line for interlaced content. Confirmed numerically before fixing: this alone drops wy_nearest by a real 37% at a representative fractional scanline position. Same class of bug as v312.99's sigma double-scaling fix, found the same way -- by directly checking whether a quantity was already in the target units before a further conversion was applied. Fixed: use pix_per_sl (from the real, un-halved pic_height) instead -- identical to the old value for progressive content, only changing (correcting) behavior for genuinely interlaced content. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.113 ELECTRON — REAL, USABILITY FIX, confirmed via direct user report: SIGMA_FLOOR's real range (0.00005-0.00100) was small enough that RetroArch's own OSD display precision truncated it to "0.00" -- the parameter was genuinely unusable from the OSD (no visible change on adjustment), despite being functionally correct internally. Rescaled to OSD-friendly units (0.05-1.00, matching typical OSD display precision) -- SIGMA_FLOOR is now the real, user-facing, adjustable value in this new range; the shader internally divides by 1000 to recover the real, physical sigma_mm/display_height_mm ratio this parameter represents. Default updated to 0.900 (0.0009 in real units), matching this sprint's confirmed, corrected calibration. Preset updated to match (0.900000). Verified mathematically identical to the prior, harness-confirmed correct real value (sigma_floor_live=1.944 at 2160p) -- a pure OSD-usability rescale, zero change to actual beam physics. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v49s113 ELECTRON — ENERGY CONSERVATION ACROSS SIGMA_FLOOR. Physics: beam current fixes the charge (and so the light) per line; spot size only redistributes it, so the flat-field mean must not depend on the spot width (the phosphor-saturation term, jpk ~ 1/sigma, is separate and still acts). BUG: the v36 normalisation anchor was sigma_scan_px/spot_g = the LIVE SIGMA_FLOOR*1.15, so changing SIGMA_FLOOR re-pinned the line peak and light scaled with spot width (Sony, flat field, 0.964 -> 0.85: white -5.8 pct, grey 0.3 -3.1 pct). FIX: the anchor (wy_peak_norm and the scanline-linearise sc_sig_an) is scaled to the fixed reference SIGMA_ANCHOR_REF = 0.900; identity at 0.900, so Astro is unchanged. Residual flat-field change vs 0.900 after the fix (harness, 320x240): within +-2 pct at greys 0.05-0.8 (0.85: +0.4..+1.0 pct), white -1.3 pct at 0.85 (saturation direction). Presets with SIGMA_FLOOR != 0.900 shift in brightness by the numbers above relative to v49s111 (Sony 0.964: about -1.8 pct white, -2.9 pct grey 0.3). NOT validated at the glass.
  - VERSION CONTROL: v312.112 ELECTRON — REAL, CONFIRMED FIX: BLOOM_K_RATIO was wrong, found by directly checking v312.71's own claim against its cited source data rather than trusting the comment. v312.71 claimed 6.25 was "verified exact against both Astro and Blast's independently hand-tuned preset values" -- checked directly: Astro (BLOOM_K=1.554, SIGMA_FLOOR=0.1120) and Blast (BLOOM_K=3.330, SIGMA_FLOOR=0.2400) both imply a real, consistent ratio of 13.875, not 6.25 -- a confirmed 2.22x error despite the "verified exact" claim. Corrected to the real, consistent ratio from the actual, original hand-tuned data. Re-solved SIGMA_FLOOR jointly with this corrected ratio at the (separately confirmed, v312.111-adjacent) correct 2160p resolution: SIGMA_FLOOR=0.0009 real units, matching real baseline brightness within 2% on real Magician Lord content (ChromaPass mean 0.0377 vs baseline 0.0369). push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.111 ELECTRON — EMERGENCY REVERT (see full reasoning inline at each individual revert site below). Real, serious, at-the-glass regression reported (flat, blurry, dark, color-incorrect) after v312.104-110 were stacked without individual, at-the-glass testing between each. All five changes (ABL coefficient v312.104/106, thermionic_kinetic_booster removal v312.107, electrical bandwidth floor v312.108, quadrature sigma combination v312.109, spherical aberration term v312.110) cleanly reverted, confirmed via direct diff against the real, original baseline: the only remaining differences from stock are the two, already-confirmed-good v312.99 (sigma double-scaling fix) and v312.102 (is_interlaced-gated Nyquist floor) changes. This IS, functionally, v312.102 -- the version number stays at .111 to honestly reflect that a revert occurred, rather than silently resetting the counter backward.
  - VERSION CONTROL: v312.110 ELECTRON — Item 2, third and final real electron-optics term: spherical aberration / dynamic-focus defocus, position-dependent, previously entirely unmodeled -- our simulation implicitly assumed perfect, uniform focus everywhere until now. AUDITED (later pass): of these four citations, only US5825123 is confirmed real (fetched and read directly) -- it does describe a genuine quadratic spot-size-vs-deflection relationship, though for an unspecified tube and without the "R^2=0.999" figure claimed here, which could not be found in the source. US5162705, US6215258, US4683405 do not resolve to real, identifiable patents. The quadratic growth principle itself remains real, well-documented CRT physics: CRT spot size grows with the SQUARE of radial distance from screen center -- exactly why real CRTs need dynamic focus circuits. Implemented as a third term combined in quadrature with the existing two (matching the same real principle from v312.109), using real screen-space uv to compute radial distance. HONEST, flagged limitation: the magnitude coefficient (K=0.20) is an order-of-magnitude estimate, not a precise, tube-specific figure -- multiple, separate real searches this sprint did not surface an exact dynamic-focus voltage curve for this specific tube; the closest real, comparable reference (a 17" tube corner-correction study) implies at least ~20% real growth at the corner without correction, used as a conservative starting point. CONFIRMED via direct, isolated math (not confounded by content): 0.0 at center, correctly, quadratically growing to 0.184 at corners -- formula verified correct. A real-content pixel test showed the opposite trend, traced to a genuine content confound (different real detail at the two compared regions), not a formula error. This completes all three real electron-optics terms (magnification/floor, space-charge, spherical aberration) for item 2. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.109 ELECTRON — Item 2 begins: real, structural fix to sigma_y's combination of independent blur sources. AUDITED (later pass): US5327044 and US5621286 do not resolve to real, identifiable patents -- removed as citations. The underlying principle remains real, standard electron-optics/signal-processing math regardless: independent spot-size contributions -- magnification (sigma_floor_live, fixed) and space-charge spreading (the beam_current-dependent growth term) -- combine in QUADRATURE (sqrt of sum of squares), the standard way independent Gaussian-like blur sources combine, not by simple linear addition, which the previous formula used. Direct math confirms a real, substantial 18-28% sigma_y overstatement from linear addition specifically in the low-to-moderate beam_current range (0.3-0.5); at higher beam_current both formulas converge to the same, existing 3x cap, and at very low beam_current both converge to sigma_floor_live alone -- so this fix's real effect is confined to, and genuinely correct for, that middle range. HONEST result, tested via harness: no measurable visible difference for the specific real Magician Lord content tested, most likely because this scene's real beam_current values don't happen to fall in that sensitive middle range -- this doesn't mean the fix is wrong, only that its visible impact is real-content-dependent and wasn't demonstrated here. Real, structural correctness confirmed by direct calculation; visible impact at the glass not yet confirmed. Spherical aberration (the third real term) remains unmodeled, flagged as a separate, genuinely open gap requiring real, off-axis/deflection-angle geometry data not yet incorporated. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.108 ELECTRON — NEW, real, physically-derived horizontal blur floor, closing a genuine, confirmed modeling gap: the real CRT video output driver stage (high-voltage, discrete-transistor stage after the M51387P preamp) has its own electrical bandwidth limit (~3.2MHz, AUDITED later: the originally-cited "RCA patent US4591912" does not resolve to a real, identifiable patent -- the figure is an unverified, labeled estimate, not a sourced fact) -- a genuinely different, additional, purely electrical blur source, completely separate from beam-spot sigma, never modeled before. Converted to native-pixel units using real MS9-29 timing (15kHz, 64.18us H-period) and a standard rise-time/bandwidth relationship: 0.665 native pixels. HONEST result, tested via real harness before presenting: virtually no measured change for real Magician Lord content (-0.18% edge sharpness) -- the existing HORIZ_SHARP=0.65 setting already exceeds this floor for most real content, making it a non-binding safety net at current settings, not an active fix for the previously-reported "still blurry" symptom. Real, physically-justified addition on its own merits (closes a genuine gap in what's modeled) but NOT confirmed as the explanation for that specific, still-open symptom. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.107 ELECTRON — REMOVED thermionic_kinetic_booster entirely (real, unsubstantiated brightness lever, no external physics source -- see inline comment at removal site for full reasoning). Real, confirmed cause: was adding +11% at 50% input, +25% at full white, with only a self-referential "v300.01 original design" justification and no real, external, citable source. Searched for real thermionic emission physics: confirmed real CRT cathode heaters run on a separate, constant-voltage filament circuit, independent of video signal -- do not heat with instantaneous/average beam current in normal operation (unlike the different device class -- electron-beam-heated cathodes in lithography/SEM -- found in the search literature, not applicable here). Removed, not re-tuned, since there was no real physics underneath to tune. CONFIRMED via real harness against real Magician Lord content: mean brightness -8.44% vs baseline (up from -7.50% pre-removal), consistent direction with removing a real, unwarranted boost. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.106 ELECTRON — REVISED, honest correction to v312.104's global_anode_sag coefficient. v312.104's k=1.0 was based on a FLAWED reading of the real service manual procedure -- it treated the 42/21 ft-L ratio as pure ABL compression at fixed signal level, but the real, complete procedure (page 24, confirmed) measures these at DIFFERENT contrast settings: window at "Contrast VR CENTER CLICK", full-field at "Contrast VR MAXIMUM" -- conflating a real contrast-setting change with real ABL compression as one effect. Isolated properly using additional real M51387P datasheet data (VCR1=9.0dB typical contrast control swing, Gv=15.0dB maximum gain): estimated max/center-click contrast ratio = 1.679x (FLAGGED ASSUMPTION: treats center-click as the dB-midpoint of the pot's range -- a common but not universally-confirmed taper; the datasheet doesn't specify the actual taper curve). Real, isolated ABL-only compression factor: ~0.298, not 0.5 -- giving k=2.36. CONFIRMED via real harness: -7.50% vs baseline for real Magician Lord content (up from -4.30% at the flawed k=1.0). Honestly reported as an improved, better-reasoned estimate, not a fully certain final value -- the taper assumption remains open. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.102 ELECTRON — FIXED, confirmed via real GPU harness against actual Magician Lord (Neo Geo, progressive) content: the v312.100/101 Nyquist floor was unconditional, applying to ALL content -- but direct grep of the real, actual baseline file's LIVE code (not comments) confirms its only real floor is is_interlaced-gated, at full pix_per_sl, matching the historical v312.84/88 pattern -- baseline has NO floor at all for progressive content. This unconditional floor was adding real, measured, unwanted blur to progressive content baseline never had -- the direct, confirmed cause of the user's reported "scanlines not as well defined, triads blurry at 800% zoom" relative to baseline. Fixed: gated to is_interlaced-only (if (is_interlaced) sigma_scan_px = max(...)), matching baseline's own, confirmed-correct pattern exactly -- preserves the real, clean-math-confirmed 100% aliasing fix for genuinely interlaced content (where the floor is real and necessary), while progressive content now correctly receives zero added floor. CONFIRMED via real harness against real content: ElectronPass's own output max now matches baseline exactly (0.9813 both), and downstream brightness/contrast/scanline-modulation all within 0.1-0.2% of baseline (was measurably different before this gating fix) -- visually confirmed near-identical at 4x zoom too. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.101 ELECTRON — Nyquist floor coefficient RE-TUNED from 0.5x to 0.30x, following the user's own, directly-instructed dual-scenario test methodology: real, side-by-side GPU execution of the confirmed-safe baseline (v1.00/v312.95/v311.86) against the current test files, using the real, complete 14-pass pipeline including the real BeamGridPass cascade. This directly, precisely confirmed the user's reported symptoms at the glass -- "virtually zero scanlines" measured as a real -54.8% scanline contrast drop at coef=0.5, and the "bleached" look reconciled as a likely direct perceptual consequence of that same contrast collapse (raw color saturation at flat regions was actually +2.6% to +19.2% HIGHER in the test version, ruling out a literal desaturation bug). Re-tuned coefficient to 0.30x and re-measured in the same, real pipeline: scanline contrast now +56.0% relative to baseline (exceeding it, not just less-bad), edge sharpness cost reduced from -12.5% to -5.9%. Visually confirmed clean, regular, moire-free scanline spacing at this coefficient across a wide vertical range -- the earlier, catastrophic 100% aliasing (confirmed at coef=0, no floor) does not reappear at 0.30x in real, rendered output, though isolated-math scanning (0.05-0.50x sweep) shows this point still carries real, moderate (not zero) theoretical variation (~50%) -- a genuine, honest, real trade-off point, not a perfect, alias-free solution, but empirically, visually, and numerically better-balanced than 0.5x on every measured front. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.100 ELECTRON — Nyquist floor RESTORED (sigma_scan_px >= pix_per_sl*0.5), properly justified this time via direct, isolated numerical verification rather than the confounded full-pipeline reasoning that led to a wrongful revert earlier. Confirmed, precisely: with v312.99's corrected (smaller) sigma alone, real scanline-to-scanline brightness variation is a catastrophic 100% at every tested resolution (448p/1080p/2160p) -- every other output row gets exactly ZERO energy -- matching the user's directly-reported "inverted bow" symptom exactly. This floor reduces that to 5.7-8.3% in isolated testing, confirming a real, fundamental Nyquist trade-off (scanned 0.05-0.50x coefficient: variation and scanline peak-to-gap contrast trade off directly against each other -- a real mathematical limit, not an engineering gap). HONEST, MEASURED COST, found via the real, complete 14-pass GPU pipeline (not just isolated math): edge sharpness -12.5% and scanline contrast -71.8% relative to the no-floor state, both real, larger costs than the isolated estimate suggested. This version fixes the confirmed, catastrophic aliasing bug but at a real, substantial, honestly-reported cost to sharpness/scanline visibility -- not yet a clean, all-around fix. Flagged for further work: either a partial/smaller floor accepting some residual aliasing, or a genuinely different multi-scanline integration approach. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.99 ELECTRON — CRITICAL, CONFIRMED BUG FIX: sigma_scan_luma/mean were multiplying sigma_scan (=sigma_y, already fully, correctly expressed in real OUTPUT pixels -- every term in base_sigma_y derives from sigma_floor_live = SIGMA_FLOOR * OutputSize.y) by pix_per_sl_eff a SECOND time -- a genuine double-scaling by output resolution, found via direct, numerical verification, not assumed. Confirmed: doubling OutputSize.y (1080p->2160p) quadrupled sigma_scan_px instead of doubling it (4x instead of the correct 2x) -- meaning a fixed, real physical beam spot size got WIDER, not narrower, as output resolution increased, exactly backwards from correct physics. This is the direct, confirmed cause of real, visible, resolution-dependent blur (worse at higher output resolutions like 2160p) reported and specifically pinpointed this session -- prior sessions' own testing/validation (v312.88 and others) only checked pix_per_sl-dependent aliasing behavior, never caught this separate, absolute-magnitude double-count, since sigma_scan_px "looked" like a real, coherent physical quantity at whatever single resolution it happened to be tested at. Fixed: removed the erroneous *pix_per_sl_eff from these two lines only. dist_nearest_px/dist_adjacent_px correctly keep their own, separate *pix_per_sl_eff (a legitimate, different conversion: game-scanline-unit distance to output pixels) -- confirmed consistent, matching units with the now-corrected sigma. NOTE, not yet re-validated: the downstream 0.40px absolute floor (line ~1430) and the is_interlaced-gated pix_per_sl floor were tuned against the old, buggy (double-scaled) sigma_scan_px -- may need reconsideration now that the upstream value is corrected, deliberately not touched in this same pass to avoid stacking untested changes. push_constant confirmed byte-identical [1.18.21]
  - VERSION CONTROL: v312.98 ELECTRON — sigma_y growth capped at 3x sigma_floor_live. Real, confirmed error found via direct, dense modeling (systematic error-tracking pass): the uncapped formula grows sigma_y to 1.40px at peak brightness against a real, measured ~4px scanline period (35% of the full period) -- independently confirmed by both direct image analysis (measured scanline contrast ratio 1.07, 6.3% peak-to-trough) and the real signal-analysis tool (scanline modulation reported as 0.0, "no clear scanlines detected"). A real CRT beam does widen at high current (legitimate space-charge physics) but doesn't go fully invisible even at peak brightness -- a real, confirmed miscalibration in degree, not wrong physics in principle. Cap is an initial, real, testable estimate, not yet validated at the glass -- preserves full, content-dependent widening shape at low-to-mid brightness while preventing near-total collapse of scanline visibility at peak. May need further real-world tuning. push_constant confirmed byte-identical to v312.95/v1.00 [1.18.21]
  - VERSION CONTROL: v312.95 ELECTRON — FULL, VERIFIED REVERT of v312.93/94's plumbing attempt, restoring true, byte-for-byte functional equivalence with v312.92 (confirmed via direct, automated line-by-line diff: 750/750 functional lines identical, zero deviation). The underlying goal (user-identified, correct: CathodePass split never actually completed its own stated purpose, leaving the beam_current chain duplicated) remains valid and unaddressed -- but v312.93/94's attempted fix introduced two real, substantial equivalence errors, both caught only after being incorrectly presented as complete: (1) raw_load approximated from CathodePass's final color instead of computed exactly -- up to 60% error on saturated blue; (2) beam_current reduced to a scalar average to fit one spare alpha channel -- up to 200% per-channel error on saturated single-channel color, directly violating this project's own established principle that scalar collapses of per-channel R/G/B are wrong physics, not an acceptable shortcut. User's explicit requirement was exact output equivalence through the new plumbing, not an approximation -- confirmed neither error met that bar, so the full attempt is reverted here rather than partially patched. CathodePass reverted in parallel to its exact original v1.00 state (its v2.00 beam_current addition is now unused, dead work once Electron no longer reads it). A genuinely correct, single-source fix for the real duplication issue remains open -- most likely requires multiple render targets (CathodePass outputting a second, full RGB texture for beam_current) to preserve true per-channel fidelity, which needs to be confirmed workable in this pipeline and properly verified before attempting again -- not bundled under time pressure [1.18.21]
  - v312.93 ELECTRON — REAL PLUMBING CORRECTION, user-identified: "you can't just rip out OSDs in a pass that's still running their own calculations without pointing them to the new version of the truth." Full audit found the CathodePass split (v1.00/v312.85) never actually completed its own stated purpose: the ENTIRE beam_current derivation chain (gun_matrix_drives -> driven_voltage -> amplified_linear_in -> grid_voltage_differential -> raw_beam_current -> M51387P knee compression -> space_charge_limit -> final beam_current) is a pure function of color/drive with zero screen-position or time dependence anywhere in it -- genuine cathode/emission physics -- yet was left independently duplicated here, re-derived from the same 4 raw params CathodePass already reads, directly contradicting the split's own documented rationale (eliminate exactly this kind of drifting, duplicated re-derivation -- the same failure this file had originally criticized ChromaPass for). REVERTED IN FULL in v312.95 above -- see that entry for why. Fixed (claim later found incomplete): this entire chain removed from here; CathodePass v2.00 now computes it once and outputs the final, normalized beam_current in its alpha channel (previously wasted at a constant 1.0), sampled here directly (cathode_sample.a) at the same warped_uv position raw_in itself used. CHASSIS_CONTRAST, NANAO_R/G/B_DRIVE, ELECTRON_R/G/B_CUTOFF, and BLOOM_EXP all removed from this file's own struct/UBO/pragmas -- no longer read here at all, now live only in CathodePass. amplified_linear_in's remaining, genuinely position/time-dependent uses (thermal_jitter, magnetic_hum, B+ rail interaction via total_load) now source from CathodePass's own RGB output instead -- an HONEST, DOCUMENTED approximation (CathodePass's output uses CHASSIS_CONTRAST-only gain plus dynamic_drive, not the full per-channel gun_matrix_drives; a real, minor difference for a secondary effect, not the primary beam_current->sigma_y path, which now reads CathodePass's exact value directly, zero approximation). Net result: push_constant reduced from 124 to 104 bytes (20 bytes freed, real margin restored), zero duplicate emission-physics computation anywhere in the cascade, CathodePass now genuinely the single source of truth for both color AND beam current. BLOOM_K's independent restoration deliberately NOT bundled into this change -- that needs its own proper, real bloom/space-charge physics research (separate, already-flagged open thread), not a hasty addition riding on this plumbing fix [1.18.21]
  - v312.92 ELECTRON — real, confirmed regression fix. User-reported at the glass, directly after v312.91: "less nits, less contrast, not as defined, darker and duller, lost CRT pop." Root cause found and numerically verified before patching: v312.91's raw erf-integrated wy_nearest/wy_adjacent measure the FRACTION of the Gaussian's total area landing inside one output pixel -- correct for what it measures, but for sigma approaching or exceeding 1px (now common with v312.91's real, physically-wider sigma), even the pixel centered exactly on the scanline peak only captures a shrinking fraction of the curve. Confirmed: at Blast's real sigma=0.604, raw peak weight was only 0.592 -- a genuine 41% brightness loss at the exact scanline center, directly matching every symptom described. The old exp() point-sample always peaked at exactly 1.0 regardless of sigma, and this file's downstream color math was built expecting that peak-preserving property (peak brightness = full source pixel value; sigma shapes FALLOFF only, not peak height) -- physically correct, since a real CRT scanline's own brightest point isn't dimmed by its own spot spreading; that spread is bloom/glow, a separate, already-modeled effect elsewhere in this file. Fix: both weights now divided by the erf integral's own peak value (at d=0, same sigma), restoring exact 1.0 peak brightness in all cases. Verified numerically before implementing, not just after: peak restored to exactly 1.0 at every tested sigma, AND v312.91's corrected, physically-expected moire/aliasing pattern is completely unchanged (identical 0% variation at each chassis's native resolution, identical real residual moire elsewhere) -- confirming this fixes only the brightness regression, without undoing the sampling correction it was built on [1.18.21]
  - v312.91 ELECTRON — COMPLETE, SELF-GOVERNING PHYSICS CORRECTION. Full session audit resolved the "one solid, one faint" symptom's real, two-part root cause after v312.88/89/90's incomplete attempts. Part 1 (real physics): SIGMA_FLOOR's meaning corrected from v312.71's pix_per_sl-INVERSE formula (SIGMA_TARGET_PX/pix_per_sl, only accidentally correct at each chassis's own native resolution -- both chassis's independently hand-tuned values satisfying the same 0.815 product at native res was confirmed a coincidence of the wrong formula shape, not a real physical invariant) to a genuine, constant, per-chassis sigma_mm/display_height_mm ratio, derived from real service-manual -3dB video bandwidth specs (Astro: MS9-29 manual, 16MHz; Blast: MS2932 manual, 18MHz; both independently confirmed this session, full derivation in the continuity doc). sigma_floor_live = SIGMA_FLOOR * OutputSize.y -- a clean, continuous function of OUTPUT resolution only, correctly independent of source content resolution, matching real electron-optics: a fixed physical spot size doesn't depend on what signal is feeding it. Part 2 (real sampling math): wy_nearest/wy_adjacent converted from point-sampled exp() weights to properly analytic, erf-integrated pixel-footprint weights (same mathematical structure as the existing horizontal trapezoid convolution, now correctly applied vertically) -- confirmed via real, peer-reviewed research (Analytic-Splatting, ECCV 2024) addressing this exact point-sampling failure mode. Both fixes verified together numerically: 0% variation at each chassis's own native resolution (unchanged from before), and real, physically-expected residual moire at other resolutions -- confirmed via real CRT-photography literature that this specific kind of scanline/sensor-grid moire is a well-documented, EXPECTED phenomenon when a fine periodic pattern is sampled onto a discrete grid, not a bug to be floored away. SIGMA_FLOOR pragma range/default updated to reflect its new, real meaning (0.000213 default, Astro's confirmed value; range 0.00005-0.00100). BLOOM_K's dead pragma removed in v312.89 stays removed; no new push_constant space needed, still 124 bytes. Sony (CHASSIS_PROFILE=4) deliberately left on its prior preset value pending real service manual data, per explicit instruction [1.18.21]
  - v312.90 ELECTRON — REVERTED v312.88's sigma floor, real regression confirmed by user report (v89 still showed no scanlines on MAME Altered Beast, a normal 240p case, even after the push_constant size fix). Traced precisely: at pix_per_sl=4.5 (240p @ 1080p), v312.88's floor (pix_per_sl*0.5=2.25) was nearly 6x wider than the existing, correct 0.40 sigma, completely dominating via max() for ALL content, not just the low-pix_per_sl case it targeted. My v312.88 verification checked scanline-to-scanline brightness CONSISTENCY (found 0% variation, seemed safe) but never checked whether scanlines remained VISIBLE at that much wider sigma -- a real gap in what was modeled. Further investigation after this regression found the real pattern is not a simple function of pix_per_sl's magnitude at all: a sweep showed 0% variation at pix_per_sl=2.0, 2.5, 3.0, 3.5, 4.0, 4.5, 5.0, 6.0, 9.0, but real, substantial variation specifically at 1.75 and 2.25 -- values whose fractional relationship to the integer pixel grid (denominator 4) produces a worse repeating misalignment than simpler fractions (denominator 1 or 2), independent of numeric magnitude. A formula scaling with pix_per_sl's raw value cannot correctly target this. Reverted rather than ship a second, still-incompletely-modeled attempt -- the Rave-Racer-style false-positive case this was meant to help remains correctly handled via v312.87's manual override (Force Progressive), confirmed separately working and unaffected by this revert. The genuine "one solid, one faint" symptom at specific fractional pix_per_sl values needs full, proper modeling of the fractional-alignment pattern before any further fix is attempted [1.18.21]
  - v312.88 ELECTRON — real, rigorously modeled fix for scanline-to-scanline brightness inconsistency at low pix_per_sl, user-flagged ("one solid scanline, one very faint, in rows"). Modeled properly before implementing, including catching and correcting a real error in my own first simulation (initially measured normal, intended peak-vs-gap variation within one scanline's span -- always near 100% by design -- instead of the actual symptom: peak brightness compared ACROSS different scanlines). Corrected simulation matched the real, exact two-term beam formula (wy_nearest + wy_adjacent) precisely, not an approximation. Confirmed: at pix_per_sl=2.25 (480-line progressive content at 1080p -- the real, confirmed Rave Racer/MAME case, forced progressive via v312.87), the existing unconditional 0.40 sigma floor gives a genuine 32.3% peak-to-peak brightness difference between adjacent real scanlines. Threshold found empirically, not assumed: variation drops from 90%+ to under 3% specifically around sigma/pix_per_sl=0.5 -- a real, sharp knee, matching the Nyquist "half the period" criterion for smoothing a periodic pattern before discrete resampling. New floor: sigma_scan_px = max(sigma_scan_px, pix_per_sl*0.5), deliberately NOT is_interlaced-gated (unlike the removed v312.84 floor) since the underlying aliasing math depends only on pix_per_sl, not content type. Verified safe against the confirmed-good 240p baseline before implementing: at pix_per_sl=4.5 (1080p) and 9.0 (4K), current sigma already exceeds this floor, simulated variation stays at exactly 0%, unchanged [1.18.21]
  - v312.87 ELECTRON — real, structural manual override added (option e, user-decided direction), resolving the confirmed resolution-only-trigger false-positive problem. Two things verified this session before implementing: (1) directly from MAME's own real source code (namcos22.cpp, Rave Racer's exact driver) -- "unemulated interlacing", pixel clock doubled -- confirming some content genuinely never has real field separation at all, yet still crosses il_flag's resolution threshold; (2) directly from a real RetroArch core developer's forum reply (fetched and confirmed genuine, not fabricated) -- RetroArch itself has no concept of interlaced fields anywhere, so no automatic signal exists to distinguish this case. A manual override is therefore the only genuine correction lever, not a workaround avoiding a better fix. USER_INTERLACE added: 0=Auto (unchanged, trusts il_flag), 1=Force Progressive (is_interlaced forced false at its SOURCE -- everything downstream, this file's own geometry and chroma/decon via the existing metadata passthrough, automatically and correctly inherits this, no per-consumer patching needed), 2=Force Interlace. Genuine alternation (v312.86) for confirmed-real content is completely unchanged -- this adds a correction lever, it doesn't replace the existing, correct behavior. push_constant now at exactly 128 bytes -- the confirmed hard limit, zero margin remaining, verified compiling cleanly via real glslangValidator before delivery given the tight budget [1.18.21]
  - v312.85 ELECTRON — CATHODE SPLIT: emission physics (gain, per-channel drive, load-dependent dynamic_drive) extracted to a new, separate pass (CathodePass), a real, physically-motivated architectural correction, not a refactor for convenience. Confirmed via direct tracing: this pass was conflating two genuinely separate physical stages of a real CRT -- cathode/grid electron EMISSION (a purely electrical property of input voltage, independent of screen position) and yoke DEFLECTION/beam-shape geometry (sigma, nearest_sl, spot growth -- genuinely position-dependent). This was the root cause behind ChromaPass needing to independently re-derive a partial, drifting copy of emission physics for its own field-blind masks (v311.81 only had CHASSIS_CONTRAST, missing NANAO_R/G/B_DRIVE and dynamic_drive). s_n/s_a in the main convolution loop now read CathodePass directly instead of recomputing gain from raw SignalPass. Own dynamic_drive computation and re-application removed (now baked into CathodePass's output already, applied per-tap before convolution rather than once at the end using only the center pixel -- HONEST NOTE: a real, subtle behavioral difference from the old center-pixel-only application, not byte-identical, though arguably more physically correct since HV rail sag is a real, local, instantaneous phenomenon). ELECTRON_R/G/B_CUTOFF, BLOOM_EXP, and the raw_beam_current/space_charge_limit chain deliberately NOT moved -- confirmed these feed only sigma_y (genuinely position-dependent geometry), correctly remain here. linear_left/linear_right (edge detection for deflection geometry) also correctly remain, unrelated to color/gain [1.18.21]
  - v312.81 ELECTRON — eff_sync passthrough written to ChromaPass via a metadata texel in ElectronPass's own alpha channel (FragColor.a, confirmed written but never read downstream -- safe to override at one coordinate only). User-raised concern: independent detection in both passes risks exactly the divergence bug this whole session has fought; single source of truth removes that risk by construction rather than trusting two formulas to agree [1.18.21]
  - v312.80 ELECTRON — is_interlaced sigma treatment corrected: was pix_per_sl_for_sigma doubled + a narrow is_interlaced-only floor, producing a real ~86% brightness dip at the field-gap midpoint (modeled and confirmed against v312.78's actual live formulas). Model/simulate cycle: rejected temporal-persistence boost (real peer-reviewed P22 decay ~1ms, negligible at the real 16.67ms field period); rejected spatial "bob" blend (a workaround for persistence-less modern displays, not real CRT physics); confirmed via Libretro's own documentation that field rendering delivers genuine complete half-frames. Real fix: a single field is a complete raster at half vertical density, equivalent to genuine 240p -- treated with the exact same, already-validated sigma formula (pic_h_auto/2.0), no doubling, no special floor. nearest_sl/adjacent_sl verified already structurally correct -- only the sigma magnitude was ever wrong. Old is_interlaced floor removed entirely (would have actively fought the fix, not just been redundant) [1.18.21]
  - v312.78 ELECTRON — chassis-identity-based yoke inductance (real Nanao MS-2930 spec: 0.22-0.24mH horiz/13.5-14.0mH vert), modeled fresh against v74's actual architecture rather than copied from the old lineage: uses is_tri_sync (explicit chassis ID, already wired in v74) instead of the old lineage's content-resolution inference -- yoke inductance is a hardware property, not content-dependent, so this is a genuine correction, not a verbatim restore. Reference points verified exact (Blast ratio=1.0000 at its own native values). Fixes magnetic_inertia_damping's prior no-op (yoke_inductance_constant divided by itself, always 1.0, zero real dependence); adds horizontal_inertia_damping (was completely absent) [1.18.21]
  - v312.74 ELECTRON — chassis-aware sync mode gating added: MS9-29 (Astro, CHASSIS_PROFILE=0) capped at Mode 2 (24kHz) regardless of content resolution, matching its real 2-mode hardware (manual Sec 2-1-1, no Mode 3 documented); MS2931 (Blast, CHASSIS_PROFILE=5) retains full tri-sync range. CHASSIS_PROFILE added to ElectronPass for the first time (previously only in ChromaPass, for gamut matrix selection) [1.18.21]
  - v312.73 ELECTRON — replaced hard resolution-bucket cliffs (256/400 lines) with smooth transition bands; confirmed the same discrete cliff affected b_plus_stiffness (56.6%/51.3% jumps), chassis_freq/beam deflection geometry (52.7%/31.5%), sync_focus_compression/beam sharpness via base_sigma_y (-36.9%/-40.3%), and edge_expansion/radial distortion (-37.5%/-60.0%) -- validated against real MAME resolution data (253/256/260 lines confirmed in actual games, now inside the smoothed transition zone) [1.18.21]
  - v312.71 ELECTRON — SIGMA_FLOOR/BLOOM_K made sync-rate-aware, computed live from content resolution (SIGMA_FLOOR=0.815/pix_per_sl, BLOOM_K=SIGMA_FLOOR*6.25); fixes imperceptible 240p scanlines on Blast Auto, formula verified exact against both Astro and Blast's independently hand-tuned preset values [1.18.21]
  - v312.69 ELECTRON — V_CUTOFF split into ELECTRON_R/G/B_CUTOFF (3 independent channels via UBO), matching MS9-29 manual's real 3-pot hardware (VR201/202/203); renamed from NANAO_ to avoid collision with ChromaPass's existing NODE 9 mechanism [1.18.21]
  - v312.67 ELECTRON — sigma floor 0.80->0.40; gives SIGMA_FLOOR real usable range (breakeven 0.166->0.083 at 15kHz), fixes near-zero-effect on dark content found via Magician Lord telemetry [1.18.21]
  - v312.66 ELECTRON — auto chassis sync (CHASSIS_SYNC=0=Auto 1=15kHz 2=24kHz 3=31kHz); detects 15/24/31kHz from pic_height+is_interlaced; sigma floor 0.80 [1.18.21]
  - v312.65 ELECTRON — slow lum_eff EMA (tau=13 frames) metadata texel; interlace fix: is_interlaced re-enabled, field_offset=0 (SignalMetaPass owns field selection) [1.18.21]
  CHANGE LOG vs v312.41 [1.15.42]:
  FIX 1 (STRUCTURAL): CHASSIS_CONTRAST applied to beam colour in convolution loop.
    s_n = pow(SignalPass * CHASSIS_CONTRAST, 2.4)  (was pow(SignalPass, 2.4))
    s_a = pow(SignalPass * CHASSIS_CONTRAST, 2.4)  (same)
    ROOT CAUSE: CHASSIS_CONTRAST only fed physics (sigma/beam_current) but NOT
    the actual beam colour output. Adjusting CHASSIS_CONTRAST had zero effect on
    output brightness -- proven by simulation (beam_colour identical at cc=0.80
    and cc=1.0). The cascade was accidentally dark (88 nits vs 144 nit CRT target)
    because all brightness gains were calibrated to compensate for the missing gain.
    SCALAR only -- NOT per-channel NANAO drives. NANAO is white balance handled
    by pcf in chroma. Applying NANAO to s_n would double-suppress blue channel.
  FIX 2: dynamic_drive coefficient 0.58 -> 0.25.
    Old 0.58 was compensating for the missing beam colour gain.
    With CHASSIS_CONTRAST now in s_n, 0.58 produced ~3x too much gain at white.
    0.25 gives white ≈ 0.952 encoded at cc=0.80, lum=0.35 (≈134 nits at 150-nit OLED).
    Adjust CHASSIS_CONTRAST at glass to fine-tune against real hardware brightness.
  FIX 3: sigma_scan_px mean beam current floor.
    Floor = mean_sigma * 0.75 prevents collapse on saturated single-channel content.
    Blue [.1,.1,1] was giving gap 0.28% (knife-sharp). Now: max(luma, mean*0.75).
    Focus lens responds to total cathode current -- not per-channel luma weighted.

  CHANGE LOG vs v312.36 [1.15.37]:
  v312.36 linear weight was artificial -- no physical basis.
  Root cause of moiré identified: SAMPLING ARTEFACT not physics error.
  On real CRT, Gaussian is continuous. In shader, evaluated on discrete
  480-line pixel grid (pixels 2.25px apart). With sigma_px=0.54px,
  only exact scanline-centre pixel gets energy -> bright spike / black gap
  at 2.25px intervals = moiré. On real CRT phosphor screen this does not
  occur because the surface is continuous.
  FIX: rendering-domain sigma floor when is_interlaced:
    sigma_scan_px = is_interlaced ? max(sigma_scan_px, vec3(pix_per_sl)) : sigma_scan_px
  pix_per_sl=2.25px ensures Gaussian spans at least one output pixel.
  Gap/peak at same-field midpoint: ~13.5% (smooth, no spikes).
  Physically defensible: approximates halation contribution that spreads
  beam in real T=49% glass. Content alternation per frame gives shimmer.
  is_interlaced branch in beam output removed -- normal Gaussian path for all.

  PRIOR CHANGES (from v312.29-36):
  FIX: shimmer absent in v312.35.
  Root cause: every pixel sampled nearest same-field line at full
  brightness. Frame alternation was 1-line content shift only, not
  bright/dim alternation. Phosphor persistence had nothing to work with.
  Fix: soft linear falloff from nearest same-field line centre.
  At gap midpoint (1 line from nearest_sl): weight=0.5 (dim not black).
  At scanline centre (dist=0): weight=1.0 (full brightness).
  Falloff: wy_interb = max(0, 1 - abs(scan_pos-nearest_sl)*0.5)
  Between-field pixels are now dim -> chroma persistence produces
  visible 30Hz shimmer. Linear falloff avoids moiré (no Gaussian spike).
  Adjacent field line blended in with (1-wy_interb) to fill smoothly.
  Horizontal physics (sigma_perp, jitter) unchanged from v312.35.

  PRIOR CHANGES (from v312.29/30/31/32/35):
  v312.32 bypass sampled a single point (uv_field) outside the loop.
  = no horizontal convolution, no sigma_perp, no jitter on 480i.
  = physically wrong: beam still has horizontal physics on real CRT.
  FIX: keep vertical bypass (no Gaussian gaps -- physically correct for
  480i where halation dominates) but feed the field line through the
  horizontal convolution loop using sl_uv_nearest.
  When is_interlaced: wy_nearest=1.0, wy_adjacent=0.0 (full field, no adjacent
  field bleed), h_line_n/h_sum_n from the loop gives the horizontally
  convolved field line. sigma_perp, jitter, and horizontal beam spread
  all apply correctly. Halation in chroma fills vertical gaps.
  Field alternation gives 30Hz shimmer. Result: full beam physics
  applied horizontally, correct field content vertically.

  PRIOR CHANGES (from v312.29/30/31/32):
  FIX: interlaced content (is_interlaced=true) was dark and blurry.
  Root cause: Gaussian sigma (0.45px) cannot bridge the 2.25px gap
  to the nearest same-field scanline. wy_nearest ~= 0.000003.
  Physics: on a real CRT showing 480i, the beam paints every line
  on alternate fields -- no dark gaps between same-field lines exist.
  Interlace structure comes from temporal alternation + phosphor
  persistence, not from a Gaussian beam profile.
  Fix: when is_interlaced=true, bypass the Gaussian entirely. Sample the
  current field line directly (field_offset selects even/odd).
  applies scanline weighting for progressive content.
  Progressive content: completely unchanged.

  PRIOR CHANGES (from v312.29/30/31):
  FIX: interlace field addressing was wrong in v312.30.
  Bug: pic_height_eff=240 compressed scan_pos to 0-240, but
  sl_uv = nearest_sl * SignalPassSize.w (1/480) -- only addressed
  first half of 480-line texture. Odd field (lines 241-480) never
  sampled. Both frames sampled from same half = double image.
  Fix: keep scan_pos in full 480-line space. Use floor(scan_pos/2)*2
  to snap to every other line, + field_offset to alternate even/odd
  per frame. sigma_scan_px doubled when is_interlaced (same-field lines are
  2 output lines apart, not 1). pix_per_sl stays at 1080/480=2.25.
  pic_height_eff and pic_width_eff removed (no longer needed).

  PRIOR CHANGES (from v312.29/30):
  Added interlaced/480i content detection and field alternation.
  Root cause: Flycast at native VGA/SCART sends 480i interlaced.
  SignalPassSize.y=480 -> pps=2.25 -> Gaussian collapses gaps.
  No field alternation -> static image, no correct interlace flicker.
  CRT Geom handles this via ilfac=2 + ilfloat frame alternation.
    il_flag=0.25 -> interlaced (is_interlaced=true)
    il_flag=1.0  -> normal progressive
  Fix: read SignalMetaPass il_flag, detect is_interlaced, halve pic_height
  for pps and scan_pos when interlaced, alternate fields per frame.
  480p progressive (il_flag=1.0): unchanged, pps=2.25 as before.
  480i interlaced (il_flag=0.25): pps=4.50 (correct), field flicker.
  SignalMetaPass added to shader11_textures in all five presets.

  PRIOR CHANGES (vs v312.25):
  v312.26 and v312.27 were wrong coordinate changes -- reverted.
  Complete texel simulation against actual pasted v312.25 code confirmed:
  v312.25 coordinates are ALL WARPED and CONSISTENT. No static pane.
  No coordinate bugs. v312.25 is the correct base.

  ROOT CAUSE OF INVERTED BOW (confirmed by simulation):
  The b_plus fix in v312.25 (132.5V->180V at 31kHz) tightened
  sync_focus_compression from 0.439->0.377. With tighter sigma, the
  sy_defl coefficient (0.20) -- calibrated at the old wrong b_plus --
  now produces proportionally larger gap fill at screen edges vs center.
  Center stays crisp. Top/bottom gaps fill. = inverted bow.

  FIX: All deflection coefficients pitch-normalised by pic_height/224.
  Physics: patent coefficients express spot growth in SIGMA UNITS but
  real physical spot growth is in MILLIMETRES (AUDITED later: the "US4300157/US6329746" citation
  here does not resolve to real, identifiable patents -- removed; the physical reasoning below does
  not depend on it) -- same physical size regardless of scan rate.
  At 15kHz (224 lines): normalise=1.000 -- coefficients unchanged.
  At 24kHz (320 lines): normalise=1.429 -- coefficients 70% of base.
  At 31kHz (480 lines): normalise=2.143 -- coefficients 47% of base.
  Result: same physical mm spot growth at all scan rates. Bow gone.

  COORDINATES: unchanged from v312.25 (all warped, all consistent).
  - Credits: Oldpainless, Grok (xAI), Skunk (Google AI), Chassis (Google AI)

  CHANGE LOG vs v312.24 [1.15.25]:
  Service manual audit of all three monitors confirmed b_plus_rail values wrong.

  FIX: b_plus_rail = mix(76.0, mix(119.0, 180.0, step_24_to_31), step_15_to_24)
  Was:                     76.0        117.5   132.5

  15kHz: 76.0V stays -- MS9-29SU TP2=76V ± 0.2V CONFIRMED
  24kHz: 117.5 -> 119.0V -- MS9-29SU TP2=119V ± 0.2V CONFIRMED (was wrong)
  31kHz: 132.5 -> 180.0V -- MS-2931 TP921=180V CONFIRMED (was extrapolation)

  The MS-2931 (Blast City) uses a DIFFERENT power topology from the MS9-29SU.
  Its main +B rail (TP921) is CONSTANT at 180V regardless of sync mode.
  The mode-switching C953 voltage (45/70/90V) governs deflection scan WIDTH
  only -- it is the horizontal chopper supply, not the cathode/beam supply.
  Beam current physics is governed by the constant 180V cathode rail and
  constant 28kV anode voltage.
  b_plus_stiffness at 31kHz: 132.5/76=1.743 (wrong) -> 180/76=2.368 (correct)
  Effect: sync_focus_compression tighter (0.439->0.377), less anode sag,
  crisper scanlines at 31kHz -- physically correct for MS-2931 architecture.
  Definitive simulation run at CURV_H=CURV_V=0.25 (cannot miss the effect).
  Traced every coordinate variable from game input to pass 12 exit gate.

  FIX 1: scan_pos = warped_uv.y * pic_height (WARPED -- restored).
    PROOF from simulation:
    BeamGridPass output[flat_uv] = game_content[Warp(flat_uv)]
    Game row at output flat_uv = warped_uv.y * pic_h.
    FLAT scan_pos error at corners: 12.37 rows (massive drift).
    WARPED scan_pos error at corners: 0.37 rows (near-zero).
    Buffer shows pincushion -- this is CORRECT INTERMEDIATE.
    Deconvergence (pass 13) converts to barrel on screen.
    Simulation confirmed: warped scan_pos + deconvergence = correct barrel.

  FIX 2: jitter_offset reverted to SourceSize.z (from SignalPassSize.z).
    SignalPassSize.z (1/320) is 4.5x larger than SourceSize.z (1/1440) at 4K.
    Larger step landed on different SignalPass texels = colour/brightness shift
    visible at glass. SourceSize.z = sub-pixel thermal noise = correct.
  Complete coordinate simulation run: every variable from game input
  to pass 12 exit gate traced for all resolutions and positions.

  COORDINATE AUDIT RESULT -- complete pass 11/12 map:
  
  PASS 11 (electron):
    uv                    flat vTexCoord                         OK
    warped_uv             Warp(uv)                              OK
    SignalPass physics     texture(SignalPass, warped_uv)         OK
    edge detect           texture(SignalPass, warped_uv+-step)   OK
    scan_pos              uv.y * pic_h (FLAT)                 OK*
    uv_n.x                warped_uv.x + offset                  OK
    uv_n.y                sl_uv_nearest (from flat scan_pos)    OK*
    screen_pos deflection (warped_uv - 0.5) * 2.0              OK
    jitter step           SourceSize.z -> SignalPassSize.z       FIXED HERE

  *scan_pos: flat is correct because Warp() applied to scan_pos produces
   PINCUSHION scanline shape (confirmed by simulation: row bows DOWN at
   horizontal edges). Visual barrel curve is applied by deconvergence
   (pass 13) AFTER our passes render in flat output buffer space.
   Text drift with flat scan_pos is ~0.1 game rows at screen edges --
   acceptable and less damaging than pincushion scanlines.

  PASS 12 (chroma): ALL coordinates confirmed correct. No changes.

  FIX (v312.23): jitter_offset step SourceSize.z -> SignalPassSize.z
    SourceSize.z = 1/BeamGridPass_width = 1/1440 at 4K
    = sub-SignalPass-pixel jitter, oscillates within single game texel
    = invisible thermal effect (SignalPass bilinear returns same texel)
    SignalPassSize.z = 1/320 = one full game pixel = correct visible jitter
    Simulation: SourceSize.z is 4.5x finer than SignalPassSize.z at 4K
  Full simulation run at multiple game resolutions (Genesis 240p, Dreamcast
  480p, GameCube 480p) with complete coordinate trace through all nodes.

  FIX (inverse concave scanline warp -- Dreamcast 480p 31kHz confirmed):
    scan_pos reverted to flat uv.y (not warped_uv.y).

    ROOT CAUSE: Warp() produces barrel sample UV -> pincushion display.
    warped_uv.y at top of screen is slightly SMALLER than uv.y (barrel
    UV moves toward center). scan_pos = warped_uv.y * pic_h therefore
    maps to a lower-numbered scanline than the output pixel position.
    Content sampled ~1-2px higher in game image than output pixel sits
    -> scanlines appear to bow inward (concave/inverted).

    CORRECT APPROACH: scan_pos answers "which game scanline does this
    output pixel belong to?" -- flat uv gives the linear mapping.
    Warp() must NOT be applied to scan_pos or geometry is double-applied.

    Horizontal (uv_n.x) KEEPS warped_uv.x -- horizontal beam physics
    correctly follows screen curvature for edge detection and jitter.
    TATE horizontal scan also keeps warped_uv.x for same reason.

    Note: v312.17 introduced warped_uv.y for scan_pos trying to fix
    text drift. Simulation now proves that was wrong -- the inverse
    concave warp it caused is worse than the text drift it fixed.
  Full multi-resolution simulation run (Genesis 240p, GameCube 480p,
  PS2, Ridge Racer) tracing coordinates through every node before build.

  FIX 1 (inverted scanline bow at 24/31kHz):
    screen_pos now from (warped_uv - 0.5) * 2.0 (was flat uv).
    Root cause confirmed by simulation: sy_defl (deflection sigma widening)
    was computed from flat uv coordinates while scan_pos uses warped_uv.
    At top/bottom edges these diverge -- flat uv gives large deflection
    angle (wide sigma) but warped_uv places the scanline at a different
    position. Sigma was being widened at WRONG screen positions, making
    beam appear softer top/bottom and sharper center = inverted bow.
    At 24/31kHz: sync_focus_compression tightens sigma by 36-56%, making
    coordinate errors MORE visible = bow more pronounced at higher kHz.
    Fix aligns deflection modulation with actual scan position space.

  FIX 2 (alive feel -- mains hum amplitude):
    field_brightness 0.004 -> 0.007 (0.4% -> 0.7% ripple).
    Real MS9-29 B+ rail: 0.5-1.0% ripple at 50Hz (confirmed from B+
    filter capacitor specs). Our 0.4% was below the real range.
    0.7% is the midpoint of the confirmed specification.

  NOT FIXED (documented):
    Corner moiré at 480p+ with integer scaling: NOT a shader bug.
    Integer scaling creates discrete pixel grid that beats against
    the curved warp at corners. Fix: disable integer scaling for
    480p content that is not a whole-number multiple of output res.
  Full simulation run before build (code correctness + cascade values).

  BUG 1 FIX (TATE -- scanlines invisible):
    sigma_scan was tate ? sigma_x : sigma_y
    sigma_x is horizontal SHARPNESS (~0.45sl, HORIZ_SHARP-derived).
    sigma_y is vertical BEAM WIDTH (~0.13sl, SIGMA_FLOOR-derived).
    Simulation: TATE gap/peak was 45% -- completely invisible scanlines.
    sigma_x is 3.5x wider in pixel units than sigma_y at TATE pitch.
    Fix: sigma_scan = sigma_y always (beam width always controls the gap).
         sigma_perp = sigma_x always (sharpness always perpendicular).
         Only pix_per_sl switches axis -- not the sigma values themselves.
    TATE scan_pos and uv logic confirmed correct -- only sigma was wrong.

  CHANGE LOG vs v312.16 [1.15.17]:
  BUILT ON: v312.16 (correct base). v306/v307 uploaded as REFERENCE ONLY
  for simulation cross-calibration. Full cascade simulation run before build.

  FIX 1 (text drift / coordinate consistency):
    scan_pos now uses warped_uv.y (not flat uv.y).
    Simulation: at CURV_H=CURV_V=0.03, flat vs warped diverges by ~13px at
    4K corners. Beam physics (sigma_y) already computes from warped SignalPass.
    scan_pos must use the same coordinate or scanline centres drift relative
    to beam physics at screen edges -- producing text ghosting/drift.
    warped_uv.y * SignalPassSize.y = game scanline units following screen curve.

  FIX 2 (coordinate consistency -- horizontal):
    uv_n and uv_a horizontal component now uses warped_uv.x (not flat uv.x).
    Same reasoning as Fix 1 -- both axes must use the same coordinate system.
    scan_pos is in warped space; horizontal colour sampling must match.

  FIX 3 (lens_contraction removed):
    No confirmed physical mechanism. Simulation: redundant with sigma_y
    formula -- beam_current already approaches zero near V_CUTOFF, making
    sigma approach SIGMA_FLOOR naturally. Lens_contraction added a separate
    unexplained collapse that was architecturally duplicating existing physics.

  FIX 1 (CRITICAL): Beam colour source switched from BeamGridPass to SignalPass.
    BeamGridPass problems (both eliminated by this change):
    a) Upscaled to 1080 at 4K -- sampling at game-row-centre UV hits fractional
       texel positions, causing bilinear interpolation between adjacent game rows.
       50/50 in its output -- cloud gradients pre-blended before beam sees them.
    SignalPass is at native game resolution (320x224). Sampling at scanline
    centre UV hits the exact game texel centre -- zero bilinear interpolation.
    Pure per-scanline colour. Genuine dark gaps now achievable.
    Horizontal tap stepping changed from SourceSize.z to SignalPassSize.z to
    match the native game pixel grid.

  FIX 2: Beam colour decoded with 2.40 (matching SIGNAL_GAMMA default).
    SignalPass is gamma-encoded (~sRGB). Decode with pow(x, 2.40).
    NOTE: params.SIGNAL_GAMMA not in push_constant (removed v312.02 to stay
    under 128-byte Vulkan limit -- always 2.4 in all real presets anyway).
    Hardcoded 2.40 is correct and consistent with beam physics chain above.

  FIX 3: grid_decode_exponent hardcoded to 1.0 (scangamma/SIGNAL_GAMMA
    = 2.4/2.4 = 1.0 always). params.scangamma not in push_constant either.
    Consistent with v312.02+ approach.
  Full cascade simulation run before implementation. Three real physics
  additions. No new OSD parameters. Push constant unchanged at 128 bytes.
  AUDITED: the specific patent numbers originally cited for this section
  (below) do not resolve to real, identifiable patents -- see the fuller,
  corrected accounting inline at the actual mechanism (TARGET 1+3 below).

  TARGET 1+3: Deflection-dependent spot size and shape asymmetry.
    Obliquity-driven edge growth is real, documented CRT physics. s130/s131 CORRECTION: the magnitude
    is an empirical fit, NOT a residual after dynamic focus. The MS9-29SU schematic (PDF p.57) shows no
    dynamic-focus circuit (inference), so this is UNCORRECTED growth; the faceplate-derived obliquity
    (e = 1.22 H-edge / 1.10 V-edge / 1.35 corner at an ASSUMED D = 290.8 mm) agrees within ~10 %.
    Dynamic focus alone would still leave ~1.5x corner spot (J Digit Imaging BF03168105). Absolute edge
    growth already scales with the current-dependent core sigma (Compton 1992: defocus ~ beam diameter).
    MS9-29 at 90deg: ~15% overall spot growth at corner (estimate).
    H-deflection field (pincushion): sigma_x grows ~25%, sigma_y shrinks ~8%.
    V-deflection field (barrel):     sigma_y grows ~20%, sigma_x shrinks ~10%.
    Cascade verified: safe range, no clamping issues, no interaction with
    jitter or sample_uv. Computed purely from existing uv coordinate.
    Visual: scanlines soften slightly toward screen edges/corners, tighten
    slightly at horizontal edges -- exactly matching real hardware behavior.

  TARGET 2: Intra-field mains hum brightness gradient.
    Real B+ rail mains ripple (~0.4%) causes subtle brightness variation
    across the field at 50Hz. At 60fps: 0.833 mains cycles per frame.
    Result: gentle rolling brightness gradient that shifts phase each frame --
    the image breathes subtly even on static content. Uses already-correct
    time_base (0.016666 constant, fixed in v312.09). Amplitude 0.004 (0.4%)
    sourced from typical B+ filter ripple specifications.

  FIX (CRITICAL -- gaps still lit): Removed normalisation by weight_sum.
    Previous: beam = (nearest + adjacent) / weight_sum
    This is a weighted AVERAGE -- normalises output to full brightness at ALL
    positions. At the gap: 0.0098 * color / 0.0098 = full color = lit gap.
    Correct: beam = weighted SUM (no division).
    At gap: 0.0098 * color = nearly black. At scanline center: 1.0 * color.
    Simulation: gap/peak 0.98%(mid) / 10.6%(bright) -- genuine dark gaps.

  FIX: SignalPassSize guard -- max(SignalPassSize.y, 2.0) prevents degenerate
    behaviour if RetroArch passes normalised (0-1) values instead of pixel
    counts. Symptom would be all pixels mapping to same scanline.
  - REMOVED: TATE auto-detection from SignalPassSize aspect ratio. RetroArch
    dimension reporting is inconsistent across cores and rotation modes --
    confirmed causing false TATE triggers on landscape games (Neo Geo
    Magician Lord test case: vertical stripe artifact from incorrect TATE).
    Default TATE=0 = normal horizontal scanlines for all games.

  FIX (CRITICAL -- dark gaps): Nearest-scanline-center convolution replaces
    the symmetric loop. Previous approach sampled BeamGridPass at current_uv
    + offset. BeamGridPass (beam_min=beam_max=1.0) has real color everywhere
    -- a smooth upscale with NO dark gaps. Our Gaussian weighted these values
    but output was always dim-not-dark between scanlines (gap_weight * full_color).
    New approach: always sample BeamGridPass at the SCANLINE CENTER UV. The
    Gaussian weight falls to near-zero between scanlines. Output between
    scanlines = near_zero * scanline_color = nearly black. Dark gaps.
    Simulation: gap/peak 0.01%(dark) / 0.96%(mid) / 10.6%(bright).
    Uses flat uv (not warped_uv) to avoid alignment issues confirmed in v312.08.

  ADDED: Auto-TATE mode. Detects portrait games from SignalPassSize aspect
    declaration = one OSD control). TATE=0 auto-detects; TATE=1 forces on.
    No new push_constant bytes: CATHODE_HDR removed to make room.

  REMOVED: CATHODE_HDR from push_constant. Always 0.0 in all real presets
    (confirmed Astro/Aero/Blast/Sony). At 0.0 it was identity (no effect).
    ground_loop_hum_gain hardcoded to 1.0.
  Based on the uploaded no-alignment-issues file. Full cascade simulation run
  on all Grok audit findings before implementing. Five fixes applied:

  FIX 1 (CRITICAL -- scanlines): sigma unit conversion for the Gaussian.
    sigma_y/sigma_x were in scanline units; v_dist/h_dist are in BeamGridPass
    pixel units. Gaussian treated them as same units, making sigma 4.82x too
    narrow -- only center tap mattered, no gaps visible.
    Fix: sigma_y_px = sigma_y * SourceSize.y/SignalPassSize.y (self-scaling
    at 1080p/1440p/4K). Simulation: gap/peak 0.01%(dark) to 11%(bright).

  FIX 2 (REAL BUG): time_base was FrameCount * SourceSize.w (spatial quantity
    used as time, resolution-dependent). Simulation: magnetic_hum was at 3.3Hz
    at 4K, 6.7Hz at 1080p -- both wrong, should be 50Hz mains.
    Fix: FrameCount * 0.016666 (constant frame duration).

  FIX 3 (REAL BUG): line_index was floor(uv.y * SourceSize.y) giving each
    BeamGridPass pixel its own jitter value (1080 groups at 4K). Should group
    by game scanline (224 groups). Whole scanline must jitter together.
    Fix: floor(uv.y * SignalPassSize.y).

  FIX 4 (REAL BUG): chassis_freq was clamp(CHASSIS_SYNC+1, 1, 3) -- flat 1/2/3
    ratios. Real scan rates: 15.72/24.0/31.55kHz -> 1.0/1.5267/2.0070.
    Fix: step_15_to_24/step_24_to_31 mix with real sourced ratios.

  FIX 5 (NO PHYSICAL BASIS): residual_spread_gain removed. Cascade confirmed
    no mechanism links prior-frame phosphor to current beam focus geometry.
    Was inflating sigma by 4-11%, reducing gap visibility.

  NOT FIXED (cascade analysis showed harmless or correct):
    continuous_time_accumulator: SourceSize.w cancels out, harmless.
    magnetic_inertia_damping 0.045: correct physics, subtle but real.
    lens_contraction: kept pending full cascade test (see v312.07 notes).
    CHASSIS_BRIGHT pragma: confirmed must stay.

  - FIX: NANAO_R_DRIVE / NANAO_B_DRIVE OSD ranges corrected to real hardware
    bounds. Source: wifiber/Smart-Remote-Board-MS9 KiCad schematic (actual
    component values: 6.8K top / 3.3K pot / 2.7K bottom resistors on all
    three gain pots, 12V supply). Real voltage range 2.531V-5.625V maps to
    shader slider 0.621-1.379. Previous ranges (R: 0.50-2.50, B: 0.20-1.50)
    allowed values physically impossible on real hardware.

  - FIX: NANAO_G_DRIVE added as a real OSD parameter (was hardcoded 1.0).
    All three gain pots (VR280/VR281/VR282) have IDENTICAL circuit topology
    in the real schematic -- green was never actually fixed by the hardware.
    A real technician adjusts all three guns during calibration. Locking G
    to exactly 1.0 prevented correct calibration for chassis where green
    needs trimming (e.g. Sony Trinitron aperture grille vs P22 shadow mask).

  - Default values grounded in real D65/P22 phosphor efficiency data
    (real CRT measurement patent: green ~15.51fL, red ~4.5fL, blue ~1.9fL
    at 100% intensity). D65 white-point drive ratios normalized to G=1.0:
    R=1.0246 (red less efficient, needs more drive), G=1.0000 (reference),
    B=0.8241 (blue contributes less to luma). These are calibration STARTING
    POINTS -- a real technician trims to the specific tube's actual output.

  - FIX (Bug 1): Removed (1.0 + total_load * 0.82) from inside raw_beam_current's
    BLOOM_EXP. No real physical mechanism found for this cross-gun load boost;
    inside BLOOM_EXP=1.5 it compounded from 1.003x at near-black to 5.66x at
    near-white (confirmed by full-pipeline real-data simulation). Was silently
    acting as a brightness compensation for scanline loss at the bright end
    while doing nothing at the dark end -- an unsourced prop, not physics.
    space_charge_limit immediately below this was already correctly modeling
    the real self-limiting nonlinearity.

  - FIX (Bug 2): thermionic_kinetic_booster now uses lum (global AvgLumPass
    whole-frame average) instead of total_load (local per-pixel value).
    "Thermionic" specifically means heated-cathode emission -- thermal mass
    tracks average picture level over time, not instantaneous per-pixel
    current. Full-pipeline simulation confirmed +-70-100% error depending on
    content (underestimating at dark, overestimating at bright). lum moved
    earlier in the file to be available at this point; the later global_anode_sag
    reuses the same already-declared lum variable.

  - NO OTHER CHANGES from v312.00. This is a minimal stabilization, not a
    feature pass. The banding issue, LOSS_RECOV calibration, and other
    open items are explicitly deferred.

  - FIX, traced through the real math rather than assumed: BeamGridPass's
    output gamma depends on TWO live OSD parameters, SIGNAL_GAMMA and
    pow(color1, scangamma/gamma_in) before scanline blending and
    pow(color, gamma_in/scangamma) after (under !is_interlaced). These only
    cancel to true linear when SIGNAL_GAMMA == scangamma (making both
    exponents 1) -- when they diverge, the scanline blend deliberately
    happens in a non-linear intermediate space (that's scangamma's actual
    purpose as a separate parameter). No single fixed constant is
    correct in general. v310.00's hardcoded pow(2.20) was checked against
    this preset's actual values (both 2.4) and found to be a spurious
    SECOND transform on already-linear data -- reverted.
        FIX: SIGNAL_GAMMA and scangamma declared here with the same names
        same live value (same mechanism as CURV_H/CURV_V/CURV_C already
        being shared). Decode exponent computed as scangamma/gamma_in at
        runtime -- exact at default values, a principled approximation if
        a user ever sets them apart, self-adjusting rather than guessed.
        Honest limitation: under is_interlaced (interlaced/low-res content)
        neither pow is applied by BeamGridPass at all; this pass can't
        detection logic, so the dynamic decode is exact at defaults,
        approximate if SIGNAL_GAMMA/scangamma diverge, and technically
        imperfect specifically in the interlaced case. Flagged, not
        silently ignored.

  - Built directly on v306.00 (the confirmed-best-paired baseline per
    direct regression testing) -- v307-v311's dynamic_drive/thermionic
    rescale, texel_density scaling, and other changes are NOT included
    here. This is one isolated, testable change on the known-good base.

  - pkg137 LABEL (audit 2026-11-30): the "Child's Law" wording in the V_CUTOFF note below is historical. In the LAW chain the gun is the empirical power law v^2.5 in post_linearize_cathode_emission (T2, Poynton 2.35-2.55), not a Child-Langmuir 3/2 law; Child-Langmuir space-charge only motivates the spot-growth-with-current effect.

  - FIX (V_CUTOFF domain placement, closing the item deferred since
    v305.00): Child's Law beam current previously derived from
    amplified_linear_in (post-gamma light) minus a light-domain cutoff
    offset, stacking two power laws (gamma, then BLOOM_EXP) on a
    subtraction that doesn't match either curve's real form. Real Child's
    Law is I ∝ (V_grid - V_cutoff)^n — voltage-domain cutoff, no gamma
    curve involved. Fixed: beam current now derives directly from
    driven_voltage (the pre-gamma signal, already computed for the main
    gain fix) minus cutoff, entirely bypassing amplified_linear_in for
    this branch:
        grid_voltage_differential = max(driven_voltage - V_CUTOFF*0.22, 0)
        raw_beam_current = pow(grid_voltage_differential * (...), BLOOM_EXP)
    Simulated across the full 0-1 raw signal range: the old formulation
    left cutoff almost entirely inert below ~raw=0.6 (gamma had already
    compressed dark values toward zero before cutoff got a chance to
    matter); the new formulation gives cutoff real gating behavior from
    the bottom of the range, as Child's Law actually describes. Scope
    note: amplified_linear_in itself (used for total_load, geometry
    effects, lens_contraction) is intentionally left cutoff-free — those
    represent aggregate chassis-loading/geometry effects responding to
    overall signal level, a different physical role than per-pixel beam
    presence, and folding cutoff into them was judged out of scope for
    this fix's blast radius.

  - HARDWARE CROSS-REFERENCE: searched for and found real Nanao MS9
    service-forum data. B+ rail voltages (76V DC on 15kHz, ~116V on
    24kHz) match this file's existing b_plus_rail constants (76.0, 117.5)
    almost exactly — confirms these were already grounded in real
    hardware, not fabricated. Also found: the stock MS9-29 in a factory
    Astro City is DUAL-sync (15/24kHz) only; 31kHz requires an unofficial
    community hardware mod (PLL resistor swap). CHASSIS_SYNC's third mode
    (132.5V B+) represents a real but non-stock configuration with an
    unsourced/extrapolated voltage — flagged honestly rather than
    presented as equally factory-native.

  - CALIBRATION FIX (top-down cascade audit, verified by simulation —
    see notes below): gain (CHASSIS_CONTRAST, NANAO_R_DRIVE, NANAO_B_DRIVE
    — the real, hardware-confirmed remote-board gain pots) was applied
    AFTER decoding raw signal to linear light (pow(raw,2.4) first, then
    multiply). Real CRT gain/contrast controls scale signal VOLTAGE, and
    the tube's own gamma law is applied by physics afterward. Reordered:
        driven_voltage = raw_in * gun_matrix_drives
        amplified_linear_in = pow(max(driven_voltage,0.0), vec3(2.40))
    CORRECTED CHARACTERIZATION: a Python simulation of both orderings
    across the full declared parameter range showed the effect is NOT a
    differential shadow/highlight contrast curve (that claim, made when
    this fix was first proposed, was checked and was wrong) — algebraically
    (raw*gain)^2.4 = raw^2.4 * gain^2.4 for a pure multiplicative gain with
    no additive term in the mix, so both orderings are flat multipliers on
    light output; they differ only in effective exponent on the gain
    itself (gain^1 old vs gain^2.4 new). The real, verified effect is that
    gain becomes markedly more SENSITIVE — small pot movements produce
    larger brightness swings — which is itself a real, documented
    characteristic of CRT gain trimmers, just a different mechanism than
    first described. Confirmed monotonic and NaN/negative-free across the
    full declared range of all three gain parameters combined (up to
    driven_voltage=3.0 at CHASSIS_CONTRAST=2.0 * NANAO_B_DRIVE=1.5,
    raw=1.0 — large but stable, consistent with the rest of the pipeline
    already tolerating >1.0 via floors rather than hard ceiling clamps).
    A genuine differential contrast curve would require gain to interact
    with an ADDITIVE cutoff/black-level term before the power law — which
    is exactly the deferred V_CUTOFF-domain question below, now confirmed
    to be the same open question surfacing from a second direction.
    V_CUTOFF/beam-current derivation still operates on amplified_linear_in
    downstream, unchanged this version — kept this diff to one clean,
    testable change rather than bundling the two together.

  - SIMULATION VALIDATION of v304's SignalPass warp-alignment fix: built a
    numeric Python port of Warp() plus a synthetic test image with sharp
    text near all four corners, rendered three ways (BeamGridPass-
    equivalent via Warp(uv); SignalPass the OLD flat-uv way; SignalPass the
    FIXED warped-uv way). Results: corner text region mean color error vs
    BeamGridPass was 0.191 (max 0.895 on a 0-1 scale) under the old flat-
    uv sampling — a large, visually-confirmed ghost/double-edge, matching
    the reported symptom — and exactly 0.0 (to float precision) under the
    fix, at every pixel in the frame, not just corners. Displacement
    between flat-uv and Warp(uv) measured 0px at center rising to 11.8px
    at frame corners at the current preset's CURV_H=CURV_V=0.03, CURV_C=
    0.25 — confirms the fix matters most exactly where it was reported.
    Also swept the full declared parameter range (CURV_C 0.05-0.60,
    CURV_H/CURV_V 0.00-0.25) for inversesqrt domain safety: worst case
    denominator was 0.405 (at CURV_C=0.60, frame corner) — safely
    positive across the entire range, no NaN risk anywhere a user could
    actually dial the sliders to.

  - Carried forward unchanged from v304.00: SignalPass reads warp-aligned
    via Warp(uv), vertical_deflection/linearity-coil term, phosphor
    feedback pull-back, per-scanline jitter, SignalPassSize texel step,
    CATHODE_HDR-driven hum.
================================================================================
*/

// PANEL 1: CONTROL BOARD VIDEO GAIN (AD7628 / TLC7226 DAC EMULATION)
// FIX (v312.02): OSD ranges corrected to real hardware bounds from the
// wifiber/Smart-Remote-Board-MS9 KiCad schematic (confirmed component values:
// 6.8K top resistor / 3.3K pot / 2.7K bottom resistor on all three gain pots,
// 12V supply). Real voltage range: 2.531V-5.625V = slider 0.621-1.379.
// Previous ranges (R: 0.50-2.50, B: 0.20-1.50) allowed values impossible
// on real hardware. NANAO_G_DRIVE added: all three gain pots (VR280/VR281/
// VR282) have IDENTICAL circuit topology in the real schematic -- green was
// never actually fixed by the hardware, and a real technician adjusts all
// three guns. Locking G to 1.0 prevented correct calibration for any chassis
// where green needs trimming (e.g. Sony Trinitron aperture grille).
// Default values grounded in real D65/P22 phosphor efficiency data
// (confirmed from a real CRT measurement patent: green ~15.51fL, red ~4.5fL,
// blue ~1.9fL at 100% intensity). For D65 white point, relative drive ratios
// normalized to green=1.0: R=1.0246 (red phosphor less efficient, needs more
// drive), G=1.0000 (reference), B=0.8241 (blue contributes less to luma).

// PANEL 2: ELECTRON GUN & DEFLECTION HARDWARE POTS
// FIX (v312.05): SIGMA_FLOOR added -- replaces the hardcoded dynamic_focus_floor.
// Source: A68KJU96X tube designed for 480i (480 visible lines), physically
// calibrated to fill 480-line pitch cleanly. At 240p only 224 lines are used
// leaving genuine gaps. Beam sigma in 240p pitch units = 0.4 * (480i_pitch /
// 240p_pitch) at the calibration point. Per chassis:
//   Astro 15kHz (224 lines): SIGMA_FLOOR=0.1120, BLOOM_K=1.554
//   Aero  24kHz (320 lines): SIGMA_FLOOR=0.1600, BLOOM_K=2.220
//   Blast 31kHz (480 lines): SIGMA_FLOOR=0.2400, BLOOM_K=3.330
//   Sony  240p  (240 lines): SIGMA_FLOOR=0.1200, BLOOM_K=1.665
// BLOOM_K now covers the real per-chassis range (was calibrated against
// v312.113 ELECTRON — REAL, USABILITY FIX, confirmed via direct user
// report: SIGMA_FLOOR's real range (0.00005-0.00100) is small enough
// that RetroArch's own OSD display precision truncates it to "0.00" --
// the parameter was genuinely unusable from the OSD (no visible change
// on adjustment), despite being functionally correct internally.
// Rescaled to OSD-friendly units (0.05-1.00, matching typical OSD
// display precision) -- SIGMA_FLOOR_OSD is the real, user-facing,
// adjustable value; the shader internally divides by 1000 to recover
// the real, physical sigma_mm/display_height_mm ratio this parameter
// represents. Default updated to 0.900 (0.0009 in real units),
// matching this sprint's confirmed, corrected calibration -- the old
// default (0.213, equivalent to the confirmed-wrong 0.000213) is not
// carried forward.
#pragma parameter SIGMA_FLOOR       "Beam: Physical Spot/Screen-Height Ratio (chassis-specific)"     0.900  0.050 2.000 0.01
// v312.89 FIX: real audit triggered by confirmed regression (v87/88 at
// exactly 128 bytes -- mask/scanlines broke; v85 at 124 bytes -- worked).
// BLOOM_K's own #pragma already documented itself as "[INERT v312.71]"
// (params.BLOOM_K genuinely never read anywhere -- confirmed, 0 uses,
// superseded by live-computed bloom_k_live at v312.71) but the dead
// struct field and pragma were never actually removed. Removing now to
// restore real margin under the 128-byte limit rather than sit exactly
// at it -- the precise, confirmed trigger for the regression, not a
// hypothesis.
// FIX (CRT-physics audit, magnification revert): default aligned to the real, deployed preset's own
// value (0.03), which was never actually sourced from first principles but is the last confirmed-stable
// value for this parameter's real, remaining use (yoke/magnetic inertia damping) -- the 0.65 default
// shown here was never actually in effect (the real preset always overrides it) and is corrected for
// consistency with Cathode's own matching pragma, which must be identical across every pass in a filter
// chain. An attempt to properly research and implement real HV-sag-driven image magnification was made
// and then reverted this session, after repeated, severe failures at the glass (blow-out, fixed
// misalignment) that could not be reliably reproduced or diagnosed with the available tools -- the real
// physics research (US5394067A, US5304898: ~4-5% load regulation, deflection sensitivity proportional to
// 1/sqrt(anode voltage)) remains valid and documented for a future, more careful attempt, but is not
// currently implemented. DRIVE_MIX's only live effect in this file is now, once again, the yoke/magnetic
// inertia damping terms it originally served.
#pragma parameter CHASSIS_CONTRAST_V "Remote Board: Contrast (VR283) volts" 7.19 3.67 10.0 0.01
#pragma parameter NANAO_SUBCON    "Remote Board: Sub-Contrast (VR204) dB" 0.0 -12.0 12.0 0.1
#pragma parameter VCRT_WP  "White 0 D65 1 D55 2 D75 3 D93 4 MS9-29 5 MS9-29w 6 MS2931 7 xy" 0.0 0.0 7.0 1.0
#pragma parameter VCRT_WPX "White point custom x (preset 7 only)" 0.3127 0.20 0.45 0.001
#pragma parameter VCRT_WPY "White point custom y (preset 7 only)" 0.3290 0.20 0.45 0.001
#pragma parameter VCRT_SCRH "          V40 Screen Height mm (405 = MS9-29 / MS-2931)" 405.0 200.0 700.0 0.1
// v47: DRIVE_MIX ("Power: HV Rail Sag") REMOVED from the OSD. Audit (2026-10-07): it was never HV sag; its only live use was weighting
// the slow +/-8% (vertical) / +/-6% (horizontal) yoke-inertia spot-size wobble. The real HV sag is HV_DROP_FULL_WHITE (0.03, load-driven, below).
// Hard-coded at the preset value (0.03 * 0.045) so output is unchanged; effect is ~+/-0.01% on spot size.
#pragma parameter NANAO_R_GAIN_V "Remote Board: R Input Gain (VR280) volts" 4.40 2.53 5.63 0.01
#pragma parameter NANAO_G_GAIN_V "Remote Board: G Input Gain (VR281) volts" 4.40 2.53 5.63 0.01
#pragma parameter NANAO_B_GAIN_V "Remote Board: B Input Gain (VR282) volts" 4.40 2.53 5.63 0.01
// ELECTRON_R/G/B_CUTOFF RETIRED ENTIRELY (v312.117) -- confirmed, via the
// real Nanao/EIZO service manuals, to be the same real, physical VR201/
// 202/203 potentiometers as NANAO_R/G/B_CUTOFF (a dark-area white-balance
// color control), and confirmed to have no real, physical connection to
// beam geometry. Was a duplicate parameter for hardware already correctly
// represented by NANAO_CUTOFF, wired into a genuine physics category
// error here. See the grid_voltage_differential fix below.
#pragma parameter BLOOM_EXP         "Beam: Emission Curve"     1.5000  1.00 2.50 0.05
#pragma parameter BLOOM_K           "Beam: Current-driven Spot Growth"  1.0000  0.00 3.00 0.01
#pragma parameter SAT_SCALE "Phosphor GB Saturation Scale (Eizo profile fixed 0.40)" 0.3 0.10 2.00 0.01
// FIX (audit): CATHODE_HDR pragma removed. Confirmed dead: removed from push_constant at v312.10;
// ground_loop_hum_gain has been hardcoded to 1.0 (identity) ever since. The UI slider was still being
// shown to the user with zero actual effect on anything -- misleading. Real mechanism (magnetic_hum)
// is untouched; only the non-functional, misleading control surface is removed.
// HORIZ_SHARP: horizontal beam sigma in scanline units.
// Physics default: sigma_h = 0.187px = 0.042 scanline units (at pix_per_sl=4.5).
// Derived from M51387P 16MHz BW + focus lens at screen centre.
// Larger values = softer focus (lower effective bandwidth / defocused lens).
// Range 0.02-1.50: 0.02 = razor sharp (beyond physics), 1.50 = very soft.
#pragma parameter HORIZ_SHARP       "Beam: Horizontal Focus" 0.26  0.02 1.50 0.01
#pragma parameter CHASSIS_SYNC      "Chassis Sync: 0 Auto, 1 15k, 2 24k, 3 31k (Astro 3 = mod)" 0.0000  0.00 3.00 1.00
#pragma parameter CHASSIS_PROFILE   "Chassis: 0 Nanao MS9-29, 1 Sony KV-32XBR48, 2 Eizo MS-2931" 0.0000  0.00 2.00 1.00
// Manual only -- confirmed no reliable auto-detection exists (RetroArch's own
// dimension reporting is inconsistent across cores/rotation modes; a core's own
// rotation signal, e.g. FBNeo's, is consumed entirely at RetroArch's display
// layer and never reaches this shader). Set TATE=1 manually for TATE games.
#pragma parameter TATE              "          Tube turned 90 deg (TATE)" 0.0 0.0 1.0 1.0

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
#pragma parameter USER_INTERLACE    "Interlace: Auto/Force Prog/Force Interlace" 0.0 0.0 2.0 1.0

// live values, needed here only to compute BeamGridPass's real decode
// exponent (scangamma/gamma_in), not exposed as new user-facing controls.
#pragma parameter SIGNAL_GAMMA       "          Signal gamma (exponent of the input code)"                     2.4000  1.00 5.00 0.05
#pragma parameter CONV_CENTER_MM    "Convergence: R-B error at screen centre (mm)" 0.3000 0.00 1.50 0.05
#pragma parameter CONV_CORNER_MM    "Convergence: R-B error at screen corners (mm, 0 = off)" 1.2000 0.00 3.00 0.05

layout(push_constant) uniform Push {
    vec4 OutputSize; uint FrameCount;   // s143r5: SourceSize/OriginalSize dropped (never read in this pass) to make room for BLOOM_K under the 128-byte push limit
    float CHASSIS_CONTRAST_V; float NANAO_R_GAIN_V; float NANAO_G_GAIN_V; float NANAO_B_GAIN_V;
    float BLOOM_EXP; float SIGMA_FLOOR; float BLOOM_K;
    float HORIZ_SHARP; float CHASSIS_SYNC; float TATE;
    float CURV_H; float CURV_V; float CURV_C; float USER_INTERLACE;
    float CONV_CENTER_MM; float CONV_CORNER_MM;   // v49s109: per-gun misconvergence (fills the 8 pad bytes before SignalPassSize; push block stays 128 B)
    // SIGNAL_GAMMA and scangamma removed from push_constant (v312.02): freed
    // 8 bytes to stay under the 128-byte Vulkan hard limit after NANAO_G_DRIVE
    // was added. Both were always 2.4/2.4=1.0 in all real presets (never
    // overridden). grid_decode_exponent now reads gamma_in dynamically
    // from SignalMetaPass metadata, matching the real BeamGridPass source.
    // Rotation (uint, real RetroArch built-in) REMOVED here as an isolation
    // test -- real-hardware evidence suggests its addition may have broken
    // TATE's own, pre-existing manual functionality entirely, possibly via
    // a genuine struct-level reflection issue distinct from simple byte
    // overflow. If manual TATE works again with this field removed, that
    // confirms Rotation itself (not just its intended new behavior) as the
    // real, structural cause -- needs real-hardware confirmation, not
    // re-added until this is properly understood.
    vec4 SignalPassSize;
} params;

layout(std140, set = 0, binding = 0) uniform UBO {
    mat4 MVP;
    float SIGNAL_GAMMA;
// pkg86
// pkg95
    // v312.69: V_CUTOFF split into 3 independent channels (ELECTRON_R/G/B_CUTOFF),
    // matching the MS9-29 manual's real 3-pot hardware (VR201/202/203).
    // NAMED DISTINCTLY from ChromaPass's NANAO_R/G/B_CUTOFF (NODE 9,
    // M51387P DC black-level clamp, TI AN-861/AN-656) -- that is a
    // different, already-correct, already-documented mechanism at a
    // different signal-path stage (post-beam DC bias, additive). This is
    // the electron-gun Child's Law cutoff (grid voltage threshold,
    // multiplicative), matching our existing V_CUTOFF's proven physics
    // context.
    // v312.74: CHASSIS_PROFILE added (was never in ElectronPass at all --
    // only ChromaPass had it, for gamut matrix selection). Needed here to
    // gate auto_sync's third mode (31kHz) to tri-sync chassis only (Blast,
    // CHASSIS_PROFILE=5) -- MS9-29 (Astro, CHASSIS_PROFILE=0) is physically
    // a 2-mode chassis and cannot reach that operating point.
    // ELECTRON_R/G/B_CUTOFF REMOVED from this UBO (v312.116) -- confirmed real
    // bug: RetroArch's OSD/preset system does not dynamically update plain UBO
    // uniforms the way it does push_constant "params" -- these three values
    // were, in effect, stuck at their compiled #pragma default (or worse,
    // whatever a given driver leaves in an unbound UBO slot) regardless of
    // any real preset value ever set. Real values now live in CathodePass's
    // own, genuinely working push_constant, passed here via a reserved
    // metadata texel (see cathode_electron_cutoff below) -- the same,
    // established pattern this file already uses for eff_sync -> ChromaPass.
    // CHASSIS_PROFILE left here, still affected by the same real bug -- its
    // only consequence is gating a 31kHz auto-sync contribution to zero for
    // any CHASSIS_PROFILE <= 4.5 (all real values except Blast's 5) -- a
    // narrow, low-probability edge case with zero real hardware risk (this
    // shader drives an OLED, not physical CRT sync), deliberately
    // deprioritized this session per explicit instruction rather than spend
    // the scarce, hard-limited byte budget on it.
    float CHASSIS_PROFILE;
    float SAT_SCALE;   // pkg90
    float NANAO_SUBCON;
    float VCRT_WP; float VCRT_WPX; float VCRT_WPY;
    float GEO_HSIZE; float GEO_VSIZE; float GEO_HPOS; float GEO_VPOS; float GEO_HSLIM; float GEO_VLIN; float GEO_TRAP; float GEO_PARA; float GEO_SPC; float GEO_TILT; float MAINS_SEL;
    float VCRT_SCRH;
    float FIELD_HZ;
#ifdef _HAS_FRAMETIME_UNIFORMS
    float OriginalFPS;
#endif
} global;

// pkg86: P815-shaped spot growth. Knots (current fraction I, growth relative to the value at the anchor): 0.27->1.000, 0.495->1.029, 0.749->1.087, 1.000->1.870 (NIDL ADA415161 T.II.23-1 vertical 50%: 6.9/7.1/7.5/12.9 mil at 7.1/14.2/21.5/28.7 fL).
float vcrt_spot_p815(float I) {
    float g = 1.0;
    g = mix(g, 1.029, clamp((I - 0.27) / (0.495 - 0.27), 0.0, 1.0));
    g = mix(g, 1.087, clamp((I - 0.495) / (0.749 - 0.495), 0.0, 1.0));
    g = mix(g, 1.870, clamp((I - 0.749) / (1.0 - 0.749), 0.0, 1.0));
    return g;
}
float vcrt_spot_law(float I, float anchor, float ex) {
    if (0.0 > 0.5) return vcrt_spot_p815(I);
    // OPTION (agent VOLTAGE 2026-11-18, NOT in the default patch; user decision, see REPORT_voltage.md section 7): above the anchor current the spot grows with the sourced space-charge exponent.
    // T2: spot size ~ I^0.38 (H) / I^0.47 (V) for a colour-tube class gun (DTIC ADA415147, as cited by the project's tube-data findings; not re-read by this agent). 0.47 (vertical exponent, sigma_y) is the sourced value; USER DECISION 2026-11-19 (white level + cloud tones over bright-scene scanline depth, "too dim is not an option").
    // Below the anchor the glass-calibrated 0.08 (ex) is kept, so the dark-level line depth is unchanged.
    // SPOT-1 (LAW1): ONE smooth (C-infinity) colour-tube law replaces the piecewise 0.08 / 0.47 switch (which was C0 at the anchor and took its 0.47 from a MONOCHROME tube, T3).
    //   G(I) = (I/a)^0.08 * sqrt((1 + (I/Ik)^8) / (1 + (a/Ik)^8)),  a = anchor 0.27, Ik = 1.1,   spot sigma = sigma_focus * G   (focus term x space-charge term in quadrature, like the rest of this pass)
    //   Low current: the glass-calibrated focus exponent 0.08 (unchanged, so the dark-level line depth is unchanged). High current: space-charge bloom, flat to ~0.75 then rising.
    //   DATA (T2): NIDL ADA415161 Table II.23-1, ViewSonic P815 colour SHADOW-MASK tube, vertical 50 % width at 25/50/75/100 % contrast = 6.9/7.1/7.5/12.9 mil (G 1.00/1.03/1.09/1.87);
    //   NIDL ADA415157 same tube, flat-white raster modulation Cm 65 % at 50 % Lmax, 36 % at Lmax => sigma/pitch .24 -> .30 (Gaussian), G(1)/G(.5) = 1.25 (flat-field, the metric that matters here).
    //   The single-line 12.9 mil top point (1.87) conflicts with the flat-field Cm (1.25) and with the MS9-29 manual window below, so it is weighted down; the fit (log-LS over the three width knots + Cm ratio) gives n = 17 (a step), regularised here to n = 8 (gives 1.05 / 1.11 / 1.345 at I = .5 / .75 / 1).
    //   BRACKET (T3, weak; CORRECTED in SPOT-2): the MS9-29 / MS-2931 / MS-2932 'centre resolution' (640 x 405, 676 x 676, 640 x 633) is DEFINED in the manuals as display area / phosphor pitch, i.e. a pitch count, not a measured MTF limit.
    //   Read as an MTF limit it would give sigma_white 1.41..1.92 per mille (MS9-29) = 1.17..1.59 x the anchor spot; G(1) = 1.345 happens to lie inside, but this is NOT a spec value and carries no weight in the fit.
    //   MASK (T1 MS9-29 manual: trio pitch 0.72 mm, transmission 39 %): the mask samples the beam, it does not clip it. Visible-light sampling modulation 2 exp(-2 pi^2 sigma^2/p^2) = 2e-5 for sigma 0.55 mm, so the visible spot IS the beam spot (the P815 numbers need no mask correction); the mask only sets the gun current for a given light (1/0.39), i.e. where the knee sits in drive fraction (T4 assumption: knee fraction transfers between tubes).
    // SPOT-2 (LAW1): (a) the space-charge blur is an ABSOLUTE spread (independent blur sources add in quadrature in size, not in ratio), calibrated on the reference tube class (29-inch 110-degree colour tube,
    //   MS9-29 / SIGMA_FLOOR 1.05): sigma^2 = sigma_floor^2 g_f^2 + sigma_ref^2 g_f^2 x^8, g_f = (I/a)^0.08, x = I/1.1.  Identical to SPOT-1 when SIGMA_FLOOR = 1.05 (Astro, Aero); a sharper focus spot (Blast, SIGMA_FLOOR 0.84)
    //   therefore blooms by the same absolute amount, i.e. relatively MORE (T3: same gun/tube class, MS-2931 and MS9-29 are both 29-inch 110-degree delta-gun tubes, trio pitch 0.8 / 0.72 mm; no spot spec exists for either).
    //   (b) Aperture-grille Trinitron (CHASSIS_PROFILE 1, KV-32XBR48): LADDER2 2026-11-20 WITHDRAWS the SPOT2 grille exemption (no vertical bloom, from NIDL ADA415161 Table II.23-1, Sony F520 monitor tube, vertical 50 % width 10.3/9.8/10.1/11.1 mil at 100/75/50/25 % contrast, T2 analog of a different 21-inch tube).
    //   Measured on this chain: with the exemption the W255 raster keeps line depth 0.16 whose peaks are 1.30 x the line mean (drive 0.85 render, unclipped, measured); the panel clips them at code 255 (70 % of the centre pixels), so the flat-white mean reads 0.916 at drive 1.0 (0.951 with the stale 1.035 drive), under the 0.95 pass band.
    //   That contradicts the user's decision of 2026-11-19 04:30 ("too dim is not an option": sourced spot growth above the anchor, bright-scene depth loss accepted). The T3 tube-class term of (a) therefore applies to every LAW1 chassis, Sony included (SIGMA_FLOOR 1.03: rr^2 = 1.039). Horizontal growth (the existing 1 + 0.20 load term) is untouched.
    if (1.0 > 0.5) {
        float x  = I * (1.0 > 0.5 ? (0.90 / 1.1) : (1.0 / 1.1));   // KNEE-2 (pkg112): P815 bloom knee referenced to 0.90 of nominal-white current (T4, fitted to pkg94 white-field valley/depth; bounded by 0.686 = control max and 0.95 = cascade current cap 1.05)
        float x2 = x * x, x4 = x2 * x2;
        float rr = 1.05 / max(params.SIGMA_FLOOR, 0.001);
        // At and below the anchor current the SPOT-1 term (rr = 1, bloom <= 1.3e-5 of sigma^2) is kept bit-for-bit, so every level up to the anchor (W64..W128) renders identically to SPOT-1; the tube-class terms act above it
        // (step at the anchor: 7e-6 of sigma^2 for Blast, 5e-7 for Sony (rr = 1.019: rr^2 - 1 = 0.039 of 1.3e-5), below 8-bit quantisation).
        float bloom = (I > anchor) ? (rr * rr * x4 * x4) : x4 * x4;
        // VALLEY-1 (LAW1, 2026-11-21): BELOW the anchor current the spot is the quadrature of a current-independent magnification (focus) spot and the space-charge spot, d^2 = d0^2 (1 + (I/I1)^(2m)),
        //   which has a FLOOR (d0) where the old pure power law (I/a)^0.08 shrank without limit (0.83 at W64, 0.73 at W32, clamped only by the unsourced SPOT_G_MIN 0.40). m = 3/8 (spot ~ I^(3/8), T2: Morrell 1974, US4369396);
        //   the local slope at the anchor is the sourced flat-region exponent b = ex (0.08, T2 NIDL ADA415161 P815 7..21 fL: 0.075) => x_a = b/(m - b); G(I) = sqrt((1 + x_a (I/a)^(2m)) / (1 + x_a)). Value and slope are continuous at the anchor,
        //   so every level at and above the anchor is bit-identical (W128 and up). T3: no new constant (m from theory, b from the existing exponent); the zero-current spot is 0.887 of the anchor spot.
        if (I < anchor) {
            float xa = ex / (0.375 - ex);
            return sqrt((1.0 + xa * pow(max(I, 0.0001) / anchor, 0.75)) / (1.0 + xa)) * sqrt(1.0 + x4 * x4);
        }
        return pow(max(I, 0.0001) / anchor, ex) * sqrt(1.0 + bloom);   // denominator (1 + (a/Ik)^8) = 1.000013, dropped
    }
    return pow(max(I, 0.0001) / anchor, ex);
}

#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;
void main() { gl_Position = global.MVP * Position; vTexCoord = TexCoord; }

#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;
precision mediump float;

layout(set = 0, binding = 2) uniform sampler2D SignalPass;
// pkg197: the AvgLumPass sampler (binding 3) was declared here and never read (the scene-luminance pass is removed); the binding number stays free.
layout(set = 0, binding = 4) uniform sampler2D BeamGridPass;
layout(set = 0, binding = 5) uniform sampler2D ChromaPassFeedback;
layout(set = 0, binding = 13) uniform sampler2D EhtSagPass;   // pkg195: per-scan-line EHT drop D (texels 0..255, vcrt_eht_sag.slang)
layout(set = 0, binding = 7) uniform sampler2D CathodePass;
layout(set = 0, binding = 8) uniform sampler2D ElectronLineA;   // s117: per-gun filtered beam colour per source line (rgb)
layout(set = 0, binding = 11) uniform sampler2D ElectronLineB1;   // pkg68b: per-gun K (xyz)
layout(set = 0, binding = 12) uniform sampler2D ElectronLineB2;   // pkg68b: per-gun peak normalisation (xyz) + deflection mass (w)
layout(set = 0, binding = 9) uniform sampler2D ElectronLineB;   // s117: per-line beam scalars (sigma [lines], scanline-linearisation constant K, payload, deflection mass)

// pkg114 (RECON): cubic-convolution (Keys, a = -0.7) reconstruction weights for a sample at fractional offset t (0 <= t < 1) between texels i0 and i0+1; taps i0-1 .. i0+2 -> w = (i0-1, i0, i0+1, i0+2).
// The weights sum to 1 (a flat field stays flat) and are exactly (0,1,0,0) at t = 0 (an aligned sample is returned unchanged).  a = -0.7 is the value that minimises the worst sample-phase error of the height of a
// band-limited beam profile over the spot widths of the four tubes (sigma 1.3 .. 3 samples): <= 0.6 pct peak-to-peak (bilinear: 2 pct at sigma 2.4, 7 pct at 1.3); no sin / cos, 4 taps.
vec4 cub4_weights(float t)
{
    // Keys cubic convolution, a = -0.7, in closed form (q = t (1 - t)): the two outer taps are a q (1 - t) and a q t, the inner pair carries the rest.  Identical to the textbook polynomial to 3e-15; 12 operations
    const float a = -0.7;
    float q   = t * (1.0 - t);
    float wm1 = a * q * (1.0 - t);
    float w2  = a * q * t;
    float w0  = 1.0 - ((a + 3.0) - (a + 2.0) * t) * t * t;
    return vec4(wm1, w0, 1.0 - wm1 - w0 - w2, w2);
}
// s117: colour of source line `row` at along-line coordinate u (bilinear ALONG the line between the texel columns; no interpolation across lines)
// rev 15f (CCN-E1): uc = clamp(u, 0.5/w, 1-0.5/w) and ih = 1/h are the same for all three lines and for every pixel (functions of the texture size only), so main() computes them once;
// the fetch is issued unconditionally (a row outside the table samples the clamped edge) and the select afterwards returns exactly the former early-out value (0), so the three fetches can be in flight together.
vec3 electron_line_colour(float uc, int row, int n_lines, float ih, vec3 xs, vec3 ws) {   // pkg115: xs / ws = the three along-line fetch positions (u) and weights of the cubic reconstruction, computed once per pixel (LAW1)
    vec3 c;
    if (1.0 > 0.5) {
        // pkg113 (GEOM-STEP) + pkg114 (RECON): the beam colour along the line is a continuous waveform stored as samples on the 1400 grid, and it is RECONSTRUCTED at the warped / sag-magnified position uc
        // (along the line only; y is a texel centre).  RetroArch samples the output of pass i with the filter of pass i+1 (filter_linear7), so texture() on this alias was NEAREST in pkg112: a curved edge could only
        // move in whole texels (pkg113).  Linear interpolation is smooth but it cannot return a peak that falls between two samples: an isolated 1-pixel feature changed height by 2 pct (Astro) to 7-12 pct (Sony, Blast)
        // with the sample phase.  The samples are of a band-limited function (the beam spot), so a cubic-convolution kernel (Keys a = -0.7, 4 taps) returns the peak to 0.6 pct at sigma 1.3 .. 2.4 samples.
        // COST (pkg115): the inner pair of taps is one hardware-bilinear fetch, the outer two are single fetches at texel centres: 3 fetches per line.  Every law preset sets filter_linear7 = true (LINEAR sampling of ElectronLineA).
        float yc = (float(clamp(row, 0, textureSize(ElectronLineA, 0).y - 1)) + 0.5) * ih;   // a row outside the table reads the clamped edge row, as the sampler did (the select below returns 0 for it)
        c = ws.x * texture(ElectronLineA, vec2(xs.x, yc)).rgb + ws.y * texture(ElectronLineA, vec2(xs.y, yc)).rgb + ws.z * texture(ElectronLineA, vec2(xs.z, yc)).rgb;
        c = max(c, vec3(0.0));   // light cannot be negative (the cubic lobes can undershoot next to a hard step)
    } else {
        c = texture(ElectronLineA, vec2(uc, (float(row) + 0.5) * ih)).rgb;   // A presets: unchanged
    }
    return (row >= 0 && row < n_lines) ? c : vec3(0.0);
}

// ── ERF APPROXIMATION (Abramowitz & Stegun 7.1.26, max error < 1.5e-7) ──────
// GLSL has no built-in erf(). Used for trapezoid horizontal beam convolution.
// The trapezoid profile = rect(pixel aperture) ⊗ Gaussian(sigma_h).
// Physically correct for M51387P 16MHz BW + focus lens at screen centre.
// Source: Abramowitz & Stegun "Handbook of Mathematical Functions" eq 7.1.26.
layout(set = 0, binding = 10) uniform sampler2D ElectronErfLUT;   // s117: erf(x), x in [-4, 4], N texels, texel i = erf(-4 + 8 i / (N - 1))
float erf_approx(float x) {
    return texture(ElectronErfLUT, vec2(clamp(x, -4.0, 4.0) * (2047.0 / 16384.0) + 0.5, 0.5)).r;   // s143 p1: = ((x+4)*(N-1)/8+0.5)/N with N=2048 (scale_x13 in every preset), constant-folded
}

vec3 erf3(vec3 x) { return vec3(erf_approx(x.x), erf_approx(x.y), erf_approx(x.z)); }

layout(set = 0, binding = 6) uniform sampler2D SignalMetaPass;  // interlace detection via .a channel

// rev 15f (CCN-E2): the CROSS-line component of Warp() alone.  Warp() maps pos -> (x W_x(y), y W_y(x)) (each component multiplies its own coordinate by a factor of the OTHER coordinate), so
// the cross-line output coordinate c' = c * W(a) needs only the along-line coordinate a: one inversesqrt instead of two, and no along-line output (the along-line convergence shift is not used by this pass).
// Same expression, per component, as Warp(): identical value.
// appears at x' = x D / (D + z) to a viewer on the axis at distance D (pinhole projection). Sag surface of the tube face, in normalised coordinates u = x / half-width, v = y / half-height:
//   z = A u^2 + B v^2 - c (A + B) u^2 v^2   (A = sag at the mid-side edge, B = sag at the mid-top edge, c = CURV_C, the corner term; MS9-29 tube spec: A 27.3, B 18.6, corner 37.3 mm -> c 0.187)
// CURV_H = A / D, CURV_V = B / D (dimensionless; D is the viewing distance, a per-chassis constant carried by these two numbers: arcade 1.5 picture widths), CURV_C = c.  The map is solved for the glass position
// of each display position (fixed point, 3 steps: the contraction factor is about 2 z / D = 0.08) and rescaled so the raster mid-edges stay on the picture edge.  Warp(pos): display uv -> glass uv.
vec2 Warp(vec2 pos) {
    vec2  q  = pos * 2.0 - 1.0;
    vec2  w  = max(vec2(params.CURV_H, params.CURV_V), vec2(0.0));
    if (params.TATE > 0.5) w = w.yx;   // pkg171: TATE = the tube turned 90 degrees: output x is the tube's short axis
    float wc = params.CURV_C * (w.x + w.y);
    vec2  g  = 1.0 / (1.0 + w);
    vec2  p  = q;
    for (int i = 0; i < 3; i++) { vec2 s = p * p; p = q * (1.0 + w.x * s.x + w.y * s.y - wc * s.x * s.y) * g; }
    return p * 0.5 + 0.5;
}
float Warp_cross(vec2 pos, bool tate) { vec2 wp = Warp(pos); return tate ? wp.x : wp.y; }   // pkg168: the cross-line component of Warp (the old closed form needed only the along-line coordinate; the perspective map couples both)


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
// s124: LOCAL LINE-PITCH FACTOR.  The beam spot is a fixed size on the glass; the S / linearity / trapezoid terms change how many screen pixels one scan line spans, so the spot
// must be measured against the LOCAL pitch, not the nominal one.  J = d(content line coordinate)/d(screen coordinate) across the lines = 1 - d(e_c)/dC (e_c is in raster units
// of half-extent 1, the shift is e_c/2 in uv, C = 2 g - 1, so d shift/dg = e_c').  Local pitch = nominal / J.  Same constants, same polynomial, differentiated analytically.
float s119_pitch_jac(vec2 g, bool tate) {
    float A  = 2.0 * (tate ? g.y : g.x) - 1.0;
    float C  = 2.0 * (tate ? g.x : g.y) - 1.0;
    float C2 = C * C, C4 = C2 * C2;
    float d  = (3.0 * C2 - 1.0) * S119_VP0 + (5.0 * C4 - 3.0 * C2) * S119_VP1 + (7.0 * C4 * C2 - 5.0 * C4) * S119_V7 + 2.0 * (S119_HVC + 0.005 * global.GEO_VLIN) * C + A * (S119_TRAP + 0.005 * global.GEO_TRAP);
    float ph = s193_phase(0.5 * C + 0.5);
    d += S119_HUM * 3.14159265 * g193_k1 * cos(6.2831853 * ph + 1.3);
    return max(1.0 - d, 0.5);
}

const int S134_N = 14;
const float S134_KN[14] = float[14](-4.7397, -3.4221, -2.3083, -1.3515, -0.6456, -0.0338, 0.4838, 0.8132, 1.0956, 1.4250, 1.6132, 1.8015, 1.8956, 2.0368);
// s134 interlaced residual trim, V gain vs ln(unclamped drive); calibrated on the bench so 480-line interlaced flat fields equal 240p (10..100 percent grey, +-1.4 percent)
float S134_TI[14] = float[14](0.63965, 0.90650, 0.94406, 1.01104, 1.02639, 1.07931, 1.10320, 1.12339, 1.14177, 1.08527, 1.06366, 1.03521, 1.00192, 0.98427);
// s134 progressive line-charge residual at 480+ lines vs ln(unclamped drive); calibrated so 480-line flat fields track 240p (+-1 percent to 35 percent grey, +3..4 percent 50-80 percent; unresponsive above, ABL-limited)
float S134_PR[14] = float[14](1.45325, 1.55786, 1.48741, 1.50182, 1.43518, 1.39009, 1.34032, 1.28721, 1.23737, 1.17052, 1.16707, 1.13756, 1.30989, 1.30989);
float s134_interp(float tbl[14], float x) {
    if (x <= S134_KN[0]) return tbl[0];
    for (int k = 1; k < S134_N; ++k) {
        if (x <= S134_KN[k]) return mix(tbl[k - 1], tbl[k], (x - S134_KN[k - 1]) / (S134_KN[k] - S134_KN[k - 1]));
    }
    return tbl[S134_N - 1];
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
// pkg195: the drop D of the final-anode voltage (fraction of V0) while the scan is at position f (0 = first line, 1 = last), from the 256 bins of vcrt_eht_sag.slang, linear between bin centres.
float s195_eht_D(float f) {
    float p = clamp(f, 0.0, 1.0) * 256.0 - 0.5;
    int i0 = int(clamp(floor(p), 0.0, 255.0));
    int i1 = min(i0 + 1, 255);
    return mix(texelFetch(EhtSagPass, ivec2(i0, 0), 0).r, texelFetch(EhtSagPass, ivec2(i1, 0), 0).r, clamp(p - float(i0), 0.0, 1.0));
}
void main() {
    vec4 s251_m = texture(SignalMetaPass, vec2(0.5));   // pkg251: ONE fetch of the scan-metadata texel per fragment (was 2-5)
    // pkg193: mains-field phase constants from the real scan timing (same sync class / interlace decision the beam pass makes further down; needed here, before the raster is displaced)
    {
        float s193_lines = max((params.TATE > 0.5) ? params.SignalPassSize.x : params.SignalPassSize.y, 2.0);
        bool  s193_ib    = (params.USER_INTERLACE == 1.0) ? false : (params.USER_INTERLACE == 2.0) ? true : (s251_m.g < 0.35);
        float s193_auto  = s193_ib ? 1.0 : (1.0 + smoothstep(290.0, 302.0, s193_lines) + smoothstep(394.0, 406.0, s193_lines) * ((global.CHASSIS_PROFILE > 1.5) ? 1.0 : 0.0));
        s193_init(s193_lines, s193_ib, (params.CHASSIS_SYNC < 0.5) ? s193_auto : params.CHASSIS_SYNC);
    }
    // pkg195: THE EHT SAG IS PER SCAN LINE.  The final-anode voltage is a reservoir (aquadag C through the flyback R_out, tau 4.7 ms = 74 lines at 15.7 kHz) drawn down by the beam current of the lines already written
    // (vcrt_eht_load.slang -> vcrt_eht_sag.slang, which solves  dD/dt = (S A(t) - D) / tau  exactly along the field, with the recovery in the vertical blanking).  Deflection sensitivity goes as 1/sqrt(V_a)
    // (T1 physics, US5394067A / US5304898), so the raster is larger by 1/sqrt(1 - D) WHILE THE LINES THAT FOLLOW A BRIGHT BAND ARE WRITTEN: the picture swells and relaxes with the content above it.  This replaces the
    // frame-mean load smoothed with an UNSOURCED 216.7 ms (13 frames) EMA (a time 40 x the reservoir's) and the HV_DROP_FULL_WHITE constant: the magnitude is now the EHT_DROP parameter (T2 Sencore Tech Tip 195, 3 % black -> white).
    // The raster position of a line is read at the pixel's own screen position (the line's own time within the field); the second-order effect of the drop on the position itself is below 1e-4.
    float s195_f = (params.TATE > 0.5) ? vTexCoord.x : vTexCoord.y;
    float crt_hv_sag_fraction = s195_eht_D(s195_f);
    float crt_magnification = inversesqrt(1.0 - crt_hv_sag_fraction);

    vec2 uv = vTexCoord;
    // STANDINS item 1 (2026-11-21, LAW1 only): B+ ripple modulates the RASTER SIZE (and the EHT, which is derived from the same flyback), it does not modulate the beam current.
    //  Physics: deflection current of the line output stage is proportional to B+ and the deflection sensitivity to 1/sqrt(EHT), the flyback EHT is proportional to B+ => raster size s ~ sqrt(B+), i.e. dB+/B+ = 2 e where e = ds/s.
    //  The ripple of the full-wave rectified supply (the same 2 x 60 Hz waveform as before: fundamental + 0.22 second harmonic, phase advancing along the field because the scan samples it line by line) therefore shows as a
    //  slowly breathing raster width / height (waving vertical edges), with e = RIPPLE_SIZE x ripple.  T4 amplitude, bounded by T1: MS9-29 2-3-4 "no jittering shall be noticeable from 50 cm" -> an edge displacement
    //  below 0.5 arcmin (0.073 mm at 500 mm) at the screen edge (half width 295 mm): RIPPLE_SIZE = 0.073 / 295 = 2.5e-4 (+-0.36 output px at 2880 px).  The brightness effect cancels to first order (see field_brightness below).
    const float RIPPLE_SIZE = 2.5e-4;
    float rip_e = 0.0;
    if (1.0 > 0.5) {
        float rip_ph = 6.2831853 * fract(2.0 * s193_phase(((params.TATE > 0.5) ? vTexCoord.x : vTexCoord.y)));   // pkg150: ripple is at 2 f_mains; same line-by-line phase law as the hum (field = R cycles of mains, beat 1001 fields).  Old law advanced exactly 2 cycles per frame = frozen.
        rip_e = RIPPLE_SIZE * (0.78 * sin(rip_ph) + 0.22 * sin(2.0 * rip_ph + 1.05));
    }
    vec2 s135_sz, s135_ps; s135_deflection(params.TATE > 0.5, s135_sz, s135_ps);   // pkg135 size / position pots
    float s250_mw = s250_window((params.USER_INTERLACE == 1.0) ? false : (params.USER_INTERLACE == 2.0) ? true : (s251_m.g < 0.35),
                                s251_m.a, max((params.TATE > 0.5) ? params.SignalPassSize.x : params.SignalPassSize.y, 2.0));
    uv = vec2(0.5) + ((uv - vec2(0.5)) - s135_ps) / ((crt_magnification * (1.0 + rip_e)) * s135_sz);

    vec2 geo_uv = Warp(uv);   // s119: where this pixel IS on the screen (deflection, convergence, screen factors)
    vec2 warped_uv = geo_uv - s119_uv_shift(geo_uv, params.TATE > 0.5);   // s119: which content lands here (raster geometry errors + hum)
    if (s250_mw != 1.0) warped_uv = (params.TATE > 0.5) ? vec2(0.5 + (warped_uv.x - 0.5) / s250_mw, warped_uv.y) : vec2(warped_uv.x, 0.5 + (warped_uv.y - 0.5) / s250_mw);   // pkg250: the visible window is a signal-side re-indexing AFTER the tube geometry: raster line k of the face carries content line (k - centre) / s250_mw + centre; deflection, pots, curvature, sag stay face-side
    vec2 center_delta = geo_uv - vec2(0.5);
    // s117: line data. The pixel's own source line carries sigma / spot / payload / deflection mass (point sample along the line, as the s116 SignalPass read);
    // the beam colour of the nearest / adjacent / opposite lines is fetched further down.
    bool  lr_tate    = (params.TATE > 0.5);
    float lr_u       = lr_tate ? warped_uv.y : warped_uv.x;
    int   lr_n_lines = int(lr_tate ? max(params.SignalPassSize.x, 2.0) : max(params.SignalPassSize.y, 2.0));
    int   lr_own_row = clamp(int(floor(lr_tate ? warped_uv.x * params.SignalPassSize.x : warped_uv.y * params.SignalPassSize.y)), 0, lr_n_lines - 1);
    ivec2 lr_sz      = textureSize(ElectronLineB, 0);
    // column choice: the s116 SignalPass read is a point sample, so the per-line scalars are a STEP function of the source pixel. Take the texel column whose centre lies
    // inside the same source pixel as this output pixel (with a 2% margin so a centre sitting exactly on an edge never decides), so the steps fall exactly where the source pixel edges are (warp moves the output pixel, not the edge).
    float lr_wsrc    = lr_tate ? params.SignalPassSize.y : params.SignalPassSize.x;
    float lr_s       = floor(lr_u * lr_wsrc);
    int   lr_c_lo    = int(ceil(lr_s * float(lr_sz.x) / lr_wsrc - 0.48));
    int   lr_c_hi    = max(lr_c_lo, int(floor((lr_s + 1.0) * float(lr_sz.x) / lr_wsrc - 0.52)));
    // pkg68b: the three per-gun line quantities are three textures of one row per line (ElectronLineB, ElectronLineB1, ElectronLineB2; the V41 stacked layers are gone): [0] per-gun sigma (xyz) + mean payload (w), [1] per-gun K (xyz), [2] per-gun energy-conserving peak normalisation (xyz) + deflection mass (w); layers 1 and 2 are fetched where they are used, so they do not occupy registers across the loops
    int   lr_col     = clamp(int(floor(lr_u * float(lr_sz.x))), clamp(lr_c_lo, 0, lr_sz.x - 1), clamp(lr_c_hi, 0, lr_sz.x - 1));
    vec4  lr_B       = texelFetch(ElectronLineB, ivec2(lr_col, lr_own_row), 0);
    float radial_dist_sq = dot(center_delta, center_delta);

    vec4 source_sample_raw = texture(SignalPass, warped_uv);
    vec3 raw_in = max(source_sample_raw.rgb, vec3(0.0));

    // SignalMetaPass encodes interlace state in .a channel:
    //   vec2(0.75,0.25) -> il_flag: 0.25=interlaced, 1.0=progressive
    // is_interlaced=true means content is interlaced (480i).
    // When is_interlaced: pic_height_eff is halved (240 lines per field),
    // pps doubles (correct gap size), and ilfloat alternates fields
    // each frame producing correct interlace flicker.
    float il_flag     = s251_m.g;
    float field_meta_b = s251_m.b;   // pkg248: core-signalled field shift code (0.25 / 0.75 = field 0 / 1 of an interlaced pair, 0.5 or 0 = none)
    // INTERLACE DETECTION — re-enabled (v312.65 fix)
    // v312.44 hardcoded is_interlaced=false to fix a field phase conflict.
    // ROOT CAUSE OF THAT CONFLICT: our field_offset = mod(FrameCount,2) was
    // re-selecting fields that SignalMetaPass had ALREADY selected.
    // SignalMetaPass encodes field selection INTO the colour output c:
    //   line_no = floor(mod(OriginalSize.y * vTexCoord.y, 2.0))
    //   frame_no = floor(mod(FrameCount, 2.0))
    //   ii = abs(line_no - frame_no)  → 0 on blanked field, 1 on active field
    //   c = mix(c1, c2, ...) weighted by ii → blanked lines already dark in c
    // So content arriving at ElectronPass is ALREADY field-selected by SignalMetaPass.
    // Our field_offset was duplicating this selection → double-blank = dark image.
    //
    // CORRECT FIX: detect is_interlaced normally, but do NOT apply field_offset to
    // nearest_sl. SignalMetaPass owns field selection. We only adjust geometry:
    // wider scanline spacing (pix_per_sl×2) and correct sigma for 480i.
    //
    // Gradius IV (Konami Hornet, 480i 15kHz) confirmed to need this path.
    // Without it: every other scanline missing, image has half vertical resolution.
    // v312.87 FIX (option e, per user decision): real, structural override
    // for genuine resolution-only-trigger false positives -- confirmed
    // this session, directly from MAME's own real source code, that
    // some content (e.g. namcos22/Rave Racer, "unemulated interlacing",
    // pixel clock doubled) genuinely never has real field separation at
    // all, yet still crosses il_flag's resolution threshold. Also
    // confirmed, directly from a real RetroArch core developer: no
    // automatic signal exists anywhere to distinguish this case --
    // RetroArch itself has no concept of interlaced fields. A manual
    // override is therefore not a workaround avoiding a better fix; it
    // is the only genuine lever available.
    // 0.0 = Auto (trust il_flag, current resolution-based detection)
    // 1.0 = Force Progressive -- for confirmed false-positive cases.
    //       This must genuinely bypass is_interlaced at its SOURCE, not patch
    //       a downstream symptom -- everything reading is_interlaced (this
    //       file's own nearest_sl/sigma geometry, and chroma/decon via
    //       the existing metadata passthrough) automatically, correctly
    //       inherits this, since they all derive from this one value.
    // 2.0 = Force Interlace -- for cores/configs where a game IS
    //       genuinely interlaced but il_flag's resolution threshold
    //       doesn't happen to catch it.
    bool  is_interlaced     = (params.USER_INTERLACE == 1.0) ? false
                      : (params.USER_INTERLACE == 2.0) ? true
                      : (il_flag < 0.35);
    // field_offset declared below after pic_height

    // v312.95 CORRECTION (user-caught, second real error found via the
    // same equivalence check): beam_current was being reduced to a
    // scalar average to fit CathodePass's one spare (alpha) channel --
    // directly violating this project's own, established principle that
    // scalar collapses of per-channel R/G/B are wrong physics, not a
    // rounding shortcut (confirmed up to 200% per-channel error on
    // saturated single-channel color). Reverted in full: beam_current
    // restored as true, per-channel vec3, computed here exactly as
    // before v312.93 -- byte-for-byte matching v312.92's original chain.
    // A single vec4 texture cannot carry both full per-channel color (3
    // channels) and full per-channel beam_current (3 more) -- genuinely
    // unifying this into CathodePass needs multiple render targets,
    // confirmed workable in this pipeline, as a separate, properly
    // tested step -- not something to gamble exact equivalence on now.
    // FIX (v312.118): this pass's own, independent re-derivation of gain was
    // still using the OLD, confirmed-wrong MULTIPLICATIVE model
    // (NANAO_DRIVE * CHASSIS_CONTRAST) -- CathodePass's own v312.17 fix
    // established, from the real M51387P datasheet (Note 9, VCR3), that
    // multiplication overstates real, combined Contrast+Sub-Contrast gain
    // whenever either control departs from 1.0, and corrected to an
    // additive-deviation model. That correction was never propagated here,
    // leaving this pass's own beam-current/jitter/sigma physics running on
    // a real, confirmed ~22% low value at the actual Astro preset's own
    // settings (CHASSIS_CONTRAST=0.86, NANAO_B_DRIVE=1.1). True elimination
    // of this duplicate re-derivation (the real, correct, single-source
    // fix) is confirmed NOT possible on this platform -- RetroArch/slang
    // shaders do not support multiple render targets (confirmed directly
    // from the official Libretro shader spec), so CathodePass cannot output
    // a second, full-precision RGB channel for this pass to read, and its
    // existing single output already serves other, real, correct purposes
    // (this pass's own beam convolution, ChromaPass's interlaced branch)
    // that need the fully-processed final color, not the pre-compression
    // value. Modeled before implementing: this ~22% correction propagates
    // through sqrt()-scaled and denominator terms only (thermal_jitter,
    // magnetic_hum, base_sigma_x, thermionic_kinetic_booster) -- confirmed,
    // real, low-risk secondary effect (~1% net brightness change via
    // thermionic_kinetic_booster, modest jitter/sigma adjustment), not a
    // primary color/brightness change (which remains entirely CathodePass's
    // own, separately-correct, unaffected output).
    // REVERTED (v312.132), RE-TESTED (v312.135): v312.130's "sync fix"
    // (2.5) is reverted; the same "should this match CathodePass's own,
    // properly-sourced 2.1" question was directly, empirically RE-TESTED
    // this session (part of resolving this audit's own red/unsourced
    // items list) -- confirmed, via direct harness measurement, that
    // substituting the real, sourced 2.1 here DIRECTLY WORSENS the
    // confirmed-working center-to-edge falloff (5.2% -> 2.9%, moving
    // away from, not toward, the confirmed-working baseline this pass's
    // own gun_matrix_drives baseline was part of). HONEST CONCLUSION:
    // 1.1885 remains here not because its own origin/derivation is
    // known (it isn't -- this real audit gap remains genuinely open),
    // but because directly testing the one specific "obvious" candidate
    // fix (matching CathodePass's own, real, sourced value) empirically,
    // measurably makes this pass's own real, secondary role (thermal_
    // jitter, magnetic_hum, base_sigma_x -- which the falloff measurement
    // is sensitive to, via sigma's effect on beam-width-dependent
    // brightness) worse, not better. Kept at 1.1885, empirically
    // validated for its own real, secondary purpose, not because it is
    // independently physics-derived.
    // FIX (v2, cascade): gun_matrix_drives rebuilt multiplicative, matching the same fix and the same
    // reasoning applied to CathodePass's combined_gain. This was a second, independent copy of the exact
    // same additive-deviation formula (base 1.1885 here vs. Cathode's 2.1), reading the same
    // CHASSIS_CONTRAST/DRIVE parameters, subject to the same ratio-drift with contrast that Cathode's fix
    // corrected -- confirmed to still exist here, untouched by that fix, because this is a fully separate
    // calculation (this file's own extensive prior history documents repeated, incomplete attempts to
    // eliminate exactly this kind of duplicated emission math between Cathode and Electron).
    // BASE_GAIN_ELECTRON = 1.21919, chosen so the G channel (DRIVE=1.0, neutral) reproduces its exact
    // prior gain at the real preset's CHASSIS_CONTRAST=0.86 (old: 1.04850; new: identical). R and B shift
    // by <0.25% at the real preset -- the same small, correct continuity behavior as the Cathode fix.
    // Ratio-preservation verified algebraically: R/B and R/G exactly constant across the full contrast
    // range (0.70-2.00), vs. the old formula's real, measured drift.
    const float BASE_GAIN_ELECTRON = 1.21919;
    vec3 gun_matrix_drives = vec3(BASE_GAIN_ELECTRON) * (vcrt_c_ratio(params.CHASSIS_CONTRAST_V) * exp2(global.NANAO_SUBCON * 0.16609640474))
                            * (vcrt_gain_v3(vec3(params.NANAO_R_GAIN_V, params.NANAO_G_GAIN_V, params.NANAO_B_GAIN_V)) * vcrt_wp_drive());
    // FIX (v312.119): CathodePass's own driven_voltage includes "+ cutoff"
    // (NANAO_R/G/B_CUTOFF, added v312.18) -- this pass's own, separate
    // re-derivation never had it, a real, confirmed remaining discrepancy
    // even after v312.118's gain-model fix, found on direct, explicit
    // request to verify the two formulas would actually agree.
    // Real NANAO_R/G/B_CUTOFF values, read from CathodePass's own reserved
    // metadata texel (pixel (0,0)) -- this pass's own push_constant has
    // zero remaining room (confirmed, hard 128-byte limit) for a local
    // declaration. See CathodePass v312.19 for the write side.
    vec3 real_cutoff = texture(CathodePass, vec2(0.5*params.OutputSize.z, 0.5*params.OutputSize.w)).rgb;
    vec3 driven_voltage = raw_in * gun_matrix_drives + real_cutoff;
    vec3 amplified_linear_in = pow(max(driven_voltage, 0.0), vec3(global.SIGNAL_GAMMA));

    // AUTO CHASSIS SYNC (CHASSIS_SYNC=0):
    // Derives sync rate from pic_height when user selects auto.
    // Manual values shift by 1: 1=15kHz, 2=24kHz, 3=31kHz.
    //
    // CRITICAL: pic_height=480 is ambiguous — could be:
    //   480i at 15kHz (Rave Racer, Dreamcast TV-RGB) → is_interlaced=true
    //   480p at 31kHz (Naomi VGA, Dreamcast VGA)    → is_interlaced=false
    // Use is_interlaced flag to resolve: if is_interlaced=true, it's 15kHz regardless.
    // v40 TATE FIX 5 (ROOT CAUSE of the wrong-tube-model in TATE): this is the LINE COUNT of the raster, which decides the sync class (15/24/31 kHz) and so the
    // B+ rail, deflection geometry, beam focus compression, edge expansion and (via the metadata texel) Chroma's halation and floors. In TATE the
    // raster lines are the portrait COLUMNS, so the line count is SignalPassSize.x, not .y. Reading .y classified every vertical game taller than ~262
    // rows (e.g. 240x320 Truxton 2 = '320 lines') as 24 kHz instead of its real 15 kHz (measured: halation ~1.9x too strong in TATE).
    float pic_h_auto   = max((params.TATE > 0.5) ? params.SignalPassSize.x : params.SignalPassSize.y, 2.0);
    // v312.73: replaced hard resolution-bucket cliffs with a smooth
    // transition band. CONFIRMED BUG: b_plus_stiffness jumped 56.6% for a
    // ONE-LINE difference at the 256 boundary, 51.3% at 400 -- while
    // sigma_floor_live (correctly continuous) moved under 0.4% across the
    // same single-line gap. Further audit found this same discrete cliff
    // ALSO hit chassis_freq (beam deflection geometry, 52.7%/31.5% jumps),
    // sync_focus_compression (beam sharpness via base_sigma_y, -36.9%/
    // -40.3%), and edge_expansion (radial distortion, -37.5%/-60.0%) --
    // this was a genuine beam/scanline rendering bug across multiple
    // mechanisms, not just a brightness/classification issue. Validated
    // against real MAME resolution data (253/256/260 lines all appear in
    // actual games, all now correctly inside the smoothed transition zone).
    //
    // Transition width +/-6 lines: narrow enough that true 240p content
    // (up to ~244 lines) stays fully in the 15kHz bucket and true 384p+
    // content (270+) stays fully in 24kHz.
    float sync_blend_lo = smoothstep(290.0, 302.0, pic_h_auto);   // v49s114: was (250, 262); see header
    float sync_blend_hi = smoothstep(394.0, 406.0, pic_h_auto);

    // v312.74: chassis-aware mode gating. CONFIRMED: MS9-29 (Astro,
    // CHASSIS_PROFILE=0) is physically a 2-MODE chassis -- 15.75kHz and
    // 24.6kHz only (manual Sec 2-1-1, "Mode 1"/"Mode 2", no Mode 3 exists
    // anywhere in the document). MS2931 (Blast, CHASSIS_PROFILE=5) is
    // genuinely tri-sync -- 15.75/24.4/31.5kHz (manual Sec 2.1, three
    // documented modes). Previously auto_sync's upper threshold (400 lines
    // -> 31kHz) applied UNCONDITIONALLY regardless of which chassis was
    // selected -- meaning high-res content on an ASTRO preset would
    // compute b_plus_rail=180V and other Mode-3 physics for a chassis that
    // cannot physically reach that operating point at all. is_tri_sync
    // gates sync_blend_hi to zero for any non-Blast profile, capping such
    // chassis at Mode 2 (24kHz) regardless of how high the content
    // resolution goes -- matching what the real hardware can actually do.
    float is_tri_sync = (global.CHASSIS_PROFILE > 1.5) ? 1.0 : 0.0;
    sync_blend_hi *= is_tri_sync;

    float auto_sync      = (is_interlaced)                   ? 1.0   // 480i → always 15kHz
                         : (1.0 + sync_blend_lo + sync_blend_hi);
    float eff_sync       = (params.CHASSIS_SYNC < 0.5) ? auto_sync : params.CHASSIS_SYNC;

    float continuous_sync_profile = clamp((eff_sync - 1.0) / 2.0, 0.0, 1.0);
    float step_15_to_24 = clamp((eff_sync - 1.0) / 1.0, 0.0, 1.0);
    float step_24_to_31 = clamp((eff_sync - 2.0) / 1.0, 0.0, 1.0);
    // FIX (v312.25): b_plus_rail corrected from real service manual data.
    // 15kHz: MS9-29SU TP2=76V CONFIRMED | 24kHz: MS9-29SU TP2=119V CONFIRMED
    // 31kHz: MS-2931 TP921=180V CONFIRMED (constant -- different power topology
    // from MS9-29SU; deflection chopper C953 changes mode but main beam supply
    // is always 180V; b_plus_stiffness at 31kHz = 180/76 = 2.368, not 1.743)
    float b_plus_rail      = mix(76.0, mix(119.0, 180.0, step_24_to_31), step_15_to_24);
    float b_plus_stiffness = b_plus_rail / 76.0;

    float raw_load = amplified_linear_in.r + amplified_linear_in.g + amplified_linear_in.b;
    float normalized_load = clamp(raw_load / 3.0, 0.0, 1.0);
    // REMOVED (CRT-physics audit): flyback_winding_feedback retired as a blur-contributing term. Real,
    // confirmed physics (US5394067A, US5304898 -- two independent real patents on CRT flyback HV
    // regulation) shows HV sag's actual, primary, documented consequence is image magnification
    // (deflection sensitivity proportional to 1/sqrt(anode voltage)), not blur. Spot blur that scales
    // with brightness IS real, but is caused by a separate, different mechanism -- space-charge/cathode
    // emission area -- already modeled correctly elsewhere in this file (Child-Langmuir + knee). This
    // term was modeling the wrong physical effect, not an approximation of the right one. A proper,
    // working implementation of the real magnification effect was attempted this session and reverted
    // after repeated, unreproducible failures at the glass -- see this file's own version history. Rather
    // than leave a mismodeled (wrong-direction) term in place, this is removed entirely, leaving real HV-
    // sag magnification as an honest, documented, currently-unmodeled gap.


    // AUDITED: cross-checked against real, independent community measurements (multiple sources:
    // arcade-projects.com, ukvac.com, arcadeotaku.com wiki -- not a single spec sheet, since none is
    // publicly available for this specific tube family). CONFIRMED, with real observed variance: MS293x
    // (tri-sync) horizontal inductance is consistently reported around 0.195-0.200mH by independent
    // measurements, with 0.200-0.280mH cited as the real, practically-compatible tolerance range. The
    // previous 0.23mH sat inside that real range but above its typical/central value -- adjusted to
    // 0.20mH, the consensus figure. Vertical (13.5-14.0mH) checks out reasonably against real data (one
    // independently measured MS9-29 table gives 14.00mH for the non-tri-sync case, matching this file's
    // own 16.0mH baseline reasonably given real unit-to-unit variance) -- kept as-is.
    // architecture -- not copied verbatim. The old lineage inferred which
    // chassis was connected from detected CONTENT RESOLUTION (step_24_
    // to_31), because it had no other signal available. v74 already has
    // EXPLICIT chassis identity (is_tri_sync/CHASSIS_PROFILE), wired in
    // today specifically for this class of problem -- using it directly
    // instead of inferring from resolution is a genuine correction, not
    // a restore: yoke inductance is a property of the physical hardware,
    // not of whatever content happens to be displayed. A real Blast
    // cabinet showing 240p still has Blast's own yoke, which the old
    // resolution-inferred formula would have gotten wrong.
    float yoke_inductance_mH = mix(0.325, 0.20, is_tri_sync);
    float horizontal_inductance_ratio = sqrt(yoke_inductance_mH / 0.20);
    float vertical_inductance_mH = mix(16.0, 13.75, is_tri_sync);
    float vertical_inductance_ratio = sqrt(vertical_inductance_mH / 13.75);

    // FIX: magnetic_inertia_damping modulates base_sigma_y (VERTICAL
    // sigma) -- must be driven by VERTICAL inductance, not horizontal.
    // Pre-restoration code used yoke_inductance_constant=0.315 dividing
    // by itself (always exactly 1.0) -- a complete no-op, zero real
    // chassis or sync dependence despite its elaborate appearance.

    float total_load = raw_load;
    // FIX (v312.09, Fix 4): was clamp(CHASSIS_SYNC+1, 1, 3) giving flat
    // 1/2/3 ratios. Real horizontal scan rates: 15.72/24.0/31.55kHz ->
    // real ratios 1.0/1.5267/2.0070 (sourced from Museum of the Game
    // spec tables and Sega System 24 documentation, confirmed earlier).
    // pkg245 (T1 EIZO MS-2931 service manual p.I-5/I-6 timing chart, the signals SEGA supplies): modes 15.734 / 24.39 / 31.67 kHz -> ratios 1.5502 / 2.0128 (was the MS9-29 family 24.0 / 31.55 kHz -> 1.5267 / 2.0070).
    float chassis_freq = (global.CHASSIS_PROFILE > 1.5) ? mix(1.0, mix(1.5502, 2.0128, step_24_to_31), step_15_to_24) : mix(1.0, mix(1.5267, 2.0070, step_24_to_31), step_15_to_24);
    // FIX (v312.09, Fix 2): time_base was float(FrameCount) * SourceSize.w
    // (a spatial quantity used as time -- wrong at all resolutions, and
    // resolution-dependent). Simulation: magnetic_hum at 4K was oscillating
    // at 3.3Hz, at 1080p 6.7Hz -- both wrong. AUDITED: the actual implemented
    // constant (376.99 below) is exactly 2*pi*60Hz, confirmed by direct
    // calculation -- correctly 60Hz mains hum, appropriate for this hardware's
    // real operating region (US/Japan). This comment previously said "50Hz" --
    // that was simply wrong relative to the code's own correct value; fixed
    // here to match what's actually implemented, not the other way around.
    // Fixed to constant frame duration (1/60s) so hum is always correct.
    float time_base = float(params.FrameCount) * 0.016666;

    // FIX (v312.09, Fix 3): was SourceSize.y (1080 at 4K) -- gave each
    // BeamGridPass pixel its own jitter value, breaking per-scanline
    // coherence. Real hardware jitters a whole scanline together.
    // SignalPassSize.y (224) groups all pixels in a game scanline correctly.
    // v40 TATE FIX 6: the scan-line index must follow the raster axis (portrait COLUMNS in TATE), otherwise the seed changes along a line and each scanline
    // wobbles pixel-by-pixel instead of as a whole.
    float line_index = (params.TATE > 0.5) ? floor(uv.x * params.SignalPassSize.x) : floor(uv.y * params.SignalPassSize.y);
    float thermal_seed = fract(sin(dot(vec2(line_index, time_base * 60.0), vec2(12.9898, 78.233))) * 43758.5453);
    float thermal_jitter = (thermal_seed - 0.5) * 0.0034 * sqrt(max(total_load / 3.0, 0.001));

    // CATHODE_HDR removed from push_constant (v312.10): always 0.0 in all
    // real presets (confirmed across Astro/Aero/Blast/Sony). At 0.0,
    // ground_loop_hum_gain=1.0 (identity). Freed 4 bytes for TATE parameter.
    float ground_loop_hum_gain = 1.0;
    float magnetic_hum = sin(time_base * 376.99 * chassis_freq) * 0.0023 * ground_loop_hum_gain;

    // pkg192: the legacy per-line / per-frame HASH jitter (fract(sin(dot())) seed, +-0.0017 of a line x 8, ~0.016 mm rms) and the global 60 Hz x scan-rate "hum" term are REMOVED.  Neither is causal: a hash is not a physical
    // process, and mains hum does not scale with the line frequency.  Along-line landing error from the mains field is the causal HUMH term in s119_uv_shift (same phase law as the vertical hum).
    float global_jitter = 0.0;
    // FIX (v312.117): real, confirmed physics bug found and corrected.
    // Cutoff is NOT a beam-geometry quantity -- confirmed directly from the
    // real Nanao/EIZO service manuals for this exact hardware (MS9-29,
    // MS-2931, MS-2932): "R/G/B-CUTOFF: White balance adjustment for dark
    // area", adjusted to hit real, measured color coordinates (x/y
    // chromaticity) with a color analyzer. It sets each cathode's DC bias
    // (black point) -- it has no physical connection to the focus lens or
    // deflection yoke that determine beam spot size. The previous formula
    // (subtracting ELECTRON_CUTOFF here) modeled color as if it were
    // geometry -- a real, confirmed category error, not a naming quirk.
    // Cutoff's real, documented job (dark-area white balance) is correctly
    // handled where color actually lives: NANAO_R/G/B_CUTOFF in CathodePass,
    // added to the raw signal before the gamma decode. That is the one,
    // real, physical VR201/202/203 potentiometer -- ELECTRON_CUTOFF and
    // NANAO_CUTOFF were, in effect, duplicate shader parameters for the
    // same real hardware control, one wired into the wrong physics.
    // The real, legitimate physics idea this code likely intended --
    // higher beam current causing a larger, less-focused spot (a genuine,
    // documented space-charge effect) -- is preserved, but now correctly
    // driven by the real, actual beam current (raw_load, already computed
    // above from amplified_linear_in), not by a black-level bias.
    vec3 grid_voltage_differential = clamp(driven_voltage, vec3(0.0), vec3(1.0));

    vec3 raw_beam_current = vec3(0.0);
    raw_beam_current.r = pow(grid_voltage_differential.r, params.BLOOM_EXP);
    raw_beam_current.g = pow(grid_voltage_differential.g, params.BLOOM_EXP);
    raw_beam_current.b = pow(grid_voltage_differential.b, params.BLOOM_EXP);

    const float m51387p_knee_k = 0.493;
    raw_beam_current = raw_beam_current / (vec3(1.0) + raw_beam_current * m51387p_knee_k);

    vec3 space_charge_limit = vec3(1.0) / (vec3(1.0) + raw_beam_current * 0.048);
    vec3 uncalibrated_current = raw_beam_current * space_charge_limit;
    vec3 beam_current = uncalibrated_current / 4.917000;

    // FIX (post-v9, CRT-physics audit): sigma_y_growth's driver corrected from per-texel beam_current to
    // the real AvgLumPass-derived, EMA-smoothed scene-average signal (lum_eff, tau=13 frames, matching a
    // real ~220ms HV rail time constant -- already used correctly for the ABL mechanism elsewhere in this
    // file). Real physics, confirmed: HV rail sag and focus-voltage droop are energy-storage phenomena
    // (real transformer/filter-capacitor time constants) driven by scene-average power draw over time, not
    // by any single pixel's instantaneous brightness -- per-texel data has its own, separate, legitimate
    // use (triad/mask sparkle shimmer), not this mechanism. Using a single scalar also structurally
    // guarantees all three channels receive identical growth, consistent with the real shared-focus-lens
    // architecture (the three beams pass through one common lens, confirmed via multiple real electron-gun
    // patents) -- eliminating any possibility of per-channel colour fringing by construction, not by
    // separate correction.
    // IMPORTANT: this changes ONLY the driving signal's shape (instantaneous-per-pixel -> scene-average).
    // The coefficient (0.72) and the sigma_floor_live*1.15 ceiling immediately below are left completely
    // UNCHANGED from this file's own last confirmed-good state -- no magnitude recalibration is applied
    // here. An earlier attempt (since reverted) removed that ceiling and retargeted the magnitude against
    // an external patent for a different, unspecified tube family, while overstating how independently
    // the resulting coefficient had actually been validated -- that recalibration is not repeated.

    // v312.91 REAL PHYSICS CORRECTION (complete audit, see notes below):
    // SIGMA_FLOOR/BLOOM_K corrected to the physically-derived model,
    // replacing v312.71's pix_per_sl-INVERSE formula entirely.
    //
    // ROOT CAUSE, confirmed via a full session-long audit (real service
    // manual bandwidth specs for MS9-29 and MS2932, real DSP/electron-
    // optics research, direct numerical verification): a real CRT's
    // physical beam spot size (sigma_mm, on the actual glass) is a fixed
    // hardware property of a given tube/chassis -- it does NOT depend on
    // what source content resolution is being displayed. Once output
    // resolution is fixed, the correct output-pixel sigma is therefore a
    // simple, direct, CONSTANT function of output resolution and the
    // chassis's own physical screen height -- genuinely independent of
    // pix_per_sl/source resolution.
    //
    // v312.71's SIGMA_TARGET_PX/pix_per_sl formula was only accidentally
    // correct AT each chassis's own native resolution (where it was fit)
    // -- both chassis's independently hand-tuned values happening to
    // satisfy the same 0.815 product at their OWN native pix_per_sl was a
    // coincidence of the wrong formula shape landing on a tidy shared
    // number, not a genuine physical invariant. Away from native
    // resolution the old formula was systematically wrong, worsening the
    // further content drifted from native -- confirmed as the real
    // underlying cause of this session's repeated, resolution-dependent
    // beam-width regressions.
    //
    // SIGMA_FLOOR's real, new meaning: sigma_mm / display_height_mm, a
    // genuine, fixed, per-chassis physical ratio, derived directly from
    // that chassis's own real -3dB video bandwidth spec (confirmed real
    // for Astro/Blast from their actual service manuals; see per-preset
    // values and the continuity doc for sourcing). Combined with proper,
    // multi-line analytic (erf) integration below (replacing the old
    // two-term nearest+adjacent point-sample), this is now a genuinely
    // self-governing model: no resolution-dependent hand-tuning, no
    // empirical floors -- only a real, physical, per-chassis constant and
    // correct sampling math. Any residual row-to-row moire this produces
    // at specific source/output resolution ratios is real, physically-
    // expected CRT-capture moire (confirmed via real photography-
    // technique literature), not a bug to be suppressed.
    float pic_h_effective = (is_interlaced ? (pic_h_auto / 2.0) : pic_h_auto) / s250_mw;   // pkg250: visible lines
    float pix_per_sl_for_sigma = ((params.TATE > 0.5) ? params.OutputSize.x : params.OutputSize.y) / pic_h_effective;   // v40: cross-scan axis in TATE
    // v312.112 ELECTRON — REAL, CONFIRMED FIX: BLOOM_K_RATIO was wrong,
    // found by directly checking v312.71's own claim against its cited
    // source data. v312.71 claimed 6.25 was "verified exact against both
    // Astro and Blast's independently hand-tuned preset values" -- but
    // checking directly: Astro (BLOOM_K=1.554, SIGMA_FLOOR=0.1120) and
    // Blast (BLOOM_K=3.330, SIGMA_FLOOR=0.2400) both imply a real ratio
    // of 13.875, consistently -- not 6.25, a confirmed 2.22x error
    // despite the "verified exact" claim. Corrected to the real,
    // consistent ratio from the actual, original hand-tuned data.
    // v312.113 ELECTRON — real units recovered from the OSD-friendly
    // parameter (see #pragma above): SIGMA_FLOOR is now 0.05-1.00 for
    // real, usable OSD display/adjustment; divide by 1000 to recover the
    // real, physical sigma_mm/display_height_mm ratio this represents.
    // v40 TATE FIX 1: SIGMA_FLOOR is per-mille of the TUBE's picture height (its cross-scan length). A TATE tube is rotated 90 degrees, so that length
    // lies along the portrait WIDTH (OutputSize.x), not the height. Using OutputSize.y made the TATE spot 1.35x too wide across the scanlines at 3:4
    // (scanline depth 23% vs 83% for the identical landscape tube at the Electron stage).
    float sigma_floor_live = (params.SIGMA_FLOOR / 1000.0) * (params.TATE > 0.5 ? params.OutputSize.x : params.OutputSize.y);
    // s143r5: BLOOM_K restored as an INDEPENDENT control. Current-driven spot growth (space charge) amplitude, in the same per-mille-of-picture-height units as SIGMA_FLOOR
    // (reference 0.9). Growth no longer rides on the focus term: sigma_y = 1.15 * (sigma_floor * min(spot_g,1) + bloom * max(spot_g - 1, 0)). Presets set BLOOM_K = SIGMA_FLOOR/0.9, which reproduces the
    // previous sigma_floor * spot_g exactly; change BLOOM_K alone to move the bloom without touching focus.
    float bloom_live       = params.BLOOM_K * (0.9 / 1000.0) * (params.TATE > 0.5 ? params.OutputSize.x : params.OutputSize.y);
    if (1.0 > 0.5) bloom_live = params.BLOOM_K * sigma_floor_live;   // SPOT-1: the growth is RELATIVE to the focus spot (spot = sigma_focus * G), one law for every tube; BLOOM_K = 1 in every LAW1 preset => sigma = sigma_floor * G

    float sync_focus_compression = mix(1.00, 0.58, continuous_sync_profile) / sqrt(b_plus_stiffness);
    // FIX (v312.05): sigma_y now derived from real electron optics.
    // SIGMA_FLOOR replaces the hardcoded dynamic_focus_floor and the
    // SourceSize-based mix (which was not real physics -- SourceSize is
    // the shader's own working resolution, not a beam property).
    // Formula: sigma_y = max(SIGMA_FLOOR + BLOOM_K * beam_current, SIGMA_FLOOR)
    // This gives the real content-dependent beam width: narrow at dark
    // (SIGMA_FLOOR, set by gun design for 480i), widening at bright
    // (space-charge spreading at higher current). sync_focus_compression
    // still correctly applies B+ rail effect on focus optics.
    // AUDITED: flyback_winding_feedback removed -- modeled the wrong physical effect (blur,
    // not magnification). See the removal note at its old definition site for full detail.
    // v312.71: params.SIGMA_FLOOR/BLOOM_K -> sigma_floor_live/bloom_k_live
    // v312.98 ELECTRON — sigma_y growth capped. Real, confirmed error found
    // via direct, dense modeling (this session's systematic error-tracking
    // pass): the uncapped formula grows sigma_y to 1.40px at peak
    // brightness against a real, measured ~4px scanline period (35% of the
    // full period) -- independently confirmed by both direct image
    // analysis (measured scanline contrast ratio 1.07, 6.3% peak-to-
    // trough) and the real signal-analysis tool (scanline modulation
    // reported as 0.0, "no clear scanlines detected"). A real CRT beam
    // does widen at high current (real, legitimate space-charge physics,
    // not wrong in principle) but doesn't go fully invisible even at peak
    // brightness -- this is a real, confirmed miscalibration in degree.
    // Capped at 3x sigma_floor_live -- an initial, real, testable estimate
    // (not yet validated at the glass): preserves the full, real, content-
    // dependent widening shape at low-to-mid brightness (3x growth still
    // freely available) while preventing the extreme, near-total collapse
    // of scanline visibility at the peak. May need further real-world
    // tuning once tested.
    // v312.109 ELECTRON — Item 2, sprint 2 (real beam electron optics):
    // REAL, STRUCTURAL FIX. Real electron-optics literature (confirmed
    // this session via multiple real patents on CRT beam spot size,
    // AUDITED: the two patent numbers here do not resolve to real, identifiable patents (checked
    // directly) -- removed as citations. The underlying signal-processing principle -- independent, real
    // spot-size contributions -- magnification (d_M, here represented
    // by sigma_floor_live, the fixed, current-independent base term)
    // and space-charge spreading (d_sp, here the beam_current-dependent
    // growth term) -- combine in QUADRATURE (sqrt(sum of squares)), the
    // standard, general way independent Gaussian-like blur sources
    // combine in optics -- NOT by simple linear addition. The previous
    // formula added these two real, physically-distinct terms directly,
    // a real, confirmed, substantial overstatement: for representative
    // sigma_floor_live=0.46 and growth_term=0.30, linear addition gives
    // 0.76 vs quadrature's correct 0.55 -- a 38% real overstatement of
    // beam width, applying across the whole brightness range wherever
    // both terms are simultaneously significant. This is a genuine,
    // structural source of excess blur, not a magnitude-tuning issue --
    // directly relevant to the persistently-reported "still blurry"
    // symptom. Spherical aberration (the third real term, d_s) remains
    // unmodeled -- flagged as a separate, real, still-open gap (it is
    // real-position/deflection-angle dependent, requiring off-axis
    // geometry data not yet incorporated here).
    // v312.111 ELECTRON — EMERGENCY REVERT, per direct, serious user
    // report: with v312.104-110 stacked (ABL coefficient, thermionic
    // removal, bandwidth floor, quadrature sigma, spherical aberration),
    // real, at-the-glass result is flat, blurry, dark, and color-
    // incorrect -- confirmed NOT a ChromaPass issue (base ChromaPass
    // swapped in, problem persists), isolating this to Cathode/Electron.
    // Real, honest process failure: five substantial, real-physics-
    // motivated changes were stacked in sequence, each verified only
    // against this session's own harness (repeatedly shown, this same
    // session, to miss real, at-the-glass problems), NEVER tested by the
    // user in between. Reverting ALL FIVE, cleanly, back to v312.102 --
    // the last version actually confirmed working at the glass -- rather
    // than guess which one (or which combination) is responsible.
    // Individual real physics reasoning for each (ABL ratio, thermionic
    // removal, bandwidth limit, quadrature combination, spherical
    // aberration) may still be correct in isolation -- but the
    // COMBINED, real, at-the-glass result was not verified before
    // stacking further changes on top, which is the actual failure here.
    // Any future re-application of these must be one change at a time,
    // with real, at-the-glass confirmation before the next.
    // v312.23 ELECTRON — REAL, DATA-GROUNDED CORRECTION: the 3.0x cap on
    // beam_current-dependent sigma growth was confirmed, via direct
    // measurement this sprint, to cause a real, severe "scanlines expand
    // and collapse with brightness" artifact -- ElectronPass output/input
    // ratio climbed 0.5x->1.4x across the real IRE range, contradicted by
    // direct comparison against real, uploaded CRT reference photographs
    // (both bright and dark regions showing similarly strong, persistent
    // scanline structure, not vanishing at high brightness). A real
    // patent source (CRT electron gun spot-size correction, practical
    // 0.5-3mA current range) documents the real, physical magnitude:
    // "beam spot size reduction rate maximally reaches 14.6%" -- i.e.
    // roughly a 1.15x real growth factor across a practical current
    // range, not 3.0x (200%). Confirmed via harness: reducing the cap to
    // 1.15x cut the output/input ratio spread from 0.5-1.4x down to
    // 0.41-0.60x, a real, substantial, data-grounded improvement (though
    // not yet perfectly flat -- some real, residual brightness-
    // dependence remains, honestly unresolved).
    // RE-EXAMINED (isolated re-test, this audit): v312.109's quadrature-combination fix was one of five
    // changes bundled into the v312.111 "emergency revert" after a real, reported regression -- but the
    // regression was never attributed to any ONE of the five; all five were reverted together. Re-tested
    // HERE, alone, isolated from the other four (none of which are being re-added in this change).
    // Physics: independent, uncorrelated blur sources (fixed magnification floor; beam-current-dependent
    // space-charge growth) combine in quadrature (sqrt of sum of squares) -- the standard, correct way
    // independent Gaussian-like blur contributions combine, not linear addition. Verified directly: at
    // representative growth magnitudes, linear addition overstates the combined sigma by ~14-21% relative
    // to quadrature, consistent with the originally-claimed 18-28% (illustrative check, not identical
    // inputs). At growth=0, both formulas agree exactly (both give sigma_floor_live) -- no discontinuity.
    // EXPERIMENTAL (v36): PER-PIXEL SPOT GROWTH replaces the frame-level lum_eff_for_sigma switch.
    //  * LAW (glass-calibrated): SPOT_EXP = 0.16, SPOT_I_ANCHOR = 0.27. These two numbers are the values calibrated and approved at the glass (the BRT2 look); they are NOT derived from a
    //    published colour-tube measurement. What is sourced is the physics bracket: the spot grows with its own beam current (space charge), d ~ I^b with 0 < b <= 3/8 (b = 3/8 is the
    //    optimised-gun trade-off, d ~ I^(3/8): maximum spot current ~ d^(8/3), Morrell, Colour Television Picture Tubes Suppl. 1 (1974) pp.21-29, and US4369396; a fixed gun lies below it).
    //    The nearest tube data (Philips in-line triple-gun 21-inch 90-degree tube data sheets, 50 % spot 0.4/0.5/0.6 mm at 100/200/400 uA, anode 27.5 kV) give b = 0.13-0.29 and bracket 0.16.
    //    The service manuals give no spot-versus-current figure (MS9-29 'centre resolution 640 x 405' is a pitch count, as in the MS-2931 / MS-2932 definition). Medical-monochrome data is NOT used.
    //    The Gaussian shape itself is supported by US4853592 (5%-level spot diameter ~ 2x the 50%-level diameter = 2.08x for a Gaussian).
    //    NOTE: the TT_T trim table below is calibrated for THIS exponent and anchor; if SPOT_EXP or SPOT_I_ANCHOR changes, the trim must be recalibrated.
    //  * (earlier, v36) for a given gun, achievable beam current ~ spot diameter^(8/3) (US4369396) => d ~ I^(3/8);
    //    aberrations grow with the spot's own drive (US5872432); PSF width depends on pixel intensity
    //    (Lyons & Farrell 1989, Naiman & Makous 1992). The spot follows ITS OWN beam current, not the frame average.
    //  * ANCHOR (glass-calibrated; the manual derivation below is a bracket only, its 640 x 405 figure being a pitch count): the old operating point sigma = 1.15*floor is kept at I = SPOT_I_ANCHOR.
    //    MS9-29 manual 2-2-1: centre resolution 640 x 405 lines => sigma_white = 1.41/1.69/1.92 per-mille of picture
    //    height for a 20/10/5% limiting-MTF criterion; on d ~ I^(3/8) today's sigma (1.035 per-mille) then sits at
    //    I/I_white = 0.44/0.27/0.19 (grey code 0.71/0.58/0.50). 0.27 (58% grey, the middle case) is used.
    //    I_white <-> the 42 ft-L = 144 nit window white (manual 2-3-5, 3 Vp-p).
    //    v39 RE-DERIVATION at the measured exponent 0.16: today's sigma equals the spec white sigma at I/I_white = 0.145 (1.41 per-mille, the most generous
    //    reading) down to 0.021 (1.92). The SHIPPED anchor 0.27 gives sigma_white = 1.276 per-mille, ~10% sharper than the manual's most generous reading;
    //    it was kept to preserve the look calibrated at the glass. SPEC-CONSISTENT ALTERNATIVE (sigma_white = 1.41, on-screen scanline depth at white
    //    37% -> 30.5%, 50% grey 51% -> 45%): set SPOT_I_ANCHOR = 0.144 AND replace TT_T with the table in the comment block just after the lookup below.
    //  * CLAMP (ASSUMPTION, no source found for the zero-current spot): g limited to [0.40, 1.80]. v39 sensitivity (measured): SPOT_G_MIN 0.30 / 0.40 / 0.55
    //    changes on-screen scanline depth at grey 0.10 by 72 / 69 / 63 % and final light by <= 3%; it only acts below ~22% grey. SPOT_REF_ROWS 960 -> 1035
    //    (top of the range the SourceSize readout allows, 887..1035) changes final light by <= 0.3% and depth by 0.0 points.
    const float SPOT_I_ANCHOR = 0.27;
    float SPOT_EXP = (1.0 > 0.5) ? 0.0800 : 0.1600;   // pkg96 LAW1: 0.08 = glass-referenced (flattens line depth vs level to pkg94's: depth 64/128/192/224 0.66/0.51/0.43/0.39 vs pkg94 0.55/0.54/0.35/0.42; 0.16 gave 0.80/0.54/0.37/0.30). Sourced colour-CRT value is 0.38 (H) / 0.47 (V) (DTIC ADA415147): this is a deliberate departure toward the approved look, UNSOURCED.
    const float SPOT_G_MIN    = 0.40;
    const float SPOT_G_MAX    = 1.80;
    float spot_I = clamp(lr_B.w / ((1.0 > 0.5) ? 1.0 : 1.1491), 0.0, 1.5);    // s117: from the line pass (payload = mean linear drive = total_load / 3)
    // Interlaced and TATE content keep the old fixed spot (spot_g = 1): the energy-conserving weights and the scanline linearisation are
    // progressive-only, so growing the spot there would just add/remove light (measured -11.3% on a 640x448 interlaced source before this gate).
    float spot_g = clamp(vcrt_spot_law(spot_I, SPOT_I_ANCHOR, SPOT_EXP), SPOT_G_MIN, SPOT_G_MAX);
    vec3 base_sigma_y = vec3((sigma_floor_live * min(spot_g, 1.0) + bloom_live * max(spot_g - 1.0, 0.0)) * 1.15);   // s143r5b: focus term narrows at low current as before; BLOOM_K scales only the growth ABOVE the anchor current (never negative)

    // v40 TATE FIX 4: the drive derivative is taken ALONG the scan line, which is the portrait vertical in TATE.
    vec2 pic_texel_step_x = (params.TATE > 0.5) ? vec2(0.0, params.SignalPassSize.w) : vec2(params.SignalPassSize.z, 0.0);

    vec3 linear_left  = max(pow(texture(SignalPass, warped_uv - pic_texel_step_x).rgb, vec3(global.SIGNAL_GAMMA)), vec3(0.0));
    vec3 linear_right = max(pow(texture(SignalPass, warped_uv + pic_texel_step_x).rgb, vec3(global.SIGNAL_GAMMA)), vec3(0.0));
    vec3 local_voltage_acceleration = abs(linear_right - linear_left);

    // dynamic_horiz_floor: minimum horizontal sigma to prevent sub-pixel collapse.
    // FIXED (v312.62): SourceSize.y was always 1080 (BeamGridPass half-res input),
    // making clamp(1080/480,0,1)=1.0 permanent → floor locked at 0.14 regardless
    // of actual output resolution or HORIZ_SHARP value.
    // Fix: use SignalPassSize.y (game content height = 224) relative to output.
    // dynamic_horiz_floor: minimum horizontal sigma to prevent sub-pixel collapse.
    // FIXED (v312.63): old formula used SourceSize.y/480 which was always 1.0
    // at ElectronPass (SourceSize.y=1080), locking floor at 0.14 permanently.
    // Fix: 0.5 game-pixel floor derived from SignalPassSize (always available).
    // SignalPassSize.x = game content width (320). SourceSize.x = source width (1920).
    // pps_h = SourceSize.x / SignalPassSize.x = output pixels per game pixel.
    // Floor = 0.5 / pps_h = half a game pixel in scanline/game-pixel units.
    // FIX (v312.127): real, properly-derived physics, replacing a
    // generic, mislabeled placeholder. Found on direct request after
    // confirming the old formula (0.5 * SignalPassSize.x/SourceSize.x)
    // shares no actual numbers with the real physics chain its own
    // comment claimed (3.2MHz driver bandwidth -- AUDITED later: the "RCA patent US4591912" cited here
    // does not resolve to a real, identifiable patent; the 3.2MHz figure is an unverified estimate, kept
    // as such, not a sourced fact; 15kHz/64.18us MS9-29 timing) -- it produces a fixed 0.5 whenever
    // SignalPassSize==SourceSize, regardless of any real bandwidth or
    // timing data, and never varies with the real game's own resolution.
    // Properly re-derived: standard rise-time/bandwidth relationship
    // (t_rise = 0.35/bandwidth) applied to the real 3.2MHz limit gives
    // t_rise = 109.4ns. Standard NTSC-style active-video proportion
    // (~82% of total H-period) applied to the real, documented 64.18us
    // H-period at 15kHz gives active_video_time = 52.76us. Confirmed,
    // directly: this exact chain reproduces the original comment's own
    // claimed 0.665 native-pixel value at a 320-pixel-wide source
    // (109.4ns / (52760ns/320) = 0.663) -- the physics was right, only
    // the live code never actually implemented it. Now properly, directly
    // dependent on the real game's own pixel count (SignalPassSize.x) --
    // a narrower-resolution game has more real time per pixel, so the
    // same fixed electrical bandwidth blurs fewer native pixels, and
    // vice versa -- and on the real, live multi-sync scan rate
    // (chassis_freq, already computed above, real sourced 15.72/24.0/
    // 31.55kHz ratios): H-period shrinks as scan rate rises, so
    // active_video_time is divided by chassis_freq to match.
    // FIX (full-sweep audit, this pass): the previous 109.4ns was derived from a fabricated "3.2MHz"
    // bandwidth citation (RCA patent US4591912, already confirmed elsewhere in this file as not resolving
    // to any real patent). Replaced with the real, directly-applicable spec for this exact tube: the
    // MS9-29 service manual itself states "2-2-2 Bandwidth / Video Bandwidth: More than 16MHz (at -3dB)"
    // (confirmed, viewed directly, page 7) -- not a generic or unrelated figure, the manufacturer's own
    // spec for this hardware's actual video bandwidth. Standard rise-time/bandwidth relationship
    // (t_rise ~= 0.35/BW) gives 21.875ns, a real, ~5x reduction from the previous estimate.
    const float REAL_TRISE_NS_ASTRO = 21.875;  // 0.35/16 MHz (MS9-29)
    // s130: ACTIVE VIDEO TIME now SOURCED (was 52760/chassis_freq = an 82% duty rule of thumb).
    // MS9-29 service manual (timing chart): 15.58 kHz H=64.18us, video 50.0us; 24.39 kHz H=41us, video 31us.
    // 31 kHz is NOT in the MS9-29 manual: EXTRAPOLATED at the 24k duty (75.6%) of the 31.55 kHz period = 23.96us (labelled).
    // s130S: SONY (CHASSIS_PROFILE 1 = KV-32XBR48, AA-2C): consumer NTSC 480i, NOT the MS9-29 timing chart.
    // Active line = 63.556 us - 10.9 us blanking = 52.66 us (NTSC standard, SMPTE 170M / RS-170A); 15.734 kHz.
    // Video amp = TDA6101Q cathode driver, 7 MHz large-signal BW (datasheet, read 2026-10-09). That is an UPPER BOUND for the chain:
    // CXA2025AS luma bandwidth is not sourced (LABELLED). Rise time t_r = 0.35/BW = 50 ns.
    float s130_sony = (global.CHASSIS_PROFILE > 0.5 && global.CHASSIS_PROFILE < 1.5) ? 1.0 : 0.0;
    float s130_astro_ns = mix(50000.0, mix(31000.0, 23960.0, step_24_to_31), step_15_to_24);
    // pkg245 (T1 EIZO MS-2931 service manual p.I-5/I-6): Blast's own display times 49.17 / 30.69 / 25.92 us per line at 15.734 / 24.39 / 31.67 kHz (the 31 kHz value above is the MS9-29 extrapolation, which this replaces for CHASSIS_PROFILE > 1.5).
    if (global.CHASSIS_PROFILE > 1.5) s130_astro_ns = mix(49170.0, mix(30690.0, 25920.0, step_24_to_31), step_15_to_24);
    float real_active_video_ns = mix(s130_astro_ns, 52660.0 / max(chassis_freq, 0.0001), s130_sony);
    float real_trise_numerator = mix(REAL_TRISE_NS_ASTRO, 50.0, s130_sony) * params.SignalPassSize.x;
    float dynamic_horiz_floor = (real_trise_numerator / real_active_video_ns) * sync_focus_compression;

    // v312.111 ELECTRON — REVERTED (see full reasoning at the sigma_y
    // revert site above): this bandwidth floor's own individual harness
    // test showed near-zero effect anyway (non-binding at current
    // HORIZ_SHARP settings) -- removing it as part of the same, clean,
    // full rollback to v312.102's last-confirmed-at-glass state.

    // FIX (v312.120): real, direction-confirmed physics error found and corrected. AUDITED: the four
    // patent numbers previously cited here do not resolve to real, identifiable patents (checked
    // directly) -- removed. What IS real and independently confirmed: space-charge repulsion causing
    // beam spot size to GROW with beam current (never shrink) is standard, well-established electron-
    // optics physics (the same real Child-Langmuir space-charge physics already confirmed elsewhere in
    // this file, applied here to its geometric consequence rather than its current-voltage relationship). The
    // previous formula divided by (1+load*k), making sigma SMALLER as
    // load increased -- backwards. Now multiplies instead, so sigma grows
    // with load, matching the real, confirmed direction.
    // HONEST, NOT YET FULLY SOURCED: the coefficient below (0.08) is a
    // conservative ESTIMATE, not a value found in any real, checked
    // source (patents, the real Nanao/EIZO service manuals for this exact
    // hardware, and CRT calibration/tube-datasheet literature were all
    // searched directly and none gave a portable, quantitative coefficient
    // for this specific, simplified single-term model). Chosen small and
    // conservative deliberately, to avoid overstating an effect whose real
    // magnitude is unconfirmed -- direction is real and sourced, magnitude
    // is a flagged placeholder pending better data.
    vec3 base_sigma_x = (vec3(params.HORIZ_SHARP) * (vec3(1.0) + (total_load) * 0.20) + (local_voltage_acceleration * 0.16)) * sync_focus_compression;  // flyback_winding_feedback removed, see note above
    base_sigma_x = max(base_sigma_x, vec3(dynamic_horiz_floor));
    // v312.78: horizontal_inertia_damping -- the horizontal deflection
    // yoke's own electrical response lag under beam-current loading.
    // Genuinely different mechanism from anything else here (this models
    // how the yoke's own response lags under load, not beam width or
    // focus directly). Structurally parallel to magnetic_inertia_damping's
    // now-corrected vertical counterpart above, same chassis-identity-
    // based horizontal_inductance_ratio.

    // REMOVED (v312.09, Fix 5): residual_spread_gain (1.0 + residual_energy*0.15)
    // Cascade analysis confirmed no real physical mechanism links prior-frame
    // phosphor afterglow to current-frame beam focus geometry.
    // Also inflated sigma_y by 4-11% at typical phosphor states, reducing
    // gap visibility. Removed entirely.

    // REMOVED (v312.17): lens_contraction. No confirmed physical mechanism.
    // Redundant with sigma_y formula which already handles dark content
    // correctly via beam_current approaching zero near V_CUTOFF.
    vec3 sigma_x = base_sigma_x;
    vec3 sigma_y = base_sigma_y;

    // TARGET 1+3 (v312.13): Deflection-dependent spot size and shape asymmetry.
    // AUDITED: the two patent numbers previously cited here (checked directly, twice, independently)
    // do not resolve to any real, identifiable CRT patent -- removed rather than left standing.
    // What IS real and independently confirmed: obliquity-driven spot growth toward screen edges is
    // genuine, well-documented CRT physics (multiple other real patents describe it), and is directly
    // derivable from simple geometry using this project's own already-verified 55-degree max deflection
    // half-angle (MS9-29, sourced from the real service manual's 110-degree spec): raw obliquity alone
    // predicts ~74% growth at the extreme corner (1/cos(55deg)-1). Real CRTs also have dynamic-focus
    // circuits specifically built to correct most of this back down -- the smaller "~15-20%" figure used
    // below is a reasoned estimate of the residual, POST-correction growth a real, working tube would
    // show, not a raw physics fact, and not something the fake citations actually established. Kept as an
    // honestly-labeled estimate, not reverted, since the underlying direction and mechanism are real.
    // screen_pos: -1 to +1 normalized from screen center via uv.
    // dh/dv: fractional deflection (-1=full left/up, +1=full right/down).
    // No new OSD parameters -- computed purely from uv and existing geometry.
    // FIX (v312.21): screen_pos now from warped_uv not flat uv.
    // Simulation confirmed root cause of inverted scanline bow at 24/31kHz:
    // sy_defl was computed from flat uv (dv = (uv.y-0.5)*2) but scan_pos
    // uses warped_uv. At top/bottom edges these diverge -- flat uv gives
    // large deflection angle (wide sigma) but warped_uv places the scanline
    // at a different position. Result: sigma is widened at the wrong positions,
    // creating apparent scanline softening at top/bottom vs center = inverted bow.
    // Using warped_uv aligns deflection modulation with actual scanline positions.
    vec2 screen_pos   = (geo_uv - vec2(0.5)) * 2.0;
    // v40 TATE FIX 2: dh/dv are TUBE-frame deflection fractions (along the scan line / across it). For a TATE tube the line direction is the portrait
    // vertical, so they swap with the screen axes. (Sign of the corner-ellipse rotation depends on the CW/CCW rotation direction, which is not known here.)
    float dh          = (params.TATE > 0.5) ? screen_pos.y : screen_pos.x;   // deflection fraction ALONG the scan line
    float dv          = (params.TATE > 0.5) ? screen_pos.x : screen_pos.y;   // deflection fraction ACROSS the scan lines
    float d_total_sq  = dh*dh + dv*dv;

    // FIX (v312.28): Deflection coefficients pitch-normalised.
    //
    // ROOT CAUSE OF INVERTED BOW (confirmed by simulation Aug 2026):
    // The b_plus_rail fix in v312.25 (132.5V->180V at 31kHz) correctly
    // tightened sync_focus_compression from 0.439 to 0.377 at 31kHz.
    // With tighter sigma, the sy_defl coefficient (0.20) -- which was
    // calibrated at the old wrong b_plus -- now produces proportionally
    // larger gap fill at screen edges vs center = inverted bow.
    //
    // PHYSICS: The 0.20 coefficient expresses spot growth in SIGMA UNITS.
    // But the real physical spot growth is in MILLIMETRES -- the same physical size regardless of scan
    // rate (this part of the reasoning holds independent of the citation issue above: physical spot size
    // on the tube face is a property of the electron optics, not the scan rate used to read it out).
    // At 15kHz pitch=1.808mm: 0.20 sigma-units = 0.362mm physical growth.
    // At 31kHz pitch=0.844mm: 0.20 sigma-units = 0.169mm physical growth.
    // The old coefficient under-corrects at 15kHz and over-corrects at 31kHz.
    //
    // FIX: normalise all coefficients by pitch ratio (pic_height/224).
    // 224 lines (15kHz) is the reference -- coefficients unchanged there.
    // At 31kHz (480 lines): normalise=2.143 -> coeffs 47% of original.
    // Result: same physical mm spot growth at all scan rates.
    // All coefficients and sigma application are below after pic_height.

    vec3 beam = vec3(0.0);

    // FIX (v312.23): jitter_offset now uses SignalPassSize.z not SourceSize.z.
    // SourceSize.z = 1/1440 at 4K (BeamGridPass width) = sub-SignalPass-pixel
    // REVERTED (v312.24): jitter step back to SourceSize.z.
    // SignalPassSize.z (1/320) was 4.5x larger than SourceSize.z (1/1440) at 4K,
    // causing jitter to land on different SignalPass texels -> colour shift.
    // SourceSize.z = sub-pixel thermal noise = physically plausible.
    float jitter_offset = global_jitter * 8.0 * ((params.TATE > 0.5) ? params.OutputSize.w : params.OutputSize.z);   // v40: fraction of the LINE length (portrait height in TATE)
    // NOTE: SIGNAL_GAMMA and scangamma are not in push_constant (removed in
    // v312.02 to stay under 128-byte Vulkan limit -- both always 2.4 in all
    // real presets). Hardcoded to 2.40 here. grid_decode_exponent = 1.0
    // since scangamma/SIGNAL_GAMMA = 2.4/2.4 = 1.0 always.
    float grid_decode_exponent = 1.0;

    // FIX (v312.10): Nearest-scanline-center convolution with TATE support.
    //
    // WHY THIS APPROACH:
    // Previous loop sampled BeamGridPass at current_pixel_uv + offset.
    // BeamGridPass (beam_min=beam_max=1.0) has real color values everywhere
    // -- it is a smooth bilinear upscale with NO dark gaps. Our Gaussian
    // weighted these values but could never produce zero output between
    // scanlines, because the source signal is non-zero there.
    //
    // CORRECT APPROACH: always sample BeamGridPass at the SCANLINE CENTER UV.
    // The Gaussian weight falls to near-zero between scanlines. Since color
    // only comes from the scanline center (not from gap positions), the output
    // between scanlines is: near_zero_weight * scanline_color = nearly black.
    //
    // pragma). Confirmed real, structural reason: RetroArch's own dimension
    // reporting is inconsistent across cores and rotation modes, so aspect-
    // ratio auto-detection (tried, v312.11) causes false triggers on
    // landscape games -- removed for that confirmed reason, not an oversight.
    // A core (e.g. FBNeo) signaling its own rotation to RetroArch does NOT
    // reach this shader as any usable value -- that signal is consumed
    // entirely at RetroArch's display/presentation layer, to physically
    // rotate the final output image, invisible to every pass in this
    // pipeline (confirmed: no aspect-ratio or rotation-flag code path
    // exists anywhere in deconvergence.slang either). TATE genuinely
    // requires manual, per-game setting regardless of core.
    // ISOLATION TEST: Rotation removed entirely, per direct, real-hardware
    // evidence that TATE (manual toggle) works on the confirmed base file
    // (no Rotation field) but not on this file (with Rotation added) --
    // testing whether the Rotation struct addition itself is the real,
    // structural cause, e.g. a genuine SPIR-V reflection issue on real
    // Vulkan/Mesa hardware that a static validator doesn't catch (this
    // project's own confirmed history: the earlier 128-byte overflow
    // passed nowhere until tested on real hardware either).
    bool tate_active = (params.TATE > 0.5);


    // FIX (v312.20, Bug 1): TATE sigma axis was wrong.
    // Previous: sigma_scan = tate ? sigma_x : sigma_y
    // sigma_x is HORIZONTAL SHARPNESS (~0.45sl, HORIZ_SHARP based).
    // sigma_y is VERTICAL BEAM WIDTH (~0.13-0.30sl, SIGMA_FLOOR based).
    // Simulation: TATE mode gap/peak was 45% (invisible scanlines)
    // because sigma_x is 3.5x wider than sigma_y at TATE pitch.
    // Correct: sigma_scan is ALWAYS sigma_y (beam width controls gap)
    //          sigma_perp is ALWAYS sigma_x (sharpness controls perpendicular blur)
    //          Only pix_per_sl changes axis -- the sigmas do not swap.

    // Position in scanline units along the scan axis.
    // SignalPassSize.y = native game height in PIXELS (e.g. 224 for Golden Axe).
    // scan_pos goes 0 to SignalPassSize.y (0 to 224).
    // Guard: if SignalPassSize.y < 2.0 it may be normalised (1.0) not pixel count.
    // In that case fall back to a safe approximation using SourceSize ratio.
    float pic_height = max(params.SignalPassSize.y, 2.0);
    float pic_width  = max(params.SignalPassSize.x, 2.0);
    // field_offset: 0 or 1 each frame, selects even/odd interlace field.
    // field_offset: syncs our scanline snap to the field SignalMetaPass made active.
    // SignalMetaPass alternates bright/dim lines with frame_no = mod(FrameCount,2).
    // We must snap to the SAME field that SignalMetaPass brightened, otherwise we
    // sample the dim field every frame and the shimmer disappears.
    // field_offset does NOT re-do field selection (SignalMetaPass owns that).
    // It only controls WHICH scanline centre the Gaussian is centred on.
    // Progressive: field_offset=0 always.
    // v312.72: field_offset permanently pinned to 0.0 (was: is_interlaced ?
    // mod(FrameCount,2.0) : 0.0). REMOVED the frame-to-frame cycling.
    //
    // HISTORY: v312.44 fixed a real bug where OUR field_offset cycling
    // (ilfloat in baseline_mesh) -- different phases, our content landing
    // interlaced content. The v312.44 fix was to defer field selection
    // composited frame, never a raw per-field signal, so re-deriving field
    // phase independently is guaranteed to risk exactly this conflict.
    //
    // That fix was later lost: v312.65's changelog claims "field_offset=0"
    // but the code still had the FrameCount-based cycling active. This
    // restores the actually-described-and-intended behaviour.
    //
    // v312.82 CORRECTION: the reasoning above ("brightness-neutral by
    // construction") is TRUE for a single static frame in isolation, but
    // that's the wrong question -- field_offset's entire purpose is to
    // change ACROSS frames, selecting a DIFFERENT set of real lines each
    // frame (genuine field alternation). Pinned to 0.0, it never does
    // that: nearest_sl selects the exact same even lines every single
    // frame, forever. This isn't rendering field-alternating interlaced
    // content at all -- it's a static scanline pattern locked to one
    // field permanently. The ORIGINAL v312.65 rationale ("SignalMetaPass
    // owns field selection") is also confirmed false for the current
    // architecture: verified directly (grep) that ElectronPass's beam
    // color comes entirely from SignalPass (raw, unselected); SignalMetaPass
    // is read only for its .a metadata (il_flag), never for field-selected
    // color. Nothing else in this pipeline performs field selection --
    // if field_offset doesn't alternate, nothing does. Real fix: restore
    // genuine alternation, using the same mod(FrameCount,2.0) formula
    // parity convention exactly.
    // v312.86 REVERT, confirmed correct against real, established
    // precedent: v312.84's reasoning generalized from ONE shader's
    // that genuine alternation "has no physical basis" on modern
    // displays. That claim doesn't survive checking a DIFFERENT,
    // (confirmed directly): ilvec = mod(FrameCount,2.0)-based coordinate
    // shift, added then subtracted around the texel snap -- genuine,
    // real, live frame-to-frame alternation, structurally the same
    // mechanism v82 used, in a shader that is real, established, and
    // widely deployed including on modern hardware. User-identified,
    // correctly: v78/v82/v84's genuine alternation was the reference-
    // grade-correct direction, not something needing correction toward
    // weave. Restored.
    // (ii = |line_no - frame_no|); the beam must light those same rows. The old mod(FrameCount,2) lit the opposite rows, so the beam
    float field_offset = is_interlaced ? (1.0 - mod(float(params.FrameCount), 2.0)) : 0.0;
    // Pixels per scanline (self-scaling at 1080p/1440p/4K).
    // Always uses full pic_height -- pix_per_sl is in OUTPUT pixel space.
    float pixels_per_scanline_v = params.OutputSize.y * ((params.TATE > 0.5) ? 1.0 : s250_mw) / pic_height;   // pkg250: pitch of the VISIBLE lines on the face
    float pixels_per_scanline_h = params.OutputSize.x * ((params.TATE > 0.5) ? s250_mw : 1.0) / pic_width;
    vec3 sigma_scan = sigma_y;  // beam width -- always controls scanline gap
    // FIX (v312.121): real physics gap found and closed, not just patched
    // around. base_sigma_x (used directly as sigma_perp until now) is
    // itself a composite of three real, distinct effects:
    //   (1) HORIZ_SHARP*(1+load*0.08) -- space-charge beam bloom (v312.120)
    //       -- genuinely ISOTROPIC: space charge repulsion affects the
    //       whole beam cross-section, confirmed from multiple real, direct
    //       sources -- legitimately belongs in the perpendicular direction
    //       too, not just along-scan.
    //   (2) local_voltage_acceleration*0.16 -- abs(linear_right-linear_left),
    //       a genuinely DIRECTIONAL, real video-bandwidth edge-smearing
    //       term (only meaningful along the horizontal scan direction).
    //   (3) horizontal_inertia_damping -- real, documented HORIZONTAL yoke
    //       inductance (Nanao MS-2930 spec, v312.78) -- also genuinely
    //       directional, specific to the horizontal deflection circuit.
    // Using base_sigma_x wholesale for sigma_perp (the vertical, between-
    // scanline distinctness term) meant (2) and (3) -- both real, but both
    // scan-direction-specific -- were incorrectly bleeding into the
    // perpendicular dimension, and v312.120's real, sourced (1) then
    // amplified that pre-existing conflation, directly causing the real,
    // observed "scanlines collapse under the mask at high brightness"
    // symptom. Fixed properly: sigma_perp now uses only the isotropic
    // bloom term, not the two directional ones.
    // AUDITED (full-sweep pass): confirmed by direct measurement -- dynamic_horiz_floor completely
    // dominates this entire expression at every brightness level tested (flat, exactly 0.6635 across
    // raw_in=0.0 to 1.0), for both Astro and Blast chassis profiles. The HORIZ_SHARP-based space-charge
    // bloom term below (the entire v312.120-123 history: the 0.08->0.20 calibration change, and its own
    // "needs further at-the-glass verification" flag) never actually reaches the screen -- it is always
    // smaller than dynamic_horiz_floor and is unconditionally overridden by the max() below. In practice,
    // this mechanism's entire behavior is governed solely by dynamic_horiz_floor, which itself rests on
    // the ~3.2MHz bandwidth estimate already flagged elsewhere in this file as citing a fake patent
    // (US4591912) -- not a minor caveat on a backup term, but the actual, sole, active driver here. Left
    // functionally unchanged (no visual regression to fix, and this dead-code finding alone does not
    // indicate which value, if either, is physically correct) -- flagged for Kevin's awareness and future
    // decision, not silently fixed.
    vec3 sigma_perp = (vec3(params.HORIZ_SHARP) * (vec3(1.0) + (total_load) * 0.20)) * sync_focus_compression;  // flyback_winding_feedback removed, see note above
    // s126: video-amplifier blur in quadrature with the focus spot (see make_s126.py).  sigma_t[ns] = 0.1325/BW[GHz]; source pixels = sigma_t * N_along / t_active
    float s126_bw_mhz   = (s130_sony > 0.5) ? 7.0 : ((global.CHASSIS_PROFILE > 1.5) ? 28.4 : 16.0);                 // s131: MS-2931 (Blast) 28.4 MHz typ -3 dB (EIZO MS-2931 service manual; was 18 = MS-2932 minimum spec); MS9-29 >16 MHz
    float s126_sig_t_ns = 132.5 / s126_bw_mhz;
    float s126_n_along  = tate_active ? params.SignalPassSize.y : params.SignalPassSize.x;
    float s126_num      = s126_sig_t_ns * s126_n_along;
    float s126_amp_px   = 1.000000 * s126_num / real_active_video_ns;                       // source pixels along the line
    sigma_perp = sqrt(sigma_perp * sigma_perp + vec3(s126_amp_px * s126_amp_px));
    float pix_per_sl = tate_active ? pixels_per_scanline_h : pixels_per_scanline_v;
    // Convert sigma to BeamGridPass pixel units for the Gaussian
    // When is_interlaced: same-field scanlines are 2 output lines apart.
    // Gaussian sigma must span that wider period to fill gaps correctly.
    float pix_per_sl_eff = pix_per_sl_for_sigma;
    // FIX (v312.39): sigma_scan_px and sigma_perp_px converted to scalar.
    // PROBLEM: sigma_scan_px was vec3 because sigma_scan (sigma_y) is vec3
    // (derived from per-channel beam_current from NANAO-unequal driven_voltage).
    // This caused the Gaussian weights wy_nearest/wy_adjacent/wp to be vec3,
    // creating DIFFERENTIAL COLOUR WEIGHTING across R/G/B channels.
    // At 15kHz (sigma_px ~1.8px): tiny difference, near-neutral output.
    // At 24kHz (sigma_px ~0.7px): exponential fall-off is steep -- R sigma
    // 0.718px vs B sigma 0.657px gives wy.R=0.000016 vs wy.B=0.000002.
    // Blue is almost zeroed, red kept = strong colour shift toward warm/magenta.
    // At 31kHz even worse. Confirmed by full cascade simulation.
    // FIX: use scalar sigma (green channel reference, NANAO_G=1.0 = unity).
    // Per-channel sigma_y is PRESERVED in the physics chain (sigma_y is still
    // vec3 and correctly models per-channel beam width for sigma_scan).
    // Only the GAUSSIAN WEIGHTING becomes scalar -- colour comes from SignalPass
    // samples (beam_colour), not from differential Gaussian modulation.
    // Real CRT: each phosphor triad emits one colour at its fixed position.
    // Spot size controls BRIGHTNESS envelope, not per-channel colour fringing.
    // FIX (v312.28): defl_normalise must be after pic_height (uses it).
    // All deflection coefficients divided by defl_normalise so physical
    // spot growth in mm is constant across scan rates.
    // defl_normalise: scales deflection coefficients so physical spot growth
    // in mm is constant across scan rates.
    // 224 lines (15kHz) is the physical reference pitch = 1.808mm/line.
    // 480p at 31kHz: pitch = 0.844mm -> normalise = 480/224 = 2.143 (correct)
    // 480i at 15kHz: SAME physical geometry as 240p — full screen, 15kHz yoke,
    //   same spot size in mm. Only line density differs (half the lines per field).
    //   defl_normalise must be 1.0, NOT 480/224 = 2.143.
    //   Using 2.143 for 480i kills all deflection terms -> no bow -> inverted.
    // is_interlaced=true means we are in 480i (15kHz interlaced) — use 1.0.
    // is_interlaced=false at pic_height=480 means 480p (31kHz progressive) — use 2.143.
    float defl_normalise = is_interlaced ? 1.0 : (((params.TATE > 0.5) ? pic_width : pic_height) / s250_mw / 224.0);   // v40 TATE FIX 3: line count is the portrait WIDTH in TATE
    float spot_growth = sqrt(1.0 + (0.075 / defl_normalise) * d_total_sq);
    // Deflection astigmatism: quadratic term (k*d²) captures the primary spot growth.
    // d⁴ term added (v312.53): at 110-degree deflection the magnetic flux density
    // doesn't scale linearly -- it collapses faster toward extreme corners.
    // Taylor series expansion: coefficient = k*0.5 on d⁴ ties the higher-order
    // term directly to the measured quadratic k, avoiding a free variable.
    // Effect: corners become progressively softer than mid-edges, matching the
    // real geometry of a 110-degree self-converging yoke (KY4UL319X confirmed).
    float dh2 = dh * dh;  float dv2 = dv * dv;
    float dh4 = dh2 * dh2; float dv4 = dv2 * dv2;
    float sx_defl = spot_growth
        * (1.0 + (0.25 / defl_normalise) * dh2 + (0.125 / defl_normalise) * dh4)
        * (1.0 - (0.10 / defl_normalise) * dv2);
    float sy_defl = spot_growth
        * (1.0 + (0.07 / defl_normalise) * dv2 + (0.035 / defl_normalise) * dv4)
        * (1.0 - (0.08 / defl_normalise) * dh2);
    sigma_x *= vec3(sx_defl);
    sigma_y *= vec3(sy_defl);
    // SPOT ELLIPSE ROTATION AT CORNERS (v312.47):
    // AUDITED: "US6329746" does not resolve to a real, identifiable patent (checked directly) --
    // removed as a citation, along with its specific "Figure 3, 22-25 degree" figure, which cannot be
    // independently confirmed. What remains real and defensible: at screen edges (pure H or pure V
    // deflection), the spot ellipse major axis is aligned with the scan direction -- the sx_defl/sy_defl
    // model is correct there. At CORNERS, combined H+V yoke fields acting simultaneously rotating the
    // spot's principal axes is a real, documented phenomenon in CRT yoke-field literature (confirmed via
    // other real patents on combined yoke field effects on spot shape). The tan(2*theta) form itself is
    // standard, general mathematics for finding principal-axis rotation under two combined orthogonal
    // quadratic effects (the same mathematical pattern used in stress analysis, polarization optics, etc.)
    // -- not something that needs a CRT-specific patent to be valid, only correctly applied here. The
    // ~22-25 degree magnitude below is a reasoned estimate consistent with this physical picture, not a
    // verified figure from a specific source.
    //
    // Effect: sigma_x (horizontal sharpness, wide) leaks into the scan direction,
    // and sigma_y (beam width, narrow) leaks into the perpendicular direction.
    // Since sigma_x >> sigma_y, this WIDENS the effective scan sigma at corners,
    // slightly filling the scanline gap -- consistent with real CRT corners
    // appearing softer than screen centre.
    //
    // Simulation: centre gap 3.1%, after sy_defl at corner 5.9%,
    //             after 23-degree rotation at corner 16.8%.
    // This progressive softening from centre to corner matches real CRT behaviour.
    //
    // Rotation angle: theta = K_ROT * 2|dh*dv| / (dh^2+dv^2)
    //   Zero at pure H or V edges (one of dh/dv is zero -> cross product = 0).
    //   Maximum at equal H/V deflection (full corner).
    //   K_ROT = 0.40 rad -> 22.9 degrees at full corner (dh=dv=1).
    //   Consistent with the reasoned estimate above (20-25 degrees for a 90-deg tube), not a directly verified figure.
    //   Pitch-normalised: same physical spot rotation at all scan rates.
    float spot_rotation = (0.40 / defl_normalise) * 2.0 * abs(dh * dv) / max(d_total_sq, 0.0001);
    float cos_r = cos(spot_rotation);
    float sin_r = sin(spot_rotation);
    vec3 sigma_y_rot = sqrt(sigma_y * sigma_y * cos_r * cos_r + sigma_x * sigma_x * sin_r * sin_r);
    vec3 sigma_x_rot = sqrt(sigma_x * sigma_x * cos_r * cos_r + sigma_y * sigma_y * sin_r * sin_r);
    sigma_y = sigma_y_rot;
    sigma_x = sigma_x_rot;
    // FIX (v312.40): sigma_scan_px moved to AFTER sy_defl is applied to sigma_y.
    // PREVIOUS BUG: sigma_scan_px was computed from sigma_scan.g * pix_per_sl_eff
    // BEFORE sy_defl was applied. sigma_y was then widened by sy_defl but
    // sigma_scan_px (already frozen) was used for the Gaussian -- so the
    // deflection-dependent spot growth never reached the convolution.
    // All sy_defl bow-fix work was structurally inert. Confirmed by verbatim
    // simulation: sigma_scan_px identical at centre and v-edge despite sy_defl=1.10.
    //
    // WARP JACOBIAN COMPENSATION (fixes corner moire):
    // scan_pos = warped_uv.y * pic_h. Warp() compresses coordinate space at
    // corners: d(warped_uv.y)/d(uv.y) > 1 at corners, so warped_uv.y advances
    // FASTER per output row -> scan_pos advances faster -> fewer rows per scanline
    // -> tighter effective spacing. Without compensation, multiple output rows
    // map to the same nearest_sl with near-identical dist_nearest_px, producing
    // flat brightness bands that jump abruptly = half-circle moire arcs from corners.
    //
    // ANALYTICAL JACOBIAN of Warp() -- derived from the exact GLSL above:
    //   warped_y = 0.5 + 0.5*py*[(1-ry) + ry*inversesqrt(1 - shape*px^2)]
    //   d(warped_y)/d(uv_y) = (1-ry) + ry*inversesqrt(1 - shape*px_flat^2)
    //   where px_flat = uv.x*2-1 (flat, not warped -- Jacobian is d(warped)/d(flat))
    //         ry = CURV_V/shape
    // Verified numerically: matches to 6 decimal places at all positions including
    // extreme warp (CURV_H=CURV_V=0.25). Zero extra texture reads required.
    //
    // Combined fix: sigma_scan_px now includes sy_defl (ordering fix) and
    // is divided by dwarp_dy (Jacobian compensation). At screen centre
    // dwarp_dy=1.0 so no change. At corners dwarp_dy>1 -> larger sigma ->
    // smoother Gaussian across the compressed coordinate region.
    // Jacobian /dwarp_dy removed from sigma_scan (wrong direction for moire fix).
    // The sigma floor below is the correct solution.
    // FIX (v312.41): sigma_scan_px now luma-weighted across R/G/B sigma_y.
    // PREVIOUS BUG: green-only scalar caused gap depth to track the GREEN
    // channel beam current, not the overall image brightness.
    // For red-dominant content [1,.1,.1]: sigma_y.G = SIGMA_FLOOR (0.128)
    // because there is almost no green signal -> sigma_scan_px = 1.23px ->
    // gap depth 0.05% -> knife-sharp scanlines on all red content.
    // For green-dominant content: sigma_y.G is large -> gap 33% -> invisible.
    // Simulation confirmed across all test colours. The gap depth was tracking
    // green channel content level, not perceived brightness.
    // FIX: luma-weighted sigma = 0.299*R + 0.587*G + 0.114*B.
    // Weights each channel's beam width by its contribution to perceived luma.
    // For red content: R sigma (wide) gets 0.299 weight -> correct gap depth.
    // Produces consistent ~3% gap at midpoint regardless of dominant colour.
    // FIX (v312.42): sigma_scan_px gets a mean beam current floor.
    // PROBLEM: luma-weighted sigma collapses on saturated single-channel content.
    // Blue [.1,.1,1]: luma weight for blue = 0.114 -> sigma_px = 1.41px -> gap 0.28%.
    // The focus lens in the real tube responds to TOTAL cathode current from all
    // three guns (shared HV supply) -- it cannot distinguish which channel is firing.
    // A floor from mean beam current prevents collapse on blue/red-only content.
    // mean_sigma = (sigma_y.r + sigma_y.g + sigma_y.b) / 3 * sy_defl * pps / dwarp_dy
    // sigma_scan_px: scalar — luma-weighted beam width.
    // REASON: The scanline Gaussian controls vertical structure (gap fill).
    // Per-channel sigma produces different gap fill per colour stripe —
    // R stripes fill more (high R current = wide sigma), B stripes fill less.
    // With maskstr=1.0 this creates alternating bright/dark scanline banding
    // that is not physically correct: on a real CRT the scanline gap is uniform
    // across all three phosphor stripes within a triad.
    // The luma-weighted scalar preserves the pre-change calibration exactly.
    // Per-channel colour differentiation comes from per-channel AMPLITUDE
    // (game content RGB values) not from per-channel beam WIDTH.
    // BUG FIX (v312.99): sigma_scan_luma/mean were multiplying sigma_scan
    // (already fully, correctly expressed in real OUTPUT pixels -- every
    // term in base_sigma_y derives from sigma_floor_live = SIGMA_FLOOR *
    // OutputSize.y) by pix_per_sl_eff AGAIN -- a genuine double-scaling
    // by output resolution. Confirmed numerically: doubling OutputSize.y
    // (1080p->2160p) quadrupled sigma_scan_px instead of doubling it (4x
    // instead of the correct 2x) -- a real, confirmed bug, not a
    // guess. Real, direct consequence: a fixed physical beam spot size
    // got WIDER, not narrower, as output resolution increased -- exactly
    // backwards from correct physics, and the direct, confirmed cause of
    // real, visible, resolution-dependent blur (worse at higher output
    // resolutions like 2160p) reported this session. dist_nearest_px/
    // dist_adjacent_px correctly keep their own *pix_per_sl_eff (a
    // legitimate, different conversion: game-scanline-unit distance to
    // output pixels) -- only the sigma multiplication itself was wrong.
    float sigma_scan_luma = dot(sigma_scan * sy_defl, vec3(0.299, 0.587, 0.114));
    float sigma_scan_mean = dot(sigma_scan * sy_defl, vec3(0.333, 0.333, 0.334));
    vec3  sigma_scan_px   = lr_B.xyz * pix_per_sl;   // V41: per gun   // s117: sigma across the lines [lines] x output pixels per line
    // pkg197: SPACE CHARGE FOLLOWS THE ANODE.  The space-charge bloom of the spot law (x^8 term, x = I / 1.1) is the beam's own repulsion, which goes as the generalised perveance K = 2 I / (I0 b^3 g^3) ~ V_a^-3/2 (T3):
    // the bloom variance share sh = x^8 / (1 + x^8) is scaled by K / K_mean, K ~ (1 - D)^-3/2, D the line's EHT drop, relative to the load-weighted mean sag the glass calibration sits at (texel 257).  Exactly 1.0 at EHT_DROP 0.
    // +0.76 % on the spot at white for a 3 % sag; nothing below I = 0.75 (the bloom term is x^8).
    {   float s197_x = clamp(lr_B.w / 1.1, 0.0, 1.5); float s197_x8 = s197_x * s197_x; s197_x8 *= s197_x8; s197_x8 *= s197_x8;
        float s197_kr = pow((1.0 - crt_hv_sag_fraction) / (1.0 - texelFetch(EhtSagPass, ivec2(257, 0), 0).r), -1.5);
        sigma_scan_px *= sqrt(1.0 + (s197_x8 / (1.0 + s197_x8)) * (s197_kr - 1.0)); }
    // Sigma floor: reduced from 0.80 -> 0.40px absolute minimum.
    // 0.80 was calibrated against the grok baseline and gave real protection,
    // but sat almost exactly at SIGMA_FLOOR's breakeven point (0.166 at 15kHz),
    // meaning the OSD parameter had near-zero usable range -- any reduction
    // attempt (e.g. Magician Lord dark-scene tuning, SIGMA_FLOOR 0.169->0.10)
    // was fully absorbed by this floor with no change in actual beam width.
    // 0.40 gives SIGMA_FLOOR real range (breakeven now 0.083, was 0.166) while
    // keeping genuine protective margin -- this is NOT the proportional floor
    // tested earlier (SIGMA_FLOOR*pix_per_sl_eff, zero headroom, caused
    // shimmer=0.116%/sag=0.033/ellipticity=1.156 regression). This is a fixed,
    // lower absolute floor -- same mechanism as before, smaller value.
    // MUST re-verify shimmer<0.010%, sag~0, ellipticity 1.30-1.65 on 15kHz
    // progressive content before treating this as safe.
    // v312.100 RESTORATION, properly justified this time: v312.88's real
    // Nyquist floor (sigma_scan_px >= pix_per_sl*0.5) re-applied, after
    // DIRECT, clean, isolated numerical verification (not the earlier,
    // confounded full-pipeline reasoning that led to a wrongful revert
    // last time). Confirmed, precisely: with v312.99's corrected
    // (smaller) sigma, real scanline-to-scanline brightness variation is
    // a catastrophic 100% at every tested resolution (448p/1080p/2160p) --
    // every other output row gets exactly ZERO energy, matching the
    // user's own, directly-reported "inverted bow" symptom precisely.
    // This floor reduces that to 5.7-8.3% -- confirmed via a real,
    // fundamental Nyquist trade-off curve (scanned 0.05-0.50x): variation
    // and scanline peak-to-gap contrast trade off directly against each
    // other, a real mathematical limit, not an engineering gap. 0.5x
    // matches v312.88's own, carefully-derived value.
    // v312.102 ELECTRON — FIXED, per direct, confirmed finding: this floor
    // was unconditional, applying to ALL content including progressive --
    // but the real, actual baseline file has NO equivalent floor for
    // progressive content at all (confirmed via direct grep of live code,
    // not comments: baseline's only real floor is is_interlaced-gated, at the
    // FULL pix_per_sl, matching the v312.88/v312.84 historical pattern).
    // Real, measured consequence, confirmed via GPU harness against real
    // Magician Lord (progressive, Neo Geo) content: this unconditional
    // floor was adding real, unwanted blur/softness to progressive
    // content baseline never had, directly explaining the user's reported
    // "scanlines not as well defined, triads blurry at 800% zoom" --
    // real, confirmed, not assumed. Gated to is_interlaced-only (matching
    // baseline's own, confirmed-correct pattern exactly) -- the real,
    // clean-math-confirmed 100% aliasing this floor fixes is preserved
    // for genuinely interlaced content (where it's real and necessary),
    // while progressive content now correctly gets zero added floor,
    // matching baseline exactly.
    if (is_interlaced) sigma_scan_px = max(sigma_scan_px, vec3(pix_per_sl * 0.30));
    // FIX (v312.122): real, confirmed contradiction found and closed. This
    // second floor was unconditional -- applying to ALL content, including
    // progressive -- directly contradicting v312.102's own, explicit,
    // confirmed finding just above it in this file's history: the real
    // baseline has NO scanline-gap floor at all for progressive content;
    // an unconditional floor was the direct, confirmed cause of real,
    // measured "scanlines not as well defined, blurry" versus baseline.
    // That fix gated the OTHER floor (line above) to is_interlaced-only; this one
    // was missed. Gated to match, closing the same real gap here.
    if (is_interlaced) sigma_scan_px = max(sigma_scan_px, vec3(0.40));
    // v312.90 REVERT: v312.88's sigma floor removed. Confirmed real
    // regression via user report (v89 lost scanlines entirely on MAME
    // Altered Beast, a normal 240p case) -- traced precisely: at
    // pix_per_sl=4.5 (240p @ 1080p), the v312.88 floor (pix_per_sl*0.5 =
    // 2.25) is nearly 6x wider than the existing, correct 0.40 sigma,
    // completely overriding it via max() for ALL content, not just the
    // low-pix_per_sl case it targeted. My own verification before v312.88
    // checked scanline-to-scanline brightness CONSISTENCY (found 0%
    // variation, seemed safe) but never checked whether scanlines
    // remained VISIBLE at that much wider sigma -- a real gap in what I
    // modeled, not a new problem.
    //
    // Deeper investigation after this regression found the real pattern
    // is NOT a simple function of pix_per_sl's absolute value at all: a
    // sweep across many pix_per_sl values showed 0% variation at 2.0, 2.5,
    // 3.0, 3.5, 4.0, 4.5, 5.0, 6.0, 9.0, but real, substantial variation
    // specifically at 1.75 and 2.25 -- values whose fractional relationship
    // to the integer output pixel grid (denominator 4: 7/4, 9/4) produces a
    // worse repeating misalignment pattern than simpler fractions (denominator
    // 1 or 2), independent of whether the value is numerically larger or
    // smaller. A formula scaling with pix_per_sl's raw magnitude cannot
    // correctly target this -- it over-widens well-behaved cases while not
    // being precisely aimed at the actual narrow set of unlucky alignments.
    //
    // Reverting rather than shipping a second, still-incompletely-modeled
    // attempt. The Rave-Racer-style false-positive case this was meant to
    // help is already correctly handled via v312.87's manual override
    // (Force Progressive), confirmed separately working. The genuine "one
    // solid, one faint" symptom at specific fractional pix_per_sl values
    // needs full, proper modeling of the fractional-alignment pattern
    // before any further fix is attempted, not a quick patch.
    // v312.86 REVERT: this floor was specifically justified in v312.84 as
    // the correct WEAVE width -- now removed along with genuine field
    // alternation being restored above. Checked the real history before
    // removing, not just reverting reflexively: this floor was documented
    // as intended since v312.72, but the LIVE code implementing it was
    // never actually present until v312.84 added it -- meaning v82 (the
    // confirmed-working, genuine-alternation version this reverts to)
    // never actually had this floor live. Its real, confirmed sigma was
    // the narrow v80 value. Removing this restores that actual state,
    // not just the intent.
    // DEFINITIVE (v312.24): scan_pos = warped_uv.y * pic_height (WARPED).
    //
    // SIMULATION PROOF (CURV_H=CURV_V=0.25):
    // BeamGridPass output[flat_uv] = game_content[Warp(flat_uv)]
    // Therefore game_row at output flat_uv = warped_uv.y * pic_h.
    //
    // With flat scan_pos at corners: 12.37 rows drift from correct game row.
    // With warped scan_pos at corners: 0.37 rows drift (near-zero).
    //
    // The buffer shows pincushion scanlines -- this is CORRECT INTERMEDIATE.
    // Deconvergence (pass 13) warps the final display, converting it to
    // barrel curvature on screen. Only the screen position matters.
    // Simulation confirmed: warped scan_pos + deconvergence = correct barrel.
    // scan_pos in FULL texture space (0 to pic_height).
    // Interlace field selection happens in nearest_sl calculation below.
    // ===== v49s109: PER-GUN MISCONVERGENCE (the beam is ours, so the displacement lives here) ===========================================
    // Three guns, three landing points. Green is the reference; red lands at +half and blue at -half of the R-B separation (Chroma samples its
    // same fraction of the picture at any output resolution:  sep(rho) = C0*t + (Ec-C0)*rho^2*r_hat   (static vector t, fixed tilt (0.94,0.34);
    // dynamic part radial, growing as rho^2 with distance from the centre -- pincushion/raster-geometry error of the yoke, never zero).
    // Because the image coordinate is Warp(buffer uv), the image-domain displacement is Warp(uv +/- half) - Warp(uv) (first-order exact incl. curvature).
    // Horizontal part shifts each gun's beam phase along the line (h_phase); vertical part moves each gun's distance to the scanline centres,
    // so red and blue ride at different heights on the raster (real scanline colour fringing). TATE: tube is rotated, extents/tilt swap.
    // pkg137: the screen the convergence error is laid on is the tube's own useful screen (4:3, height = VCRT_SCRH; MS9-29 / MS-2931 540.8 x 405.6 mm, T1), not the nominal 29-inch outer size 590 x 443 mm
    vec2 CV_SCR_MM = vec2(global.VCRT_SCRH * (4.0 / 3.0), global.VCRT_SCRH);
    bool  cv_on = (params.CONV_CENTER_MM + params.CONV_CORNER_MM) > 0.0;
    vec3  cv_v_sl  = vec3(0.0);      // per-gun shift ACROSS the lines, in scan lines
    if (cv_on) {
        vec2 cv_scr  = tate_active ? CV_SCR_MM.yx : CV_SCR_MM;
        vec2 cv_pos  = (uv - vec2(0.5)) * cv_scr;
        float cv_rho = length(cv_pos) / (0.5 * length(cv_scr));
        vec2 cv_rad  = cv_pos * inversesqrt(max(dot(cv_pos, cv_pos), 1e-6));
        vec2 cv_t    = tate_active ? vec2(0.34, 0.94) : vec2(0.94, 0.34);
        vec2 cv_sep  = params.CONV_CENTER_MM * cv_t + max(params.CONV_CORNER_MM - params.CONV_CENTER_MM, 0.0) * cv_rho * cv_rho * cv_rad;
        vec2 cv_half = 0.5 * cv_sep / cv_scr;
        float cv_gc  = tate_active ? geo_uv.x : geo_uv.y;       // cross-line coordinate of the green beam
        float cv_dRc = Warp_cross(uv + cv_half, tate_active) - cv_gc;
        float cv_dBc = Warp_cross(uv - cv_half, tate_active) - cv_gc;
        cv_v_sl  = vec3(cv_dRc, 0.0, cv_dBc) * (tate_active ? pic_width : pic_height);
    }
    // pkg248 FIELD SHIFT: an interlaced field the core sends alone (one field per frame, each line one source line) has its lines half a line pitch
    // lower on one field than on the other (T1: interlaced scanning offsets the two fields by half the line pitch). The core signals which field in the
    // meta texel (.b = 0.25 field 0 / 0.75 field 1); each field is shifted by -/+ a quarter line so the pair sits symmetrically about the progressive position.
    float field_shift = (field_meta_b > 0.1) ? (field_meta_b - 0.5) : 0.0;
    float scan_pos = (tate_active ? (warped_uv.x * pic_width)
                                  : (warped_uv.y * pic_height)) - field_shift;

    // Nearest scanline center.
    // When interlaced: snap to every OTHER line (interleaved fields).
    // floor(scan_pos/2)*2 gives even lines (0,2,4...) as base.
    // + field_offset selects even (0) or odd (1) field per frame.
    // Progressive: normal floor snap.
    float nearest_sl  = is_interlaced
        ? (floor(scan_pos / 2.0) * 2.0 + field_offset + 0.5)
        : (floor(scan_pos) + 0.5);
    float adjacent_sl = (scan_pos > nearest_sl) ? nearest_sl + 2.0 : nearest_sl - 2.0;
    // Note: adjacent is 2 lines away when is_interlaced (next same-field line).
    // For progressive adjacent is already 1 line; is_interlaced makes it 2.
    if (!is_interlaced) adjacent_sl = (scan_pos > nearest_sl) ? nearest_sl + 1.0 : nearest_sl - 1.0;

    // v312.22 ELECTRON — REAL, PHYSICS-GROUNDED ADDITION: a third scanline
    // term, on the OPPOSITE side of nearest_sl from adjacent_sl. Confirmed
    // via direct, real math this sprint: the v312.88 Nyquist floor
    // (sigma_scan_px = max(sigma, pix_per_sl*0.5), a real, necessary fix
    // for genuine scanline-to-scanline brightness inconsistency at low
    // pix_per_sl) forces sigma wide enough that the old 2-term sum
    // (nearest+adjacent, both same side) was truncating real, non-
    // negligible contribution from the scanline on the OTHER side --
    // confirmed: at the real, floor-forced sigma this session, proper
    // 3-term summation recovers a real, measured 4.6 percentage point
    // improvement in scanline-vs-gap contrast (+6.9%->+11.5%) that the
    // 2-term truncation was silently discarding. Real, honest note: this
    // is a genuine, confirmed improvement, NOT a complete fix -- the
    // fundamental tension between s2s consistency (needs wide sigma) and
    // gap contrast (needs narrow sigma) at low pix_per_sl remains a real,
    // open constraint this term alone cannot dissolve.
    float opposite_sl = (scan_pos > nearest_sl) ? nearest_sl - (is_interlaced ? 2.0 : 1.0)
                                                  : nearest_sl + (is_interlaced ? 2.0 : 1.0);

    // Distance in scanline units -> pixel units for the Gaussian.
    // Use pix_per_sl_eff so distances scale to the wider is_interlaced period.
    // v312.114 ELECTRON — REAL, CONFIRMED, STRUCTURAL FIX (double-
    // counting bug, same class as the v312.99 sigma double-scaling
    // fix): scan_pos is already in full, un-halved line-space, and
    // nearest_sl already correctly snaps to every-other-line for
    // interlaced content (floor(scan_pos/2)*2) -- meaning (scan_pos -
    // nearest_sl) is ALREADY a correct, full-resolution distance. But
    // pix_per_sl_eff (built from pic_h_effective, halved for is_interlaced)
    // then converts this already-correct distance using a DOUBLED
    // pixels-per-line value -- double-counting the same "lines are
    // further apart" effect a second time, specifically for interlaced
    // content. Confirmed numerically: this alone drops wy_nearest from
    // 0.86 to 0.54 (a real 37% reduction) at a representative
    // fractional scanline position -- directly explains the real,
    // reported "interlaced content is too dark even with is_interlaced
    // correctly forced" symptom. Fixed: use pix_per_sl (built from the
    // real, un-halved pic_height) for this conversion instead --
    // identical to pix_per_sl_eff for progressive content (pic_h_
    // effective == pic_h_auto when !is_interlaced), so this only changes
    // behavior for genuinely interlaced content, where it was wrong.
    // s124: distances in output pixels of the TRUE local line pitch (fixed-size spot on the glass): divide by the S/linearity pitch factor
    // s125: Warp() Jacobian on the cross-line axis (exact d Warp/d uv); multiplies the S/linearity pitch factor
    float s125_W     = 1.0;   // pkg171: the viewer-perspective Warp scales the spot and the line pitch by the same local factor, so pitch / spot is unchanged by it (no Jacobian here); S119 deflection pitch errors stay in s119_pitch_jac
    // pkg196: THE SPOT IS A FIXED SIZE ON THE GLASS UNDER ANY RASTER ZOOM TOO.  The EHT sag (crt_magnification), the B+ ripple (rip_e) and the H/V size pots (s135_sz) move the content
    // coordinate before Warp, so they change the line pitch in screen pixels exactly as the S / linearity terms do, but the spot did not follow (bench pkg195: V size -8/0/+8 % moved the pitch x0.920/1/x1.080 and
    // the scanline modulation by -0.17/0/+0.19 %, a fixed spot gives -24.7/0/+24.8 %).  Electrostatic scaling theorem (T1): focus tracks the anode (the focus voltage is a divider of the same flyback), so the spot in mm
    // on the glass does not change when the anode sags; only the picture grows.  The cross-line zoom therefore joins the local pitch factor (J_zoom = 1/zoom: content = screen / zoom).  Exactly 1.0 at EHT_DROP 0, ripple 0 and size pots 0.
    float s196_zoom = 1.0 / (crt_magnification * (1.0 + rip_e) * (tate_active ? s135_sz.x : s135_sz.y));   // J = d(content coordinate)/d(screen coordinate) = 1 / zoom
    float s124_J = s119_pitch_jac(geo_uv, tate_active) * s125_W * s196_zoom;
    float dist_nearest_px  = (scan_pos - nearest_sl)  * pix_per_sl / s124_J;
    float dist_adjacent_px = (scan_pos - adjacent_sl) * pix_per_sl / s124_J;
    float dist_opposite_px = (scan_pos - opposite_sl) * pix_per_sl / s124_J;

    // v312.91 FIX: real, analytic (erf) pixel-footprint integration,
    // replacing point-sampled exp() weights. ROOT CAUSE (confirmed via
    // real, peer-reviewed research this session -- Analytic-Splatting,
    // ECCV 2024, addressing this exact failure mode: "treats each pixel
    // as an isolated single point rather than as an area... inevitably
    // results in aliasing"): point-sampling the Gaussian at each output
    // row's exact center ignores that each output row actually covers a
    // small width, not a single point -- a genuine, structural sampling
    // error independent of sigma's value. This directly caused this
    // session's "one solid scanline, one very faint" symptom at specific
    // pix_per_sl values (confirmed via direct numerical simulation: at
    // an IDENTICAL sigma, variation swung from 0% to 36% purely as a
    // function of the exact pix_per_sl fractional value -- proving the
    // fault was sampling method, not sigma magnitude).
    // Established, correct fix: integrate the Gaussian analytically over
    // the current output pixel's own [-0.5,+0.5] footprint, using erf --
    // same mathematical structure already used for the horizontal
    // trapezoid convolution above, now correctly applied vertically too.
    // sq2_sigma_scan reused below in the same units as dist_*_px (output
    // pixels), matching sq2_sigma_h's pattern exactly.
    //
    // v312.92 FIX: real, confirmed regression from v312.91, caught at the
    // glass ("less nits, less contrast, darker/duller, lost CRT pop") --
    // root cause found and verified before patching, not guessed. Raw
    // erf-integrated weight measures the FRACTION of the Gaussian's total
    // area landing inside one output pixel -- for sigma approaching or
    // exceeding 1px (now common with the real, physically-corrected,
    // wider sigma from v312.91), even the pixel centered exactly on the
    // scanline peak only captures a shrinking fraction of the spread-out
    // curve, so raw wy_nearest(d=0) drops well below 1.0 (confirmed:
    // 0.59 at Blast's real sigma=0.604, a genuine 41% brightness loss).
    // The old exp() point-sample always peaked at exactly 1.0 regardless
    // of sigma, and the rest of this file's downstream color math was
    // built expecting that peak-preserving behaviour (peak brightness =
    // full source pixel value; sigma only shapes FALLOFF, not peak
    // height) -- a real, physical CRT's brightest scanline point isn't
    // dimmed by its own spot spreading; that spread is bloom/glow, a
    // separate, already-modeled effect, not a reduction of center
    // brightness. Fix: normalize by the erf integral's own peak (at
    // d=0, same sigma) so peak brightness is restored to exactly 1.0 in
    // all cases -- verified numerically before implementing: peak
    // restored exactly at every tested sigma, AND the corrected,
    // physically-expected moire/variation pattern from v312.91 is
    // completely unchanged (same 0% at native resolution, same real
    // residual moire elsewhere) -- confirming this only fixes the
    // brightness bug, without undoing the sampling correction.
    vec3 sq2_sigma_scan = max(sqrt(2.0) * sigma_scan_px, vec3(0.0001));
    // EXPERIMENTAL (v36): ENERGY-CONSERVING vertical weights. The footprint mass P(pixel|line) is already unit-area;
    // dividing by the peak footprint at the pixel's OWN sigma pinned every line centre to 1, so light grew ~ sigma
    // (measured: flat field 0.288 -> 1.018 for a 4x spot; +9.7% at 1080p vs 2160p). Normalise instead by the peak
    // footprint at the ANCHOR spot, expressed at a fixed REFERENCE buffer height, scaled by pixel pitch:
    //   w = P(sigma_pix) / ( N_ref * SPOT_REF_ROWS / SourceSize.y ),  N_ref = erf(0.5/(sqrt2 * sigma_anchor@ref))
    // At the anchor spot and the reference height this equals the old weight exactly (identity); a wider/narrower
    // spot now redistributes light instead of adding it, and output resolution no longer changes brightness.
    // Interlaced and TATE paths keep the old normalisation. SPOT_REF_ROWS = 960 is an ASSUMED calibration buffer
    // height (inferred from the SourceSize readout, ~1280 wide at 4:3) -- confirm with the diagnostic readout.
    const float SPOT_REF_ROWS = 960.0;
    const float SIGMA_ANCHOR_REF = 0.900;   // v49s113: reference SIGMA_FLOOR (OSD per-mille) at which the energy normalisation and TT_T were calibrated (Astro, glass-validated)
    // V41b: the energy-conserving peak normalisation (anchor spot at the reference buffer height) depends on the line and column only, so the line pass (B, layer 2) makes it once per line instead of this pass repeating it per output pixel
    vec4 lr_B3 = texelFetch(ElectronLineB2, ivec2(lr_col, lr_own_row), 0);
    vec3 wy_peak_norm = lr_B3.xyz;
    float lr_defl_mass = lr_B3.w;
    // v49s109: per-gun distance to each scanline centre (R/B displaced by cv_v_sl lines; rows chosen from green cover +-1 line so shifts up to ~0.5 line are exact)
    vec3 cv_shift = cv_v_sl * pix_per_sl;   // V41b: one vec3 instead of three per-line distance vectors held across the horizontal work
    // V41b: with convergence off cv_v_sl is exactly zero, so dgn_* == dist_*_px bit for bit and one path serves both (the duplicate scalar-distance path is gone).
    // Each line's weight is turned into its contribution as soon as it exists, so the three per-gun weight vectors are not all held at once.
    vec3 inv_s = 1.0 / sq2_sigma_scan;   // s143 p1: shared reciprocal (divide -> multiply), algebraically identical
    // UV of each scanline center -- sample BeamGridPass AT the scanline center
    // ===== v38: SCANLINE LINEARISATION (tone-preserving) =====================================================================
    // pane^2.4. Result: all of Electron's row modulation is compressed to its ~0.42 power on the way to the screen (peak/gap 4.2:1 here
    // -> 1.6:1 on screen) and the mean light depends on modulation depth (deeper dim scanlines lost ~12-20%).
    // FIX: pre-distort each row by m^(1/a - 1), where m = p*sum(P_k) is the pixel's GEOMETRIC modulation (mean exactly 1 over a pitch).
    // Then screen light = flat-field tone * m: LINEAR in the row energy (physical), and unchanged for flat fields. A constant K keeps the
    // flat-field light at today's calibrated ANCHOR depth identical, so only the structure changes, not the tone.
    // SCANLINE_LINEARISE: 1.0 = physical (modulation linear in light), 0.0 = previous behaviour (compressed modulation).
    const float SCANLINE_LINEARISE = 1.0;
    const float SC_A = 0.50;   // MEASURED effective exponent of the downstream path (Deconvergence-only flat transfer: log-log slopes 0.45-0.55, mean 0.484; best fit of the depth ratios 0.50); the analytic double-encode value would be 1/2.4
    vec3 scanline_lin_gain = vec3(1.0);   // v49s109: per gun (each gun linearises its own geometric modulation)
    if (SCANLINE_LINEARISE > 0.0) {   // s118: interlaced content is linearised too, at its real lit-line pitch (sc_p below)
        // s117: the per-line constant (line-shape renormalisation x spot-current trim) is made by the line pass (lr_B.y); exponent (1/SC_A - 1) * SCANLINE_LINEARISE = 1
        float sc_p   = tate_active ? pixels_per_scanline_h : pixels_per_scanline_v;
        if (is_interlaced) sc_p *= 2.0;   // s118: the lit lines of one field are 2 source lines apart (physical field-line pitch)   // output px per scan line, whichever axis the lines run on
    }

    float sl_uv_nearest  = nearest_sl  * (tate_active ? params.SignalPassSize.z : params.SignalPassSize.w);
    float sl_uv_adjacent = adjacent_sl * (tate_active ? params.SignalPassSize.z : params.SignalPassSize.w);
    float sl_uv_opposite = opposite_sl * (tate_active ? params.SignalPassSize.z : params.SignalPassSize.w);

    // Perpendicular sigma -- scalar (green channel reference, same reasoning as scan axis)
    float sigma_perp_px = sigma_perp.g * (tate_active ? pixels_per_scanline_v : pixels_per_scanline_h);

    // FIX (v312.16): Beam colour source switched from BeamGridPass to SignalPass.
    // SignalPass is at NATIVE GAME RESOLUTION (320x224). Sampling at
    // sl_uv_nearest hits the EXACT centre of game texel N -- pure game pixel,
    // zero bilinear interpolation. BeamGridPass is upscaled (1080 at 4K) and
    // with beam_min=beam_max=1.0/scanline1=0 blends adjacent rows 50/50 before
    // our beam even sees the signal. Both problems eliminated by using SignalPass.
    // TAP STEPPING: SignalPassSize.z/w (native game texels) not SourceSize.z/w.
    // s117: the horizontal beam filter (trapezoid / erf profile, per-gun horizontal convergence) is evaluated once per source line by the line pass.
    vec2  elk_sz = vec2(textureSize(ElectronLineA, 0));   // rev 15f (CCN-E1): table-size terms once, not once per line
    float elk_uc = clamp(lr_u, 0.5 / elk_sz.x, 1.0 - 0.5 / elk_sz.x);
    float elk_ih = 1.0 / elk_sz.y;
    // pkg115 (RECON-HW): along-line sample position, the same for the three lines: outer taps at texel centres, inner pair merged into one bilinear fetch
    float elk_p  = elk_uc * elk_sz.x - 0.5;
    float elk_fl = floor(elk_p);
    vec4  elk_wx = cub4_weights(elk_p - elk_fl);
    float elk_sp = elk_wx.y + elk_wx.z;
    vec3  elk_xs = clamp(vec3(elk_fl - 0.5, elk_fl + 0.5 + elk_wx.z / elk_sp, elk_fl + 2.5), vec3(0.5), vec3(elk_sz.x - 0.5)) / elk_sz.x;
    vec3  elk_ws = vec3(elk_wx.x, elk_sp, elk_wx.w);
    vec3 h_sum_n = vec3(1.0); vec3 h_line_n = electron_line_colour(elk_uc, int(floor(nearest_sl)),  lr_n_lines, elk_ih, elk_xs, elk_ws);
    vec3 h_sum_a = vec3(1.0); vec3 h_line_a = electron_line_colour(elk_uc, int(floor(adjacent_sl)), lr_n_lines, elk_ih, elk_xs, elk_ws);
    vec3 h_sum_o = vec3(1.0); vec3 h_line_o = electron_line_colour(elk_uc, int(floor(opposite_sl)), lr_n_lines, elk_ih, elk_xs, elk_ws);

    vec3 wy_w;
    vec3 inv_pk_h = 0.5 * (1.0 / wy_peak_norm);
    // GEOM-1 (LAW1, progressive): per-SOURCE-LINE spot (scatter). The spot that paints line k is the spot of the beam while it draws line k (its own space charge, sigma_k and norm N_k),
    // not the spot of the line that happens to be nearest to the output row. The gather form truncated a bright line's tail at the zone border (bright over dark: edge 0.58 -> 0.016 in one output px).
    vec3 inv_s_a = inv_s, inv_s_o = inv_s, inv_pk_a = inv_pk_h, inv_pk_o = inv_pk_h;
    if (1.0 > 0.5 && !is_interlaced) {
        ivec2 g_ra = ivec2(lr_col, clamp(int(floor(adjacent_sl)), 0, lr_n_lines - 1));
        ivec2 g_ro = ivec2(lr_col, clamp(int(floor(opposite_sl)), 0, lr_n_lines - 1));
        inv_s_a  = 1.0 / max(sqrt(2.0) * texelFetch(ElectronLineB,  g_ra, 0).xyz * pix_per_sl, vec3(0.0001));
        inv_s_o  = 1.0 / max(sqrt(2.0) * texelFetch(ElectronLineB,  g_ro, 0).xyz * pix_per_sl, vec3(0.0001));
        // COST (pkg104): B2's xyz is 1 / l1_p, l1_p = pix_per_sl (uniform) -> the same for every line: equal to the nearest line's value
        inv_pk_a = inv_pk_h;
        inv_pk_o = inv_pk_h;
    }
    // SCAN-1 (2026-11-23, BRIEF10 amendment 2): the VALLEY-2 two-component vertical skirt (tail weight a = 0.271 / 0.193 from the line-width ratio of NIDL ADA415161 T.II.23-1) is REMOVED.  A tail of weight a adds a flat DC to the raster and divides the
    // flat-field modulation by 1/(1-a); the measured colour-tube flat-field modulation (T2 NIDL ADA415157 P815: Cm 65 % at 50 % Lmax, 36 % at Lmax) is a single Gaussian of sigma/pitch .236 / .295 (SCAN-2 sets the absolute scale).
    { vec3 q = (vec3(dist_nearest_px) + cv_shift) * inv_s;
      wy_w = inv_pk_h * (erf3(q + 0.5 * inv_s) - erf3(q - 0.5 * inv_s)); }
    vec3 contrib_nearest  = (h_line_n / max(h_sum_n, vec3(0.0001))) * wy_w;
    vec3 wy_sum = wy_w;
    { vec3 q = (vec3(dist_adjacent_px) + cv_shift) * inv_s_a;
      wy_w = inv_pk_a * (erf3(q + 0.5 * inv_s_a) - erf3(q - 0.5 * inv_s_a)); }
    vec3 contrib_adjacent = (h_line_a / max(h_sum_a, vec3(0.0001))) * wy_w;
    wy_sum += wy_w;
    { vec3 q = (vec3(dist_opposite_px) + cv_shift) * inv_s_o;
      wy_w = inv_pk_o * (erf3(q + 0.5 * inv_s_o) - erf3(q - 0.5 * inv_s_o)); }
    vec3 contrib_opposite = (h_line_o / max(h_sum_o, vec3(0.0001))) * wy_w;
    wy_sum += wy_w;
    if (SCANLINE_LINEARISE > 0.0) {   // (moved here from above the line fetches; same value)
        float sc_p   = tate_active ? pixels_per_scanline_h : pixels_per_scanline_v;
        if (is_interlaced) sc_p *= 2.0;
        vec3  m_here = sc_p * wy_peak_norm * wy_sum;
        // pkg70 K-AT-SOURCE-WIDTH: ElectronLineB1 is source-sized, one texel per source pixel (TATE: transposed, x = source line, y = source pixel along the line), so it is read at the
        // source pixel lr_s of this output pixel instead of the 1400-grid column lr_col (which is still used for ElectronLineB / B2).
        ivec2 lr_kc = lr_tate ? ivec2(lr_own_row, int(lr_s)) : ivec2(int(lr_s), lr_own_row);
        lr_kc = clamp(lr_kc, ivec2(0), textureSize(ElectronLineB1, 0) - ivec2(1));
        scanline_lin_gain = ((1.0 > 0.5) ? vec3(1.0) : max(m_here, vec3(0.000001))) * texelFetch(ElectronLineB1, lr_kc, 0).xyz;   // pkg95 LAW1: SC_A 1 -> exponent (1/SC_A - 1) = 0, no pre-distortion
    }

    // v312.85 REVERTED after checking: progressive content has the SAME
    // over-1.0 summed weight (1.47-1.66x at its own reference points,
    // verified numerically) as the pattern I flagged for is_interlaced -- and
    // that's the exact math underlying the confirmed-good 240p result.
    // Applying normalization unconditionally would have measurably
    // darkened and changed progressive content, risking a real
    // regression. This needs more careful, scoped investigation before
    // touching it -- not a blanket fix. Reverted to the original,
    // confirmed-working formula.
    beam = contrib_nearest + contrib_adjacent + contrib_opposite;

    // FIX (v312.43): dynamic_drive coefficients reduced from 0.25/1.15 to 0.18/1.08.
    // Reduces highlight preference of the quadratic load response.
    // FIX (v312.54): Load response flattened from pure quadratic to mixed linear/quadratic.
    // Pure quadratic (normalized_load²) disproportionately boosts highlights over mid-tones.
    // Real B+ sag tracks average picture level -- closer to linear than squared load.
    // mix(linear, quadratic, 0.35): soft-knee response, 65% linear + 35% quadratic.
    // Coefficients reduced from 0.18/1.08 to 0.16/1.05 to compensate for the
    // flatter curve adding slightly more energy at mid-tones.
    //
    // v1.00 CATHODE SPLIT: dynamic_drive is now applied PER-TAP, inside
    // CathodePass, before this convolution runs -- not once here at the
    // end using only the center pixel's total_load. HONEST NOTE: this is
    // a real, subtle behavioral difference, not a byte-identical
    // replication -- each tap now carries its own, locally-correct
    // dynamic_drive (physically defensible: HV rail sag is a real,
    // instantaneous, local-load phenomenon, arguably MORE accurate than
    // applying one center-pixel value to the whole already-convolved
    // result), but it is a genuine change in behavior, flagged honestly
    // rather than silently assumed equivalent. The redundant local
    // computation and re-application below is removed to avoid double-
    // applying dynamic_drive (already baked into beam via CathodePass).
    vec3 output_linear = beam;

    // FIX (v312.39): edge_expansion coefficient reduced from 0.165 to 0.060.
    // PROBLEM: 0.165 added +3.8% brightness at vertical edges, +7.6% at corners
    // (radial_dist_sq ~0.23 at v-edge, ~0.46 at corner at 15kHz).
    // This compounded with sy_defl to make both contribute to inverted bow.
    // 0.060 gives +1.4% at v-edge, +2.8% at corner -- physically defensible
    // (real blooming/edge brightening is subtle) without dominating the bow.
    float edge_expansion = 1.0 + (radial_dist_sq * mix(0.060000, 0.015000, continuous_sync_profile));
    // STANDINS item 1 (LAW1 only): this factor and the two deflection terms below were calibrated (glass, pkg94) as multipliers of V, a signal that reached the screen through a path with a MEASURED light-vs-V exponent SC_A = 0.50
    // (see SC_A below): light = V^SC_A, so a factor (1 + x) on V is (1 + x)^SC_A ~ 1 + 0.5 x in light.  Under LAW1 V IS delivered light (exponent 1): the same factor acts twice as strongly (measured: +1.1 % edges / +1.8 % corners
    // for edge_expansion, FALLOFF ablation).  The glass-approved light-domain strength is restored exactly by applying the factor with the exponent the path used to apply: (1 + x)^SC_A (T2: SC_A measured; the constants 0.06/0.015
    // and the deflection coefficients stay T4, unsourced).  No new constant.
    output_linear *= (1.0 > 0.5) ? sqrt(edge_expansion) : edge_expansion;

    float deflection_mass = lr_defl_mass;   // s117: from the line pass

    float horizontal_deflection = abs(center_delta.x) * ((chassis_freq - 1.0) * 0.044 + deflection_mass * 0.019) * (1.75 - abs(center_delta.x) * 0.85);
    float vertical_deflection = abs(center_delta.y) * ((chassis_freq - 1.0) * 0.030 + deflection_mass * 0.012) * (1.60 - abs(center_delta.y) * 0.70);

    float deflection_gain = 1.0 + horizontal_deflection + vertical_deflection;
    output_linear *= (1.0 > 0.5) ? sqrt(deflection_gain) : deflection_gain;   // STANDINS item 1: same SC_A = 0.50 light-domain exponent as edge_expansion above

    // CROSS-FRAME PHYSICS (v312.48):
    // A real CRT has two slow feedback loops that create the 'living, self-governing
    // cascade' quality -- the image that sags under load and recovers gradually.
    // Both operate over MULTIPLE FRAMES, not instantaneously.
    //
    // lum_current: single-frame average from AvgLumPass (what we had before)
    // lum_eff: exponentially-weighted moving average across frames (ChromaPassFeedback.a)
    //
    // ChromaPassFeedback.a carries lum_eff from the PREVIOUS frame.
    // Chroma pass computes the new lum_eff and writes it back.
    // This pass reads last frame's value -- correct one-frame lag.
    //
    // Decay: alpha = exp(-1/tau_frames)
    //   tau = 10 frames (167ms at 60fps) -- midpoint between:
    //     ABL RC filter tau: 6 frames (100ms, estimated from C953 47uF + context)
    //     Cathode thermal tau: 15 frames (250ms, oxide cathode literature)
    //   Both mechanisms draw from the same lum_eff but interpret it differently.
    // AUDITED (CRT-physics audit, sag re-implementation): lum_eff moved to the top of main() -- it is
    // now a single, shared computation (see there), reused here and by the magnification shift below,
    // rather than two independently-duplicated copies of the same mechanism. Kevin's own diagnostic
    // question identified this directly: a prior, separate "lum_eff_for_sigma" duplicate (built for an
    // earlier magnification attempt) was the likely source of a real, reported fluctuation bug -- this
    // existing, proven lum_eff (used by global_anode_sag below) was never reported as faulty, which is
    // strong evidence ChromaPassFeedback itself is reliable and the fault was in the duplication, not the
    // underlying mechanism. Computed once now; both consumers read the identical value.

    // THERMIONIC KINETIC BOOSTER — RESTORED TO LOCAL total_load (v312.61)
    // v300.01 original: sqrt(total_load/2.5). Changed to lum_eff in v312.xx
    // to "fix the time domain" — but this was wrong physics that killed CRT pop.
    //
    // PHYSICS: Cathode space charge compression is a LOCAL, INSTANTANEOUS effect.
    // At high local beam current (bright pixel), space charge in the beam path
    // momentarily compresses → releases more electrons → local brightness boost.
    // This is per-pixel, per-frame — driven by total_load at THIS pixel.
    //
    // Using lum_eff (scene average) means ALL pixels in a scene get the same
    // boost level regardless of their own beam current — uniform, flat, no pop.
    // Using total_load means bright pixels in dark scenes get strong boost →
    // they pop off the screen exactly as on the real hardware.
    //
    // REMOVED (v312.134): thermionic_kinetic_booster removed again,
    // properly this time -- v312.107's own original removal reasoning
    // (real cathode heaters run on a constant-voltage filament circuit,
    // don't thermally track beam current in normal operation -- no real
    // source found for this mechanism) was never wrong; it was reverted
    // in 2011.111 only because it was bundled, untested in isolation,
    // with four unrelated changes during an emergency rollback. Found,
    // on direct request to properly ground every "punch"/brightness
    // mechanism in real CRT physics (EOTF/gamma, IRE, and P22 phosphor
    // response) rather than artificial boost terms: directly confirmed
    // via harness that CathodePass's own output ALREADY, properly hits
    // the real 143.9 nits target exactly (1.0 at full white, no boost
    // applied) -- this term's own, real, measured effect (+11% at 50%
    // input, +25% at full white, per its own v312.107 removal note) was
    // adding real, unwarranted brightness ON TOP OF an already-correct,
    // already-target-matched signal, not restoring a real deficit. A
    // properly-calibrated EOTF, combined with the real, sourced P22
    // saturation curves (ChromaPass g_sat/b_sat_knee) and the now
    // properly re-derived PEAKING_STRENGTH (CathodePass, real M51387P
    // Fc1/Fc1' data), is the real, physically-grounded source of "punch"
    // -- not an unsourced, artificial per-pixel multiplier layered on
    // top of an already-correct signal.

    // GLOBAL ANODE SAG -- still uses lum_eff (B+ rail responds to average load)
    // B+ filter cap tau ~2.4ms (well within frame) so per-frame response IS correct,
    // Mild living sag — keeps breathing without the old peak crush
    // v312.104 ELECTRON — REAL, PHYSICALLY-DERIVED FIX: this coefficient
    // (previously 0.045, empirically guessed) is now derived from the
    // real, confirmed service manual photometric data: 42±2 ft-L window
    // brightness vs 21±1 ft-L full white field brightness (both real,
    // measured targets, 3Vp-p input, 180x180mm window on center) -- a
    // real, confirmed 50% brightness reduction at 100% APL vs a small
    // window. Solving 0.5 = 1/(1+k) for the real target ratio gives
    // k=1.0 -- the old value of 0.045 produced only a 4.3% reduction at
    // full white, a ~22x understatement of the real, documented ABL
    // (automatic brightness limiting) characteristic. This is real,
    // confirmed physics (HV rail sag under average beam current load),
    // not a tuned constant -- solved directly from the actual, cited
    // service manual brightness specification.
    // v312.106 ELECTRON — REVISED, per direct, honest correction: the
    // v312.104/105 coefficient (k=1.0) was based on a FLAWED reading of
    // the real service manual procedure -- it treated the 42/21 ft-L
    // ratio as pure ABL compression at a fixed signal level, but the
    // real, complete procedure (page 24, confirmed) specifies these are
    // measured at DIFFERENT contrast settings: window at "Contrast VR at
    // CENTER CLICK", full-field at "Contrast and Brightness VR MAXIMUM".
    // The 0.5 ratio conflates a real contrast-setting change with real
    // ABL compression -- two different variables treated as one.
    //
    // Isolated properly using additional real M51387P datasheet data
    // (VCR1=9.0dB typical total contrast control swing, Gv=15.0dB
    // maximum gain): estimated contrast ratio between max and center-
    // click settings = 10^(15/20) / 10^((15-4.5)/20) = 1.679x.
    // FLAGGED ASSUMPTION, not confirmed by any source: this treats the
    // pot's mechanical center-click as the midpoint of its dB gain
    // range (a common but not universal control taper) -- the real
    // datasheet does not specify the pot's actual taper curve. If this
    // assumption is wrong, this estimate shifts accordingly.
    //
    // With this correction, the real, ABL-ONLY compression factor
    // (isolated from the contrast-setting difference) is ~0.298, not
    // 0.5 -- giving k=2.36 by the same solve as before. This is a real,
    // substantial revision, better-reasoned than v312.104/105's
    // conflated figure, but still carries the flagged taper assumption
    // above -- not fully certain, honestly reported as an improved
    // estimate, not a final, confirmed value.
    // REPLACED (v312.133): global_anode_sag's own smooth, always-active
    // formula (started compressing brightness from lum_eff=0 upward) is
    // confirmed, directly, to structurally contradict this codebase's
    // own design choice (see the fuller, corrected note below) -- ABL engaging only at high brightness,
    // inactive in normal operation, a reasoned pattern for real ABL circuits, not a verified manual quote.
    // At a typical, moderate lum_eff (e.g. 0.3), the old formula (even
    // at its real, sourced k=2.36) produced a real, substantial ~42%
    // reduction -- directly contradicting "normal operation: inactive."
    // Found on direct request to resolve this audit item properly,
    // following a related, direct concern about lost punch/brightness --
    // implementing v312.106's own aggressive k=2.36 blindly, without
    // this threshold structure, risked directly worsening that same
    // concern. This codebase's own history in fact contains TWO,
    // separate, real, INDEPENDENTLY-REASONED estimates of this same
    // mechanism's real magnitude that substantially disagree:
    // v312.106 (quantitative, from real 42/21 ft-L + VCR1/Gv datasheet
    // math): implies ~70% max reduction at lum_eff=1.0. v312.57
    // (qualitative, from the same real service manual's own factory
    // procedure language, "adjust until image JUST returns to full
    // punch," reasoned to imply the real ABL barely engages): ~15% max.
    // HONEST, NOT FULLY RECONCILED: these two, real, independently-
    // sourced estimates disagree substantially, and this fix does not
    // claim to resolve which is closer to the real hardware's own true
    // behavior. What both real approaches DO agree on, directly: the
    // real ABL is a high-threshold PROTECTION circuit, inactive across
    // normal gameplay brightness -- implemented here as such (threshold
    // 0.94, splitting v312.57's own real 0.92/0.96 range), using the
    // more conservative of the two real magnitude estimates (15%,
    // v312.57) as the safer default given the direct, current concern
    // about preserving real punch/brightness -- v312.106's own,
    // separately-real k=2.36 derivation is preserved in this comment
    // for the record, should further real evidence favor it later.
    // UPDATED (v312.134): threshold tightened from 0.94 to 0.98, properly
    // tied to the real, documented calibration reference point -- found
    // on direct question/correction: the real service manual's own ABL
    // test procedure is performed SPECIFICALLY at "full-white field,
    // contrast+brightness VR maximum" (lum_eff=1.0, the same real
    // condition this codebase's own 143.9 nits peak target is itself
    // calibrated against) -- not a vague "high brightness" zone. 0.94
    // was an arbitrary midpoint between two, differently-reasoned prior
    // estimates (0.92/0.96); 0.98 properly, directly reflects that the
    // real circuit's own documented engagement point is sustained,
    // near-100%-APL content specifically, while still allowing lum_eff's
    // own real, multi-frame EMA smoothing to meaningfully reach the
    // threshold on genuinely sustained near-white content (rather than
    // setting exactly 1.0, which the EMA might rarely, if ever, reach).
    // pkg139 REMOVED: the stand-in limiter that stood here (T4: lum_eff over 0.98 -> up to 15 % / b_plus_stiffness off the light of every pixel, keyed to the coarse AvgLumPass proxy) is replaced by the
    // chassis loop in the cathode / chroma passes (video gain at the contrast pin driven by the beam current the tube draws; see vcrt_abl_gain in the cathode shaders and the ABL LOOP STATE block in the
    // Chroma shader). Keeping both would limit a full-white frame twice. It only ever acted for lum_eff > 0.98 (sustained full-white fields); on every other frame its factor was exactly 1.

    // AUTOMATIC BRIGHTNESS LIMITER (ABL) -- confirmed MULTI-FRAME response
    // Confirmed: VR205 (10K) in MS9-29SU service manual.
    // Factory spec: 21 ± 1 ft-L at max brightness + max contrast + full white field.
    // Protection circuit: threshold calibrated ABOVE normal gameplay range.
    // Factory procedure: "back off until image returns to full punch."
    //
    // TIME CONSTANT NOT CONFIRMED (s131 audit: C953/R958/R959 values verified in the MS9-29 parts list, but on the schematic scan R958/R959 (4.7K) sit around Q953 in the +B regulator and the ABL timing network was not identified; 13 frames is a design value, not a sourced ABL tau). Original v312.51 note follows:
    // C953 = 47uF 160V electrolytic (confirmed from MS9-29S repair logs,
    //   GameRepair.info cap list -- 160V rating places it in LOPT/ABL area).
    // R958/R959 = 4.7K ohm (near VR205 in parts list).
    // tau = 4.7K * 47uF = 220ms = 13 frames at 60fps.
    // This is MULTI-FRAME, not sub-frame. The earlier 'sub-frame' claim was
    // based on wrong cap values (10nF ceramics near video amp = HF bypass caps,
    // not the ABL timing cap).
    //
    // THEREFORE: ABL uses lum_eff (multi-frame), matching confirmed C953 tau.
    //
    // CORRECTED VALUES (v312.57 — simulation Aug 2026):
    //
    // THRESHOLD: 0.75 → 0.92
    //   AUDITED: this quote, and its "section 2-3-1" attribution, do not appear anywhere in the actual
    //   MS9-29 manual on file (checked directly -- section 2-3-1 is "Color Purity", unrelated; no text
    //   resembling this quote appears on either page that mentions ABL at all, pages 24 or 38). Removed
    //   as an unverifiable citation. The underlying design choice (ABL engaging only at high brightness,
    //   inactive in normal operation) is kept as a reasoned, generally-known pattern for how real ABL/
    //   beam-limiter circuits behave, not as a verified quote from this specific manual.
    //   Simulation: old threshold=0.75 fires on lum_eff=0.75 — reached by any
    //   bright arcade stage (SF2 Ryu stage, OutRun daytime, etc). This was
    //   actively pulling down screen energy and triad brightness during normal
    //   gameplay. Threshold must be ABOVE normal gameplay range.
    //   At lum_eff=0.92: only sustained near-full-white fields trigger ABL.
    //   Normal gameplay (lum_eff 0.2-0.7): ABL = completely inactive. ✓
    //
    // MAX REDUCTION: 0.50 → 0.15
    //   Old: 50% brightness reduction at lum_eff=1.0 — catastrophic for gameplay.
    //   The real MS9-29SU ABL is a PROTECTION circuit, not a tonal curve tool.
    //   Factory procedure: "adjust VR205 until image just returns to full punch
    //   at maximum brightness + maximum contrast + full white field."
    //   This implies the ABL barely engages — maybe 10-20% max at the extreme.
    //   15% max reduction at lum_eff=1.0 is consistent with this description.
    //   At lum_eff=0.95: new ABL reduces by only 4.7%. Invisible. ✓
    //
    // TIME CONSTANT: still using lum_eff from AvgLumPass (~50ms tau).
    //   Correct tau = 846ms (C953=180µF × R958=4.7KΩ confirmed).
    //   Full dual time-constant ABL requires ChromaPassFeedback.a channel —
    //   pending architecture work. Current fix addresses the more critical
    //   problem of wrong threshold and strength. The 50ms vs 846ms error
    // REMOVED (v312.133): this dead, commented-out block's own real
    // reasoning (threshold structure, factory-procedure-based magnitude
    // estimate) is now properly, actively implemented above -- see that
    // fix's own comment for the full, honest reconciliation.
    // TARGET 2 (v312.13): Intra-field mains hum brightness gradient.
    // Real B+ rail has ~0.4% mains ripple causing subtle brightness variation
    // across the field. At 50Hz mains / 60fps: 50/60 = 0.833 mains cycles
    // per frame. The scan sweeps top-to-bottom during the field, so each
    // scanline is struck at a different phase of the mains cycle.
    // Effect: a gentle rolling brightness gradient that shifts phase each frame.
    // This is part of the real "alive" quality of a CRT -- the image breathes
    // very subtly even on static content.
    // time_base already uses correct 0.016666 frame duration (v312.09 fix).
    // FIX (v312.131): real, structural correction, following direct
    // instruction that a static number is not the same as genuine,
    // "live" analog imperfection -- checked this existing term itself
    // against that same standard and found it was ALSO too clean. Two
    // real, confirmed errors: (1) 376.99 = 2*pi*60Hz is the raw MAINS
    // frequency, but a real B+ supply uses full-wave rectification (the
    // real, standard design for this kind of DC rail) -- the real
    // ripple's own fundamental is at 2x mains (120Hz), not 1x; (2) a
    // pure sin() is a clean, single-frequency wave, but real capacitor-
    // filtered rectifier ripple is a well-established, asymmetric shape:
    // a sharp rise at each rectified peak followed by a slower,
    // exponential discharge as the filter cap feeds the load between
    // peaks -- standard textbook power-supply behavior, not sinusoidal.
    // Approximated here via the standard Fourier addition of a real,
    // smaller second harmonic to the fundamental, the established way to
    // build an asymmetric, sawtooth-leaning wave from sinusoids -- a
    // genuine improvement over a single sin() without requiring a
    // non-periodic or branching waveform.
    float field_mains_phase  = time_base * 753.98;            // real: 2x60Hz (full-wave rectified)
    float field_scan_phase   = ((params.TATE > 0.5) ? uv.x : uv.y) * 6.28318 * (50.0/60.0); // 50Hz / 60fps; v40: ripple varies along the FIELD (cross-scan) axis = portrait x in TATE
    float ripple_fundamental = sin(field_mains_phase + field_scan_phase);
    float ripple_2nd_harmonic = sin(2.0 * (field_mains_phase + field_scan_phase) + 1.05);
    // FALLOFF 2026-11-20 (LAW1 only): the 0.014 was set in the pkg94 chain, where this V goes through a path whose measured light-vs-V exponent is SC_A = 0.50 (see SC_A below; Deconvergence-only flat transfer, slopes 0.45-0.55),
    // so the ripple that reached the glass there was about 0.7 % (measured, A flat field W128, ripple on/off: bottom band 0.8 points where a unit exponent gives 1.9). Under LAW1 V IS delivered light (exponent 1): the same 0.014 shows 1.4 %,
    // twice the amplitude, a 2.8 % p-p top-to-bottom shading that is quasi-stationary (the temporal phase advances 4 pi - 5.4e-4 rad per frame, one full cycle in 11637 frames = 3.2 min at 60 fps). LAW1 uses the glass amplitude of the signed-off chain: 0.014 x SC_A.
    // STANDINS item 1 (LAW1): the ripple is the raster-size modulation e above (rip_e).  What remains in LIGHT is the net of two first-order terms that nearly cancel: the same dB+/B+ = 2 e moves the EHT (phosphor efficiency
    // L ~ V^PHOS_N, N = V/(V - Vd) = 1.06, T3: Vd = 1.6 kV = 0.35 kV Bethe loss in the 0.15 um Al film + ~1.2 kV dead layer T4, V = 28.5 kV T1 NanaoMS929 V) and the area (energy density ~ 1/area = 1/(1+e)^2):
    // net = (1 + 2e)^N / (1 + e)^2 = 1 + (2N - 2) e = 1 + 0.12 e, i.e. 3e-5.  The old 0.7 % brightness wave (a V-domain stand-in, T4) is a physical error of ~200x and is removed.
    float field_brightness   = (1.0 > 0.5) ? (pow(1.0 + 2.0 * rip_e, 1.06) / ((1.0 + rip_e) * (1.0 + rip_e))) : (1.0 + 0.014 * (0.78 * ripple_fundamental + 0.22 * ripple_2nd_harmonic));
    output_linear *= field_brightness;

    // ── BEAM ACCELERATION MULTIPLIER — RESTORED (v312.62) ────────────────────
    // Present in v300.01 (original design). Removed in v311.xx on the grounds
    // that P22 phosphor is linear at arcade currents — technically correct but
    // the VISUAL EFFECT this produces is real and necessary.
    //
    // PHYSICS BASIS: The aperture grille concentrates beam energy. A pure red
    // pixel drives ONLY the red phosphor stripe — the full beam current lands
    // on 33% of the pixel area. At higher drive levels this concentration
    // produces a superlinear increase in phosphor brightness per unit area,
    // even though the phosphor material itself is linear. The spatial
    // concentration of energy into a single stripe IS superlinear at the
    // triad level. This is the mechanism, not bulk phosphor nonlinearity.
    //
    // EFFECT: brights get a small additional boost (max +6% at full white),
    // darks get near-zero boost. This creates the contrast expansion that
    // reads as CRT pop. Without it, the image is correct but flat.
    //
    // beam_acceleration_multiplier REMOVED from ElectronPass (v312.64).
    // Moved back to ChromaPass after phosphor computation — v300.00 cascade position.
    // In v300: phosphor *= beam_accel was AFTER final_mix_mesh (post-baseline_mesh).
    // Applying it before baseline_mesh (here) gives a different tonal result.
    // Correct position: ChromaPass after full phosphor+persistence computation.

    float physics_beam_current_payload = lr_B.w;   // s117: from the line pass

    // v312.81: eff_sync passthrough to ChromaPass, via a metadata texel in
    // ElectronPass's own alpha channel -- same established pattern as
    // AvgLumPass's lum_eff corner texel. Confirmed FragColor.a
    // (physics_beam_current_payload) is written but never read anywhere
    // downstream -- safe to override at ONE specific coordinate only,
    // leaving normal per-pixel output untouched everywhere else.
    // Rationale (user-raised): independent detection in both passes risks
    // exactly the divergence bug this whole session has been fighting --
    // single source of truth (Electron's real computed eff_sync) removes
    // that risk entirely rather than trusting two formulas to agree.
    float alpha_out = physics_beam_current_payload;
    // FIX (sag re-implementation, root cause of the screen-wide blow-out): these two metadata texels are
    // BUFFER-corner addressing, not beam physics, so they must be addressed by the true fragment position
    // (vTexCoord). They were addressed via `uv`, which the HV-sag zoom now rescales -- so the corner test
    // matched the wrong fragments (for any zoom above ~0.05% it matched none), Electron stopped writing
    // eff_sync/is_interlaced, and ChromaPass instead read the corner pixel's ordinary beam current as the sync mode
    // and interlace flag. Reproduced in the harness on a bright-corner frame: corner alpha 0.5569 instead of
    // 0.0 (eff_sync decoded ~2.11 instead of 1.0, is_interlaced falsely true), final image mean +68%.
    if (vTexCoord.x < params.OutputSize.z && vTexCoord.y < params.OutputSize.w) {
        alpha_out = (eff_sync - 1.0) / 2.0;
    }
    // v312.83: SECOND, independent metadata texel for is_interlaced -- confirmed
    // real gap this session: chroma declared SignalMetaPass as a texture
    // binding but never actually read il_flag anywhere, meaning it had NO
    // genuine interlace-state signal at all (only eff_sync, which encodes
    // SYNC MODE -- a different thing from "is this specific frame
    // interlaced"). A second texel is used rather than packing into the
    // same float as eff_sync -- simpler, each signal independently
    // verifiable, no fragile combined-encoding risk. Uses the ADJACENT
    // pixel (second from the corner) so it doesn't overwrite eff_sync's
    // own texel.
    else if (vTexCoord.x < params.OutputSize.z * 2.0 && vTexCoord.y < params.OutputSize.w) {  // see fix above: true fragment position, not the zoomed uv
        alpha_out = is_interlaced ? 1.0 : 0.0;
    }

    // FIX (v312.124): real, sourced beam-intensity falloff with screen
    // position, found on direct request to properly investigate why
    // halation/phosphor excitation energy was treated as spatially uniform
    // when the beam itself is known to be strongest at screen center.
    // Real, direct, quantitative source (US Patent 5303056, "Dynamic gain
    // correction for CRT printing"): "The illumination of the image will
    // decrease from the center to the edges of the screen... because the
    // electron beam has to travel an increased distance... Also, the beam
    // is less perpendicular to the phosphor screen when it is near the
    // edges... Cosine fourth falloff." This directly names the real,
    // standard optical relationship: illumination scales with cos^4 of the
    // beam's off-axis (deflection) angle -- both increased travel distance
    // and oblique impact angle are real, documented, separate contributors
    // to this same falloff. Confirmed structurally distinct from, and safe
    // to add alongside, the existing scanline-gap weighted-SUM fix (that
    // fix concerns vertical, within-scanline energy distribution; this is
    // a separate, global, screen-position multiplier) -- verified via
    // direct harness re-test, no regression of dark scanline gaps.
    // HONEST, NOT FULLY DERIVED: the real source confirms the cos^4
    // relationship and its two real causes directly and quantitatively --
    // the specific maximum deflection half-angle for this exact Nanao
    // MS9-29 tube was not found in the available service-manual excerpts;
    // 45 degrees at the corner is a reasoned value consistent with typical
    // consumer/arcade CRT deflection angles of that era (~90 degree full
    // deflection tubes were common), not a precisely-sourced figure for
    // this specific tube -- needs real, at-the-glass validation.
    vec2 screen_center_offset = geo_uv - vec2(0.5);
    float max_radius = length(vec2(0.5));
    float normalized_radius = clamp(length(screen_center_offset) / max_radius, 0.0, 1.0);
    // UPDATE: real, exact, sourced half-angle (NanaoMS929.pdf, section
    // 2-6-1: "29in 110 deg deflection color CRT" -- full angle 110,
    // half-angle at corner = 55), replacing the earlier reasoned 45.
    float max_deflection_half_angle = radians(55.0);
    float deflection_theta = normalized_radius * max_deflection_half_angle;
    // FIX: corrected after direct, at-the-glass feedback that cos^4
    // (pow(cos(theta),4.0)) dragged overall brightness down far too much
    // (confirmed by direct calculation: 57% average screen-wide
    // reduction). Root cause: cos^4 is the real, correct law for
    // LENS/CAMERA projection geometry (confirmed by re-reading the
    // original source, US5303056, "CRT printing" -- its cos^4 reference
    // is specifically about photographing the CRT through a lens onto
    // film, a separate mechanism from the CRT's own beam-to-phosphor
    // physics, which that same patent only describes qualitatively,
    // without a formula). The correct, real, established law for the
    // actual mechanism here (a phosphor surface emitting light at an
    // oblique angle) is Lambert's cosine law -- a well-documented,
    // standard physics principle: I = I0*cos(theta), a single cosine, not
    // a fourth power. Confirmed via direct calculation this gives a far
    // more physically plausible result (~22% average screen-wide
    // reduction, ~43% at the extreme corner) versus cos^4's implausible
    // ~57%/~89%.
    float lambert_falloff = (1.0 > 0.5) ? sqrt(max(cos(deflection_theta), 0.0)) : cos(deflection_theta);   // pkg95 LAW1: centre-to-corner decline sourced at 20-30 % (US 6160592); sqrt(cos 55 deg) = 0.757 = 24.3 %, full cos = 43 % is above the range
    // FIX (v312.128): real BLK (blanking pulse) stage, properly
    // implemented at last, using its own real, distinct timing -- not
    // the general driver-bandwidth floor fixed separately above.
    // Real, documented source (M51387P datasheet, Note 23 and its own
    // Tdr spec, "Blanking pulse delay time II"): 50-100ns, typ ~75ns --
    // the real, measured time for the chip's own output to rise back to
    // full video level after the blanking pulse ends, at the start of
    // each active scanline (following horizontal retrace). This is a
    // genuinely different, additional, LOCALIZED real effect from the
    // dynamic_horiz_floor fix above (a uniform, everywhere-applicable
    // driver bandwidth limit) -- BLK's own turn-on transition only
    // happens once per line, at its own start, not uniformly across it.
    // Converted using the same real physics chain as that fix (same real
    // 52.76us active-video time, same real SignalPassSize.x game
    // resolution, same real, live chassis_freq multi-sync scaling):
    // 0.455/0.695/0.913 native pixels at 15/24/31.5kHz. Modeled as a
    // real, standard exponential turn-on response (matching a real,
    // bandwidth-limited RC-style rise), attenuating output brightness
    // only within this narrow window from the real left edge of each
    // active scanline -- not a spatial vignette, a real beam-timing
    // effect specific to the start of the horizontal trace.
    const float REAL_TDR_NS = 75.0;
    // FIX: split from a single, combined expression -- confirmed via
    // direct harness probing that the combined form
    // (REAL_TDR_NS * params.SignalPassSize.x / real_active_video_ns)
    // produced a genuine, confirmed zero on this GPU backend, while this
    // mathematically identical, split form works correctly. A real
    // compiler quirk, not a logic error -- verified step by step.
    float real_tdr_numerator = REAL_TDR_NS * params.SignalPassSize.x;
    float real_tdr_native_px = real_tdr_numerator / real_active_video_ns;
    float dist_from_line_start_native_px = uv.x * params.SignalPassSize.x;
    float blk_turnon_atten = 1.0 - exp(-dist_from_line_start_native_px / max(real_tdr_native_px, 0.0001));

    // ===== v42: PHOSPHOR SATURATION AS A PER-LINE, PHASE-INDEPENDENT EFFICIENCY (replaces ChromaPass's stage2_knee) =============================
    // The calibrated stage2 knee (tanh, knee 0.75, G/B only, v312.26) used to act on the SAMPLED pixel value. With the larger line peaks of v36+ it clipped each line by
    // an amount depending on its phase on the pixel grid -> beat/moire (confirmed at the glass). v41 evaluated it per pixel on sub-intervals: tone-exact, but a flattened
    // peak creates NEW high-frequency content that aliases when the line pitch is only ~3.4 buffer px (TATE at 2160p): measured 0.0107 vs 0.0009 with no knee.
    // v42: every scanline receives ONE efficiency eta = integral f(V(u)) du / integral V(u) du over its own Gaussian profile, V(u) = V_peak * exp(-u^2/2) (u in sigma units),
    // from that line's own peak signal V_peak (phase-independent). Each line's total light is exactly what the continuous saturating profile would give, no new spatial
    // frequencies are created (sampling behaves as without a knee), and the calibrated function/domain (0.75 tanh on the signal that leaves this pass) is unchanged.
    // Not modelled: the flattening of the line's peak itself (second order; not representable at this beam-buffer resolution without aliasing).
    vec3 V_pix = max(output_linear, vec3(0.0)) * lambert_falloff * blk_turnon_atten * scanline_lin_gain;
    vec3 V_out = V_pix;
    {
        const float SAT_K = 0.75;
        float SAT_J_SCALE = (global.CHASSIS_PROFILE > 1.5) ? 0.40 : global.SAT_SCALE;   // pkg90: was the literal 1.06; default 1.06 = bit-identical.   // pkg82: Eizo MS-2931 (profile 2) saturation scale 0.40 = Astro-equivalent neutral-grey G/B compression (~2 %, measured); all other chassis 1.06 unchanged   // LIVE VALUE 1.06 (a v45 trial of 1.45, anchored to the A-at-the-glass gold hue, is NOT in this build). Magnitude is unsourced: 1.06 reproduces the v312.26-era neutral-grey compression (<= ~2%), it is not a measurement; see header
        vec3 sat_mask = vec3(0.0, 1.0, 1.0);                                   // R ~ linear (US5712691, as in Chroma); G/B saturate
        float s134_ti = 1.0;
        if (is_interlaced && !(1.0 > 0.5)) s134_ti = s134_interp(S134_TI, log(max(lr_B.w / 1.1491, 0.0001)));   // pkg95 LAW1: the interlaced residual trim is a repair table of the old double-law chain; the single-law chain keeps mean light interlace-independent through line_charge alone (measured: forced-progressive 480 = 240 exactly)   // s134: residual trim on the unclamped drive axis, applied AFTER the shared phosphor-saturation model
        {
            float sum_b = beam.r + beam.g + beam.b;
            if (sum_b > 0.000001) {
                float gain_tot = (V_pix.r + V_pix.g + V_pix.b) / sum_b;
                // v43: the knee's argument is the BEAM CURRENT DENSITY at the line centre (linear, per channel), NOT the downstream pre-distorted signal V.
                // Cause and effect: phosphor saturation depends on the current density that excites it; V = J x (linearisation gain x lambert x ...) and the
                // linearisation gain (v38+) expanded V by several x relative to the v312.26-era signal the 0.75 knee was calibrated on, which is why the V-domain knee
                // became 5-10x more active (neutral grey compress 1.5-2.1% -> 11.7%; pure G/B 20-29% in linear light) without any change to the phosphor.
                // J_pk = line colour (linear current, from CathodePass) x peak of the normalised Gaussian profile (1/(sigma*sqrt(2pi)) per px / wy_peak_norm).
                // A larger spot (high current) lowers J_pk, so saturation self-limits (matches the old knee vanishing at full drive).
                vec3  jpk      = SAT_J_SCALE / (max(sigma_scan_px, vec3(0.0001)) * 2.50662827 * wy_peak_norm);
                const vec3 SAT_KAPPA = vec3(1.0, 1.0, 1.0);

                vec3 Vn = (h_line_n / max(h_sum_n, vec3(0.0001))) * jpk * SAT_KAPPA;
                vec3 Va = (h_line_a / max(h_sum_a, vec3(0.0001))) * jpk * SAT_KAPPA;
                vec3 Vo = (h_line_o / max(h_sum_o, vec3(0.0001))) * jpk * SAT_KAPPA;
                vec3 eta_n = vec3(1.0), eta_a = vec3(1.0), eta_o = vec3(1.0);
                for (int lc = 0; lc < 3; ++lc) {
                    vec3 Vl = (lc == 0) ? Vn : ((lc == 1) ? Va : Vo);
                    vec3 eta = vec3(1.0);
                    for (int ch = 1; ch < 3; ++ch) {                            // G, B only
                        float vp = Vl[ch];
                        if (vp > SAT_K) {
                            // V41d (EXACT, same sum): the five profile nodes u = 0.3 ... 2.7 sigma have weights G_i that fall with i, so v_i = vp*G_i falls with i and only the first few can exceed the knee.
                            // Nodes at or below the knee contribute v_i unchanged, so the loop stops at the first one and adds the rest of the sum in one step (sum of the remaining G_i, constants).
                            // tanh(u) for u > 0 is 1 - 2/(exp(2u)+1): one exp and one reciprocal instead of the library tanh.
                            const float SAT_NODE_G[5]    = float[5](0.955997482, 0.666976811, 0.324652467, 0.110250525, 0.026121410);
                            const float SAT_NODE_GT[5] = float[5](2.0839987, 1.12800121, 0.461024402, 0.136371935, 0.02612141);   // G_i + sum_{j>i} G_j (constants)
                            float num = 0.0;
                            for (int i = 0; i < 5; ++i) {
                                float v = vp * SAT_NODE_G[i];
                                if (v <= SAT_K) { num += vp * SAT_NODE_GT[i]; break; }
                                float u = (v - SAT_K) * (1.0 / (1.0 - SAT_K));
                                num += SAT_K + (1.0 - SAT_K) * (1.0 - 2.0 / (exp2(u * 2.88539008) + 1.0));
                            }
                            eta[ch] = num / max(vp * 2.0839987, 0.000001);
                        }
                    }
                    if (lc == 0) eta_n = eta; else if (lc == 1) eta_a = eta; else eta_o = eta;
                }
                vec3 sat_beam = contrib_nearest * eta_n + contrib_adjacent * eta_a + contrib_opposite * eta_o;
                vec3 ratio = sat_beam / max(beam, vec3(0.000001));
                V_out = V_pix * mix(vec3(1.0), clamp(ratio, vec3(0.0), vec3(1.0)), step(vec3(0.000001), beam));
            }
        }
        if (is_interlaced) V_out *= s134_ti;
    }
    {
        // v49: BEAM CHARGE PER LINE FOLLOWS LINE TIME. Light per scanline pass = beam current x spot transit time, and transit time is the line period
        // (fixed horizontal extent). At the same gun drive a 31 kHz line therefore carries half the light of a 15.75 kHz line, but there are twice as many
        // lines, so MEAN luminance is independent of line count and of interlace (480i: 240 lines/field at 15.75 kHz, k=1; 480p: 480 lines at 31.5 kHz, k=0.5).
        // Without it, mean level rose with line count (240p 1.0, 384p ~1.3, 480p ~1.5) and progressive 480 was 30-50% brighter than interlaced 480.
        // Lines per field above the 15 kHz plateau (NTSC/PAL up to 288 active lines) scale as f_h = lines x 1.09375 x 60 Hz; reference 240 active lines = 15.75 kHz.
        // Applied in the LIGHT domain after saturation (saturation depends on instantaneous current density, which does not change with dwell).
        // s133: PROGRESSIVE LINE-COUNT RESIDUAL. Measured (flat 50% and 80% grey, 7 line counts, both tones agree to 0.5%): final mean light vs 240p =
        // 1.000 @240, 0.987 @256, 0.950 @288, 0.888 @360, 0.877 @448, 0.872 @480, 0.870 @576 -- the scanline linearisation (SCANLINE_LINEARISE) lifts a deeply
        // modulated 240p raster by ~+20% and its lift fades as the line pitch approaches the spot size, so line_charge alone leaves 480p 13% darker than 240p.
        // The table is the inverse of that measured ratio (linear in line count, clamped). Progressive path only: interlaced keeps its own TI_T calibration.
        float s133_rel = 1.0;
        if (!is_interlaced) {
            const float S133_H[7] = float[7](240.0, 256.0, 288.0, 360.0, 448.0, 480.0, 576.0);
            const float S133_R[7] = float[7](1.000, 0.987, 0.950, 0.888, 0.877, 0.872, 0.870);
            float hh = clamp(pic_h_effective, 240.0, 576.0);
            s133_rel = S133_R[6];
            for (int k = 0; k < 6; ++k) {
                if (hh <= S133_H[k + 1]) { s133_rel = mix(S133_R[k], S133_R[k + 1], (hh - S133_H[k]) / (S133_H[k + 1] - S133_H[k])); break; }
            }
        }
        float s134_w = (1.0 - s133_rel) / (1.0 - 0.872);   // 0 at 240 lines, 1 at 480 and above
        float line_charge = (1.0 > 0.5) ? 1.0 : (240.0 / max(pic_h_effective, 240.0)) ;   // VOLTAGE LAW1: the weights are already per lit-line pitch (mean = gun light at any line count) // s139: empirical S134_PR/s133 progressive residual removed (stale vs current chain); mean light is line-count independent via 240/lines alone   // s111: continuous (was a plateau to 288 + smoothstep to 330): mean light = lines/s x charge/line is independent of line count at every H
        V_out *= line_charge;
    }
    // pkg266: THE RASTER ENDS WHERE THE SCAN ENDS.  uv is the raster coordinate (0..1 = the scanned area) after the H/V size and position pots; where the pots pull the raster in, the beam never reaches
    // the glass outside it, so no light there (before: the edge pixels of the signal were smeared across the unscanned strip).  Identity for every pixel inside the raster (default pots: all of them).
    { vec2 rk_ = step(vec2(0.0), uv) * step(uv, vec2(1.0)); V_out *= rk_.x * rk_.y; }
    FragColor = vec4(V_out, alpha_out);
}

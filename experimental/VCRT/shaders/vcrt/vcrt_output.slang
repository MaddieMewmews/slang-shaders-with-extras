#version 450
// VCRT shader chain (The Analog Absolute) - Copyright (C) 2026 Oldpainless
// SPDX-License-Identifier: GPL-2.0-or-later
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation;
// either version 2 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License (the LICENSE file) for more details.
//   encode are ours (V40 / CCN history below); Warp() is the pkg168 GEOM-1 viewer-perspective faceplate model (ours); corner() was the last function of his left and is replaced in pkg200 by a signed-distance rounded-aperture coverage (ours). pkg200 audit against the public file
//   (function list: Mask, SlotMask, Warp, Overscan, humbar, corner, plant, declip, igc, gc2, noise, fetch_pixel; his parameter names; his sampler names): none of those functions, constants or sampler names remains in this pass. Variable names that are generic (TATE = vertical-orientation mode
//   shared by many libretro shaders, the output-size and texcoord macros) are not claimed as ours. This list is a name / structure audit, not a byte diff against his file: anyone can diff the two files directly.
//   REMOVED (dead in the LAW chain, proven by reading main(): their only consumers were f_vig and f_hum, which are exactly 1.0 when vigstr = 0 and barintensity = 0, both are 0 in every LAW1 preset):
//     lum (AvgLumPass), gamma_in / il_flag / is_interlaced (SignalMetaPass), IOS, BLOOM raster bloom, overscan X/Y, Overscan(), PrePass vignette alpha (f_vig), hum bar (f_hum), post_br (= 1.0 in the presets: multiplication by 1 removed),
//     VCRT_EXACT_APERTURE (compile-time option, 0 in every build) and its erf code are removed.
// ---- history of the V40 changes (from deconvergence.slang) ----
//   Base: the project's own copy, md5 4b56f8d7ddbb92a9115adc5315d859f2 (identical to V14-V31).
//   Change 1 (one line, in main, "float bb"): the Bright Boost gain keyed on the pixel's brightness (mix(brightboost, brightboost1, mx)) and the mask
//            dark-compensation factor (dark_compensate) are replaced by the single constant brightboost1.
//            WHY: a brightness-keyed gain is a tone curve, not a physical stage; the mask's light loss is real and is not compensated on a tube. The white level
//            is unchanged (at mx = 1 the old value is brightboost1 * 1.0). Dark and mid levels lose the old lift (up to brightboost/brightboost1 = 1.18 at mx = 0).
//            with the Chroma dot grain; dots as unit-integral Gaussians of disc variance plus pixel footprint; depth set by the panel's peak light multiplier),
//            an unmasked glass veil (mip-filtered, 0.0115 of the light), one white-level gain, hard clip at 1 and one output encode pow(., 1/PANEL_GAMMA).
//            Removed stages: mask patterns (Mask/SlotMask), mask_bloom, brightboost, dark compensation, bloom, halation, magic glow, smoothmask, edgemask, gc2, pr_scan,
//            preserve mask, deconvergence fetch, noise. Kept: overscan/warp/corner/hum bar/vignette geometry and the output post brightness.
//            New parameters VCRT_MASK_PEAK, VCRT_DOT_R, VCRT_VEIL, VCRT_GAIN (UBO).
//   Change 9 (rev 11, 2026-10-30, ARITHMETIC ONLY, no physics change): the veil's two mip LODs (log2(40 / texel mm), log2(80 / texel mm)) and the sub-pixel sample offsets for each panel pixel
//            k = 0..3 ((sxo + k - (upx-1)/2) * mm_lat / upx) are computed once per vertex and passed as flat varyings (mkE, soA..soD) instead of once per pixel. Same formulas, same inputs
//            (SourceSize.y = textureSize(Source).y; the panel-layout table and upx rule copied from the fragment stage). VERIFIED: rendered frames bit-identical to rev 10
//            (game frame, 1440x1080 and 2691x2016, 0 of 2.2 M / 5.4 M pixels differ). Real compiler (RADV ACO gfx90c): 793 -> 762 instructions, VGPR 47 -> 39.
//   Change 10 (rev 12 EXPERIMENT, 2026-10-30, copy /tmp/vV40_chain only): the gun-law correction pow(D, VCRT_LAW) and the 14-knot tone trim (one function of D per channel) are no longer evaluated per output pixel;
//            they are tabulated once per frame by the new pass vcrt_tone_lut.slang (4096 texels, D = 4 u^2, float32, constants copied digit for digit) and read back with a manual float32 linear interpolation.
//            Tone is unchanged (the table holds the same function): rendered frames differ from rev 11 by at most 1 code on 0.05-0.1 % of pixels (game frames and the grey ramp, Astro 1440x1080 and Sony 2691x2016);
//            VCRT_LAW stays live (the table is rebuilt every frame). ACO gfx90c: 762 -> 714 instructions. The sampler's own bilinear was tried and rejected (8-bit weights, up to 3 codes off).
//   Change 10 (rev 14, 2026-10-30, ARITHMETIC/STRUCTURE ONLY): VCRT_MEXACT (Change 8) is now the compile-time macro VCRT_EXACT_APERTURE (default 0). With it 0 the shader is bit-identical to rev 12 at VCRT_MEXACT = 0; the run-time
//   Change 14 (EXPERIMENT /tmp/hive/nodes2/persp, 2026-11-02, mask lattice coordinate only): new UBO float VCRT_MD (eye distance mm, 0 = orthographic = bit-identical to Change 13). With MRAD > 0 and MD > 0, MaskGlass() applies the glass-VIEW perspective x D/(D+Z) (sphere sag Z) so the mask, which sits on the same glass as the picture, carries the same view term but NOT the picture's raster term. Same edit in the chroma-lock pass.
//   Change 13 (EXPERIMENT /tmp/hive/maskgeo, 2026-11-01, mask lattice coordinate only): new UBO floats VCRT_MGEO (0 = unchanged, lattice in mix(uv, Warp(uv), VCRT_MWARP); 1 = the lattice is laid by its own glass
//            equation MaskGlass(), independent of the picture's Warp()), VCRT_MPG / VCRT_MPGY (growth of the horizontal triad pitch at the horizontal / vertical edge, quadratic law; MPGY may be negative: its sign is not sourced), VCRT_MRAD (equivalent glass sphere radius mm,
//            0 flat). All default so that the shader is bit-identical to L5b (verified by render diff). The same four parameters and the same function are in real_TV_v32za_post_linearize_phosphor_chroma_lock.slang so the
//            dot grain stays registered with the mask. No push-constant change (UBO members only).
//   Change 12 (rev 15i, 2026-10-30, ARITHMETIC ONLY, outputs bit-identical in all rendered tests): (a) the in-line lattice phase is affine in the sub-pixel offset, so the per-pixel base (mx0/ph, my0/pv) and slope (Jx/ph, Jx/pv) are formed once with the TATE axis swap
//            and each sub-pixel costs one fma per axis (was: two mad + two cndmask per sub-pixel colour); (b) corner(): its four frame constants (b (aspect-1), 1 - crn, 1 - crn aspect, (1-b)^2) are flat vertex varyings (mkF). Unfolded ACO gfx90c: 1201 / 32 VGPR / 8 waves -> 1195 / 32 / 8 (dynamic upx=1 path 612 -> ~593).
//   Change 11 (rev 15c, 2026-10-30, REGISTER PRESSURE ONLY, outputs unchanged): (a) the three scalar output factors (vignette fetch, hum bar, corner) are evaluated right after the geometry and multiplied into one scalar f_post that is carried through the mask and veil (they were four live values: pos, pos0 held to the last line);
//            (b) the in-line lattice evaluates one colour at a time (same operations per colour, same order, same constants) instead of nine vec3 temporaries; (c) kdep is evaluated after the lattice loop (same expression of Mpk) so only Mpk is held across it. Unfolded ACO gfx90c: 1194 instr / 40 VGPR / 6 waves -> 1201 / 32 / 8.
//            uniform branches and the erf code are not compiled in. WHY: measured on the user's rig, Altered Beast lowest fps: rev 9 56.65, rev 10 (code present, switch off) 55.65: the branches cost 1 fps even when off.
//   Change 1 below is superseded by Change 2 (bb no longer exists).
//   Change 3 (2026-10-30, mask only): PANEL SUB-PIXEL SAMPLING. New UBO float VCRT_SUBPX = panel layout, left to right: 0 off (pixel-centre), 1 RGB stripe, 2 BGR stripe,
//            3 WOLED R-W-B-G (default), 4 WOLED R-G-W-B. Each colour's lattice value is taken at its own sub-pixel centre and integrated over that sub-pixel's aperture
//            (horizontal footprint slot^2/12, slot = w/3 stripe or w/4 WOLED; vertical w^2/12). The white sub-pixel is not modelled (the TV derives it from the colour values).
//            Verified: lattice mean per channel .997-1.002 at 4K; rendered phase of the horizontal triad fundamental between layouts matches prediction (RGB->BGR R +62.5, G 0, B -62.5 deg;
//            RWBG->RGWB R 0, G -46.9, B +23.4 deg, both exact). UNVERIFIED: the real sub-pixel order of the KD-55A85 (sources conflict; macro photo needed). TATE mask rotation not handled.
//   Change 4 (2026-10-30, mask only): PER-CHASSIS MASK TYPE. New UBO floats VCRT_MTYPE (0 delta dot triad as before, 1 in-line slot mask, 2 aperture grille), VCRT_PH (horizontal triad pitch mm),
//            VCRT_PV (slot period mm), VCRT_BR (bridge fraction of the slot period), VCRT_STRIPE (phosphor stripe width as a fraction of the colour pitch P_h/3). In-line types: vertical R,G,B stripes at
//            P_h/3, unit-integral Gaussian profile (box variance of stripe width plus sub-pixel aperture); slot mask adds a bridge shadow every P_v, staggered half a period between neighbouring
//            stripes, mean of the profile exactly 1. WHY: the Nanao MS9 tubes (A68KJU96X / A68KSA30X) are described as in-line tubes with slotted masks (CRT Gang, secondary source) and the
//            Eizo manuals' pitches (MS-2931 0.8 H / 0.6 V, MS-2932 0.8 / 0.64) are slot geometry; a hex dot triad was an unsourced assumption. Sony KV-32XBR48 is an aperture grille.
//            SOURCED: MS9-29 trio pitch 0.72 mm (manual 2-6-2); MS-2931 0.8 / 0.6 mm; PVM-20M4U grille pitch 0.31 mm (crtdatabase). ASSUMED (no source): MS9-29 slot period 0.56 mm (mean of the
//            MS-2931 and MS-2932 ratios), bridge fraction 0.15, stripe fill 0.60, Sony pitch 0.52 mm (PVM-20M4U 0.31 mm scaled to a 32 in width by equal triad count: a lower bound, the consumer set is
//            probably coarser), damper wires of the Sony not modelled. The Chroma dot grain is still the old hex lattice and is NOT registered with this mask.
//   Change 5 (2026-10-30, mask only): OUTPUT-RESOLUTION AWARENESS + BAND-LIMIT + CURVED GLASS + TATE. New UBO floats VCRT_MRES (mask output height px, 0 = auto from OutputSize), VCRT_MPXMIN (minimum output px per triad, default 3:
//   Change 6 (2026-10-30, mask only, performance): the in-line (slot/grille, MTYPE 1/2) lattice is evaluated for the three colours as one vec3 (hoisted constants, exp2 form, two parity-free bridge terms); maths unchanged. Output vs rev 7: max 1 code, mean 0.0004-0.0009 codes (Astro, Sony, Astro TATE). Hex path (MTYPE 0) untouched.
//   Change 7 (2026-10-30, performance only, output unchanged): (a) pixel-invariant mask constants computed in the vertex stage (flat varyings mkA-mkD) instead of per pixel; (b) the headroom limiter is a uniform branch (VCRT_HEAD 0 skips it); (c) the tone trim is the same piecewise-linear function in hinge form (K + sum c_j max(D, x_j), max rel. difference 1e-4 in float32); (d) corner(): exact fast path (result exactly 1 clear of the corners). Rendered vs rev 7: max 1 code, no pixel differs by more than 1 (Astro, Sony, Astro TATE, Astro 1080p with the 2x panel average, Astro VCRT_HEAD 0).
//   Change 8 (2026-10-30, mask only, opt-in): VCRT_MEXACT (default 0 = unchanged). 1 = the real phosphor stripe and slot bridge are integrated EXACTLY (rectangles against the 0.5 px Gaussian band-limit: erf differences, A&S 7.1.26) instead of the equal-variance Gaussian stand-ins; peak (Mpk) from the exact integral. Costs about +200 instructions per pixel when on, nothing when off.
//            the whole lattice is scaled up uniformly until a triad spans that many pixels, 0 = strict physical size), VCRT_MWARP (mask laid in the warped glass coordinate Warp(uv); Jacobian by +-0.5 px central differences gives
//            local pitch and band-limit width), VCRT_PANELH (panel native height: integer ratio > 1.49 gives u panel pixels per output pixel, each with its own sub-pixel sequence, mask = mean over them). Lattice is low-passed by a
//            0.5 output px Gaussian (anisotropic, local) before sampling; vertical slot structure fades out below 2-3 px per slot period. TATE swaps the lattice axes (panel sub-pixels stay on output x). Mask mean stays 1
//            (measured on/off 0.998-1.000 at 1080p, 1.000 at 4K, Astro/Blast/Sony).
//   Change 15 (pkg92, 2026-11-16, mask lattice only): new UBO float VCRT_MSCALE (default 1; 0 = pkg91 behaviour, bit-identical, verified max diff 0 on all 8 presets). In-line masks (MTYPE 1 and 2) only: the triad is rounded to a whole number of
//            output pixels (>= VCRT_MPXMIN, >= 2) and the slot period to whole rows (>= 2); the lattice is laid flat from the viewport pixel index (no Warp, MaskGlass or dFdx/dFdy; VCRT_MRAD/MPG/MPGY/MWARP are ignored while on).
//            New vertex output mkG (mm of lattice per output px along x and y, scaled flag); sub-pixel offsets soA..soD use the whole-pixel mm per px. WHY: a real mask is translation-invariant (every triad identical); a 3.84 px (Astro/Aero) or
//            4.27 px (Blast) triad sampled on a 1 px grid beats (25-triad / 96 px super-period, 16-17 % column brightness swing, 5-8 % colour bars), seen by the user as vertical lines of unequal brightness. Measured: spacing std 0.39 -> 0.00 px.
//            Trade: triad width off by the rounding (+4 % Astro/Aero, -6 % Blast); no mask foreshortening on the glass curve. TATE and the delta-dot mask (MTYPE 0) are unchanged. See CHANGELOG_s143_pkg92.txt.
//   Change 16 (pkg93, 2026-11-16, mask colour only): new UBO float VCRT_CHROMA (default 0 = pkg92 behaviour, bit-identical). 1 = the lattice M is collapsed to its luma (0.2126, 0.7152, 0.0722) on all three channels and the depth is limited by the
//            brightest channel (no clipping): the mask then carries no chroma, so a 4:2:2 / 4:2:0 display link has no colour carrier to alias (simulated worst colour cast 16 % -> 0.08 %). Costs the coloured stripe fringe: keep 0 on a 4:4:4 link.
//            See CHANGELOG_s143_pkg93.txt.
//            than 3 output px (one px per R-G-B stripe), applied in the vertex stage (vmpx -> vmml, vTx) and in the fragment stage (mpx_eff -> mm_lat, TATE / hex path). It only acts where the physical triad rounds to < 3 px (<= 2.5 px:
//            1080p, 0.72 mm = 1.92 px; Sony at 1440p); every output with a physical triad >= 2.5 px is bit-identical to pkg125 (measured, max diff 0, 4 tubes at 1440p / 2160p, TATE at 2160p). A lattice drawn larger than the tube's
//            ("forced") (1) keeps the 0.5 px band-limit of the output grid instead of the panel sub-pixel aperture (T3: the enlarged lattice is a band-limited representation, not a sub-pixel sample) and (2) carries the depth the PHYSICAL
//            lattice has after the same band-limit: factor min(1, T(P_phys) / T(P_drawn)), T(P) = exp(-2 pi^2 sigma^2 / P^2), sigma = 0.5 px (T3, no parameter). MSCALE 0 keeps the strictly physical lattice (no mask where unresolvable).
//            WHY: since pkg118 (VCRT_MPXMIN 0) the mask faded to nothing at 1080p (physical triad 1.92 px, below the grid's limit); a 3 px lattice at full depth was the pkg117 pixel-grid (0.58 modulation), rejected in pkg118.

//   Change 18 (pkg204, 2026-12-08, mask depth only; LAW1 chain's pass): ONE headroom-limited mask depth for the three colours. Before: the depth limit kc was computed per colour from that colour's own level, so in a coloured pixel the dimmer
//            channels got a deeper mask than the brightest (peak of every colour pinned to the panel's 1.0 whatever its mean). A mask is geometry: its transmission cannot depend on the colour behind it, and the stripe peaks of a real tube are in
//            the ratio of the colour means. Measured on the user's Sony framebuffer (tan wall, mean linear RGB 0.41 / 0.31 / 0.17): period-4 modulation R 0.52, G 1.01, B 1.69 (pkg203); bench patches, Sony 2160p, Orange: G depth 0.99 / R 0.03.
//            Now kc = min(kc.r, kc.g, kc.b): the brightest channel (the one that would clip) sets the depth for all three. Mean per colour unchanged (M = 1 + kc (M0 - 1)); grey ramp (Sony, 2160p): identical to pkg203 up to code 64, trough/peak +0.005 (128) to +0.03 (192, 224) above that because the grey's channels differ by the white balance, mean light +0.0 to +0.1 %.
//            Trade: where one channel is bright and the others dim, the structure of the dim ones is no deeper than the bright one's.

//   Change 19 (pkg205, 2026-12-08, mask lattice only; LAW1 chain's pass): LATTICE PHASE. The position of the stripes relative to the panel's pixel grid is chosen once per frame in the vertex stage (landscape, in-line masks, triad <= 8 px): the
//            shift (1/8 px steps over one triad) that minimises |F_Y(sampled) - F_Y(ideal)|, F_Y = the Rec.709-weighted fundamental (period = one triad) of the three sub-pixel-sampled colour lattices vs a rectangular stripe of width VCRT_STRIPE/3.
//            Bench model, WOLED R-W-B-G, 4 px triad: luminance fundamental error 28 % (phase 0) -> 3 % (best); rendered Sony 2160p: |F_Y| / ideal 1.16 -> 0.94; slot presets 1.14 -> 0.92 (bridges off). New use of mkH.w; applied in the periodic mean
//            loop and the fragment phase. The panel layout setting (VCRT_SUBPX) must match the panel: the optimum differs by 0.25 px between R-W-B-G and W-B-G-R.
//   Change 20 (pkg205, 2026-12-08, slot mask only, MTYPE 1): SLOT STAGGER PARITY. Adjacent triads carry the same mean light: the mean vertical transmission of each stagger parity (same row samples as the fragment stage) is equalised (mkD.w = parity-1
//            gain relative to parity 0, folded gain into vinv). Measured Astro/Blast 2160p odd/even triad stripe energy 0.931 -> 1.000 (R = G = B); whole-cell mean unchanged. Grille (MTYPE 2) unchanged (bit-identical).

//   Change 21 (pkg206, 2026-12-08, aperture grille only, MTYPE 2): DAMPER WIRES. Two tungsten damper wires lie across the grille stripes at 1/3 and 2/3 of the tube height and shade the phosphor with a thin dark line each.
//            Sourced: tungsten, 10 - 30 um (T2 US5382871A), about 20 um (T2 US6111349A); two wires on a large tube (T2 US5382871A); positions 1/3 and 2/3 (T3, repairfaq / US6166782 class: 2 - 3 wires). Shadow AREA 0.024 mm = 20 um x 1.2 projection
//            (T4 factor; the macro of a real aperture grille (Wikipedia, tube unknown) gives 0.0247 mm: dip 27 % x FWHM 0.093 of a triad x 1.064 x 0.93 mm). Shadow WIDTH sigma = 0.0395 of the triad pitch (T3: that macro's FWHM, scaled with VCRT_PH, T4 scaling).
//            Applied as a factor on the delivered picture (not the veil): 1 - A / (sigma_eff sqrt(2 pi)) exp(-d^2 / 2 sigma_eff^2), sigma_eff^2 = sigma^2 + 0.5^2 + 1/12 px^2 (band-limit and pixel footprint, as for the mask). Peak dip on a pixel centred on a wire: 7.1 % at 2160p, 4.8 % at 1440p, 3.6 % at 1080p (measured on the rows beside a wire on a row boundary: 5.0 / 3.3 / 2.5 %, as modelled; whole-frame light change 0.013 %).
//            Shadow-mask presets (MTYPE 0, 1) have no wires: bit-identical to pkg205 (measured, max diff 0).
//   Change 22 (pkg207, 2026-12-09, mask lattice only; LAW1 chain's pass; Change 21 (damper wires, pkg206) IS included, unchanged): SAMPLING-AWARE FILTER WIDTH AND COLOUR-AWARE PHASE, triads of 4 px and more (2160p). At 2160p the triad is
//            4 output px and each colour is sampled once per px at its own sub-pixel position, so the 3rd harmonic of the stripes aliases onto the fundamental. pkg205 chose the phase from the luminance fundamental alone, which left
//            the colour fundamentals far from the ideal stripe. Now the vertex stage searches the lattice phase AND the filter width (sigma_tot 0.20 ... 0.60 px incl. the stripe box; never sharper than the panel aperture, which
//            is candidate 0) once per frame, minimising the sum of squares of three fundamental errors normalised to their ideals: luminance (Rec.709), R-G, B-(R+G)/2. Equal weights, no acuity assumption (T3 maths).
//            Rendered through RetroArch 1.21.0 + librashader (R-W-B-G, 4 px, grey 128; amplitude kept, phase free): pkg206 -> pkg207 luminance 14 -> 9 %, R-G 24 -> 18 %, B-(R+G)/2 40 -> 28 % (Sony; Astro / Aero / Blast 22 -> 16 %,
//            26 -> 24 %, 44 -> 34 %); shape error with the amplitude divided out: R-G and B-(R+G)/2 33 -> 15 %. Whole-image mean light -0.01 ... -0.02 %, white unchanged to 0.01 %, scanline depth unchanged (< 0.5 %).
//            A 3 px triad (1440p) keeps the pkg205 rule (luminance only, panel aperture): the joint model did not reproduce in the render there (measured worse in absolute error), so it is not applied. 1080p (forced 0.5 px lattice) is
//            unchanged. Layout 6 (WOLED B-W-R-G, LG G5 TV panel) added (one forum source, equal quarter slots assumed, T4 widths). Layout table: 1 RGB, 2 BGR, 3 R-W-B-G, 4 R-G-W-B, 5 W-B-G-R, 6 B-W-R-G; QD-OLED (triangular,
//            vertical offsets) is NOT covered. Mean light per colour unchanged (vinv).
//   Change 24 (pkg210, 2026-12-09, RESTORED in pkg226; it was left behind by the pkg212 rebase on pkg207): the resolution fade smoothstep(2.0, 3.4, triad px) applies only to an ENLARGED lattice (vforced, 1080p), no longer to a PHYSICAL one. At 1440p (3 px triad, the tube's own triad) the fade took 20 % off the stripe depth (render = shader model x 0.790 = smoothstep 0.8018 x headroom 0.985, residual 1e-4 RMS); 2160p (fade already 1 at 4 px) and 1080p (forced) are unchanged. T3 maths, no slider.
//   Change 27 (pkg226) WITHDRAWN in pkg236: the VCRT_LINK 4:4:4 / 4:2:2 link switch (a lattice loop evaluated up to four times plus a depth cap) is removed. It cost frame time on every pixel even with the switch off (PC Engine dropped 60 -> 55 fps on pkg233; pkg225 and pkg235 do not). The colour-neutral mask (VCRT_CHROMA) remains.
//   Change 30 (pkg239 / pkg240, 2026-12-15, mask depth only; pkg240 reads the pixel and two taps at +-1/2 pitch): SCANLINE-LEVEL HEADROOM. The headroom limiter set the mask depth from each output row's own brightness, so the dim trench rows of a scanline kept full depth while its bright centre was capped; trench dots rose with VCRT_MASK_PEAK and the centre could not (Astro, grey 200: trench / centre dot peak 0.79 at 2.5, 0.88 at 4; beam profile alone 0.57 - 0.60). One depth per scanline, from the scanline's peak (brightest channel at the maximum of the beam picture over one line pitch, pixel + 2 taps at +-1/2 pitch); landscape, lines resolved by >= 2.5 rows; uniform pictures unchanged. Mean light unchanged. T3 maths.
//   Change 29 (pkg238, 2026-12-15, mask lattice only, same scope as Change 28): BALANCED LEAST-SQUARES DRIVE. Change 28 projected each colour independently onto the nearest point of its polygon of reachable stripe fundamentals. On the R-W-B-G panel the ideal fundamental (1.87) lies outside the three polygons by different amounts, so the lattice reached 76 % (R), 94 % (G), 82 % (B) of the ideal amplitude with different phase errors: green carried most of the lattice luminance and the 120 deg colour phase relation was lost (measured in the user's captures: fundamental / mean at Mask Peak 4: R 1.21, G 1.57, B 1.30). Now all three colours are driven to the same fraction alpha of their ideal fundamental (alpha = largest fraction all three can reach, phase chosen to maximise it; 0.79 on layout 3, 0.95 on layout 6), at exact ideal phase: the lattice is the ideal lattice at uniform reduced depth, no hue error. Each colour's drive is the sparsest non-negative mean-1 drive (up to 3 panel pixels) with exactly that fundamental. T3 maths; mean light per colour unchanged.
//   Change 28 (pkg223, 2026-12-13, mask lattice only, whole-pixel 4-8 px triads on a 1:1 panel): LEAST-SQUARES SUB-PIXEL DRIVE. For each colour the non-negative mean-1 pixel drive whose stripe fundamental is closest to the ideal stripe (closed-form projection onto the edge of the regular polygon of reachable fundamentals, vertex stage ls_project; phase searched with the pkg207 joint metric) replaces the Gaussian lattice sample. Sum of squared fundamental errors at 2160p: layout 1 0.19 -> 0.006, 3 0.45 -> 0.065, 4 0.20 -> 0.011, 5 0.33 -> 0.065, 6 0.44 -> 0.006. Principle: Platt, Optimal Filtering for Patterned Displays (T2); projection T3. 1080p / 1440p / TATE / forced lattices unchanged.
//   Change 26 (pkg215, 2026-12-12, mask colour only; on pkg207): MASK COLOUR BY PANEL CLASS. VCRT_CHROMA gains a value 2 (default) = the pkg93 colour-neutral lattice (the mask carries the luma of the lattice on all three channels) ONLY on layouts with a white
//            sub-pixel (VCRT_SUBPX 3-6, WOLED); RGB-stripe layouts (1, 2) and pixel-centre (0) keep the RGB lattice. 0 and 1 are unchanged (pkg207 / pkg93 behaviour, bit-identical). WHY: a WRGB panel makes its light from the white sub-pixel, which the TV drives from the grey component
//            of each pixel; a lattice of pure red / green / blue pixels has none, so the TV falls back on the colour sub-pixels (WOLED colours measured far below white: 1% window white 1180 nit vs RGB sum ~417 nit, 10% window 756 nit, TFTCentral; equal only at 100 %). User glass test, KD-55A85 (WOLED),
//            Game mode 4:4:4, flat grey 89 at MASK_PEAK 3 / 6: RGB lattice dimmer with depth (6 darkest), neutral lattice same brightness as no mask. The picture's own colour is untouched; only the lattice's colour fringe is not drawn. Framebuffer light unchanged (linear, vs MASK_PEAK 1: 0.999 / 1.000 / 0.999).
//            Simulated 4:2:2 chroma on the same images: x0.945 / x0.887 (RGB lattice) vs x1.000 (neutral). Grey 160 stays slightly dimmer on the glass with the neutral lattice (TV adaptive processing suspected, not solved).
// pkg128 (2026-11-28, geometry only; LAW1 chain): the 405 mm screen height that was hard-coded here is now the parameter VCRT_SCRH (mm, default 405.0 = MS9-29 / MS-2931, T1: 540.8 x 405.6 mm useful screen), declared in the Chroma, VeilField and Output passes of the LAW1 chain.
//   Default 405.0: every expression is unchanged (measured pkg127 vs pkg128, donna 1080p: Astro and Aero 0 differing pixels; Blast 1 of 1,555,200 pixels by 1/255, a constant-divide rewrite; the A presets run other passes and never read this). The Sony preset sets 487.7 (KV-32XBR48: 32 in viewable 4:3, Sony operating instructions; 4:3 height = 32 x 0.6 in, T1/T2 derived).
//   Scaled with it: mm per output px (mask lattice, dot grain), mm per veil texel (stray-light kernel radii in mm). NOT scaled: the dome constants (MS9-29 mask data, 540.8 x 405.6 mm), the ABL window fraction A_W (cathode pass).
layout(push_constant) uniform Push
{
	float TATE, CORNER_R, CURV_H, CURV_V;
} params;

layout(std140, set = 0, binding = 0) uniform UBO
{
	mat4 MVP;
	vec4 SourceSize;
	vec4 OutputSize;
	vec4 OriginalSize;
	vec4 ChromaPassSize;   // pkg257: the face's own pixel size (the beam / chroma passes are drawn on the face), RetroArch fills it from the alias
	uint FrameCount;
	float PANEL_GAMMA;
	float CURV_C;
	float VCRT_MASK_PEAK;
	float VCRT_DOT_R;
	float VCRT_SUBPX;
	float VCRT_MTYPE;
	float VCRT_PH;
	float VCRT_PV;
	float VCRT_BR;
	float VCRT_STRIPE;
	float VCRT_MRES;
	float VCRT_SCRH;

	float VCRT_MPXMIN;

	float VCRT_PANELH;
	float VCRT_VEILP;
	float VCRT_WHITE;



	float VCRT_MPG;
	float VCRT_MPGY;
	float VCRT_MRAD;
	float VCRT_MD;
	float VCRT_MSCALE;
	float VCRT_CHROMA;
	float VCRT_GAMMA_CAL;
	float FPS_READOUT;
	float FIELD_HZ;
	float MAINS_SEL;
#ifdef _HAS_FRAMETIME_UNIFORMS
	float OriginalFPS;
	uint  FrameTimeDelta;
#endif
} global;

#pragma parameter CORNER_R "          Screen corner radius (x half-width)" 0.02 0.0 0.35 0.01
// RetroArch gives a pass only the parameters that THE PASS ITSELF declares, so every parameter read here is declared here (same names, ranges and defaults as deconvergence.slang):
#pragma parameter TATE "          Tube turned 90 deg (TATE)" 0.0 0.0 1.0 1.0
#pragma parameter CURV_H "          Curvature HORIZONTAL (glass sag across width)" 0.0 0.0 0.25 0.001
#pragma parameter CURV_V "          Curvature VERTICAL (glass sag across height)" 0.0 0.0 0.25 0.001
#pragma parameter CURV_C            "          Curvature CORNER relief (0 = sphere)"      0.2000  0.00 0.60 0.01
#pragma parameter VCRT_MASK_PEAK "          V40 Mask Peak Light" 2.0 1.0 8.0 0.05
#pragma parameter VCRT_DOT_R "          V40 Phosphor Dot Radius mm" 0.175 0.08 0.30 0.01
#pragma parameter VCRT_SUBPX "    V40 Panel Layout 0Off 1RGB 2BGR 3RWBG 4RGWB 5WBGR 6BWRG" 3.0 0.0 6.0 1.0
#pragma parameter VCRT_MTYPE "          V40 Mask 0Delta 1Slot 2Grille" 1.0 0.0 2.0 1.0
#pragma parameter VCRT_PH "          V40 Triad Pitch H mm" 0.72 0.30 1.20 0.01
#pragma parameter VCRT_PV "          V40 Slot Pitch V mm" 0.56 0.30 1.20 0.01
#pragma parameter VCRT_BR "          V40 Slot Bridge Fraction" 0.15 0.0 0.5 0.01
#pragma parameter VCRT_STRIPE "          V40 Stripe Fill of Colour Pitch" 0.60 0.2 1.0 0.01
#pragma parameter VCRT_MRES "          V40 Mask Output Height px 0Auto" 0.0 0.0 4320.0 1.0
#pragma parameter VCRT_SCRH "          V40 Screen Height mm (405 = MS9-29 / MS-2931)" 405.0 200.0 700.0 0.1
#pragma parameter VCRT_MPXMIN "          V40 Mask Min px Per Triad 0Phys" 0.0 0.0 8.0 0.1
#pragma parameter VCRT_MPG "          V40 Mask Pitch Growth H-Edge" 0.125 0.0 0.5 0.01
#pragma parameter VCRT_MPGY "          V40 Mask Pitch Growth V-Edge" 0.0 -0.5 0.5 0.01
#pragma parameter VCRT_MRAD "          V40 Mask Glass Radius mm 0Flat" 0.0 0.0 20000.0 10.0
#pragma parameter VCRT_MD "          V40 Mask Glass View Distance mm 0Ortho" 0.0 0.0 10000.0 50.0
#pragma parameter VCRT_MSCALE "          V40 Mask Whole px 0Phys 1Whole" 1.0 0.0 1.0 1.0
#pragma parameter VCRT_CHROMA "          V40 Mask Colour 0RGB 1Neutral 2WOLED" 2.0 0.0 2.0 1.0
#pragma parameter VCRT_GAMMA_CAL "          V42 Panel gamma calibration pattern 0Off 1On" 0.0 0.0 1.0 1.0
#pragma parameter VCRT_PANELH "          V40 Panel Native Height px" 2160.0 540.0 4320.0 1.0
#pragma parameter VCRT_VEILP "          V40 Glass Veil Percent" 0.66 0.0 5.0 0.05
#pragma parameter VCRT_WHITE "          Display Headroom: CRT White vs SDR Ceiling" 1.0 0.20 1.00 0.005
#pragma parameter PANEL_GAMMA "          Panel gamma (encode exponent)" 2.2 1.0 5.0 0.05
#pragma parameter FPS_READOUT "Show field-rate readout (F fps, B beat Hz, T wall)" 0.0 0.0 1.0 1.0
#pragma parameter FIELD_HZ "Field rate Hz (0 = core fps if known, else 59.94)" 0.0 0.0 75.0 0.01
#pragma parameter MAINS_SEL "Mains hum: 0 Auto (follows field rate), 1 50 Hz, 2 60 Hz" 1.0 0.0 2.0 1.0
#define TATE         params.TATE
#define CORNER_R     params.CORNER_R
#define CURV_H        params.CURV_H
#define CURV_V        params.CURV_V
#define CURV_C      global.CURV_C
#define PANEL_GAMMA    global.PANEL_GAMMA
#define UV_OUT vTexCoord
// pkg256: THE TUBE FACE IS A FIXED RECTANGLE OF THE PANEL.  Beam / chroma passes are drawn on the face itself (absolute rows FACE_H = the panel height, the largest face the panel can show; the 4:3 glass is
// FACE_H x 4/3 wide, 3:4 when the tube is turned (TATE)).  Nothing about the face depends on the viewport RetroArch hands us: this pass places the face, centred, in whatever viewport it is given and the rest is
// the dark bezel (skipped, see main).  With RetroArch set to aspect "Full" and integer scale OFF the viewport is always the whole screen, so the face never moves or changes size with the game, the core's
// aspect, or the frame height; a core frame of any aspect fills the glass, as a raster does.  A viewport smaller than the face shows the whole face minified.  Viewport == face: identity (bit-identical to pkg248).
#define FACE_H (global.ChromaPassSize.y)   // pkg257: the face height is the size of the pass that draws the face: one number, set in the preset (pass 16 rows)
vec4 s249_face() { vec2 want = vec2(floor(FACE_H * ((TATE > 0.5) ? 0.75 : (4.0 / 3.0)) + 0.5), FACE_H); float k = min(1.0, min(global.OutputSize.x / want.x, global.OutputSize.y / want.y)); vec2 sz = (k < 1.0) ? floor(want * k + 0.5) : want; return vec4(sz, 1.0 / sz); }
vec4 g_face;   // pkg251: face geometry evaluated ONCE per invocation at the top of each stage main
#define OUTPUT_SIZE g_face

#define F_LONG ((0.0049))   // pkg148 (see vcrt_veil_field_law1.slang): long-range scatter share; must equal F_LONG there.
#define F_REB ((0.0157))   // T3 (vcrt_veil_field_law1.slang): electron-rebound share of the delivered light; must equal F_REB there. Declared before both stages.
#define F_GRILLE_HIT ((0.25 / 0.82))   // pkg176: grille intercepts ~25 % of the beam vs 82 % for the MS9-29 shadow mask the F_REB Monte Carlo used (T4, see vcrt_veil_field_law1.slang); must equal F_GRILLE_HIT there. Applied when VCRT_MTYPE = 2.
#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;
// V40 rev 9: pixel-invariant mask constants, computed once per vertex instead of once per pixel (GCN/Vega has no scalar float ALU, so UBO-derived float maths in the fragment stage is
// re-done by every pixel; measured with the RADV compiler for gfx90c: about 87 of the 258 mask instructions). The same maths as the fragment stage had, only moved.
layout(location = 1) flat out vec4 mkA;   // OUTPUT_SIZE.xy * mm_lat, mm_lat, 1 / upx
layout(location = 2) flat out vec4 mkB;   // stripe variance c1 = swd^2/12, bridge variance c2 = wbr^2/12, Kx = 0.7213475 ph^2, Ky = 0.7213475 pv^2
layout(location = 3) flat out vec4 mkC;   // ph / sqrt(2 pi), wbr / sqrt(2 pi), 1 / ph, 1 / pv
layout(location = 4) flat out vec4 mkD;   // 1 / (1 - bridge), PEAK - 1, GAIN (1 - VEIL), 0
// V40 rev 11: more pixel-invariant maths moved out of the fragment stage (same formulas, evaluated once per vertex): the two veil mip levels, and the sub-pixel sample offsets for each of the up-to-4 panel pixels per output pixel
layout(location = 5) flat out vec4 mkE;   // veil LOD for the 40 mm box, veil LOD for the 80 mm box, 0, 0
layout(location = 6) flat out vec3 soA;   // sub-pixel offsets (mm of lattice per unit Jx) for panel pixel k = 0 .. 3, colours R, G, B
layout(location = 7) flat out vec3 soB;
layout(location = 8) flat out vec3 soC;
layout(location = 9) flat out vec3 soD;
layout(location = 11) flat out vec4 mkG;   // pkg92: whole-pixel lattice: mm of lattice per output px along x, along y, scaled flag, 0
layout(location = 12) flat out vec4 mkH;   // MASK APERTURE (pack 9): band-limit sigma along x, y in OUTPUT px (0.5, 0.5 = the old Gaussian), peak scale for the headroom limiter, 0
layout(location = 13) flat out vec3 mkI;   // MASK MEAN (pack 9): 1 / (periodic mean of the sampled lattice) per colour (1 = off)
layout(location = 10) flat out vec4 mkF;   // corner() (pkg200): half-extents (output px), corner radius (output px), exact-1 radius |2 uv - 1| of the fast path
// pkg118 (PERF, outputs unchanged): frame constants of the whole-pixel in-line lattice (they depend on nothing per pixel), and the corner fast-path radius were re-derived by every output pixel
layout(location = 14) flat out vec4 mkJ;   // whole-pixel in-line lattice: Ax = ph / sqrt(2 pi sgx2), Ex = 0.7213475 ph^2 / sgx2, Gy = wbr / sqrt(2 pi sgy2), Ey = 0.7213475 pv^2 / sgy2
layout(location = 15) flat out vec4 mkK;   // whole-pixel lattice: res_fade, slot_fade, kdep; w = radius (|2 uv - 1|, both axes) inside which Warp() + corner() is exactly 1 (0 = always evaluate)

// pkg223 LEAST-SQUARES SUB-PIXEL MAPPING (landscape, whole-pixel in-line lattice, one panel pixel per output pixel, triad >= 4 px). Platt (Optimal Filtering for Patterned Displays, MSR 2000): the
// drive of a patterned display is the least-squares fit of the wanted picture through the panel's own sub-pixel sampling, in linear light. Here the wanted picture is the lattice of ONE colour (a stripe of
// width VCRT_STRIPE/3 of a triad at its physical position) and the part of it the eye resolves is its fundamental (period = one triad). The panel pixels p of a triad sample colour c at x_p = p + 0.5 + o_c (o_c: the
// sub-pixel table); a drive d_p >= 0 with mean 1 has the fundamental F = (2/T) sum d_p exp(-i theta_p), theta_p = 2 pi x_p / T, which lies in the regular polygon 2 conv{exp(-i theta_p)}. The nearest
// point of that polygon to the target z* is the projection onto the edge between the two samples that bracket the target's angle; its weights are the drive (everything else 0). Closed form, no search over weights.
// u = continuous sample coordinate of the stripe centre (pixels), z = target fundamental, o = sub-pixel offset (pixels), T = triad width (whole pixels). Returns F; i0w (0..T-1), s = weight of the next pixel.
// pkg238 BALANCED LEAST-SQUARES DRIVE. The polygon vertex of panel pixel p for a colour whose sub-pixel sits at offset o (pixel widths) is V_p = 2 exp(-i 2 pi (p + 0.5 + o) / T).
vec2 ls_vert(int p, float o, float T)
{
   float a = 6.2831853 * (float(p) + 0.5 + o) / T;
   return 2.0 * vec2(cos(a), -sin(a));
}
float ls_cross(vec2 a, vec2 b) { return a.x * b.y - a.y * b.x; }
// largest alpha such that alpha * z lies inside the polygon (the ray from the centre leaves through exactly one edge); z is the target fundamental, o the colour's sub-pixel offset, Tn the triad width in px
float ls_reach(vec2 z, float o, int Tn, float T)
{
   float amax = 1.0e9;
   for (int k = 0; k < 8; ++k) {
      if (k >= Tn) break;
      vec2  a = ls_vert(k, o, T);
      vec2  b = ls_vert((k + 1 < Tn) ? k + 1 : 0, o, T);
      vec2  e = b - a;
      float den = ls_cross(z, e);
      if (abs(den) < 1.0e-12) continue;
      float al = ls_cross(a, e) / den;
      float t  = ls_cross(a, z) / den;
      if (al > 0.0 && t > -1.0e-6 && t < 1.000001) amax = min(amax, al);
   }
   return amax;
}
// drive weights (sum 1, three pixels at most) whose fundamental is exactly P (inside the polygon): of all triangles of polygon vertices that contain P, the one with the largest sum of squared weights (the sparsest drive: it keeps the lattice crest)
void ls_tri(vec2 P, float o, int Tn, float T, out ivec3 ix, out vec3 wt)
{
   float best = -1.0;
   ix = ivec3(0); wt = vec3(1.0, 0.0, 0.0);
   for (int i = 0; i < 8; ++i) {
      if (i >= Tn) break;
      for (int j = 0; j < 8; ++j) {
         if (j <= i) continue;
         if (j >= Tn) break;
         for (int k = 0; k < 8; ++k) {
            if (k <= j) continue;
            if (k >= Tn) break;
            vec2  A = ls_vert(i, o, T), B = ls_vert(j, o, T), C = ls_vert(k, o, T);
            float det = ls_cross(B - A, C - A);
            if (abs(det) < 1.0e-6) continue;
            float wB = ls_cross(P - A, C - A) / det;
            float wC = ls_cross(B - A, P - A) / det;
            float wA = 1.0 - wB - wC;
            if (wA < -1.0e-5 || wB < -1.0e-5 || wC < -1.0e-5) continue;
            vec3  w = max(vec3(wA, wB, wC), vec3(0.0));
            w /= (w.x + w.y + w.z);
            float sc = dot(w, w);
            if (sc > best + 1.0e-6) { best = sc; ix = ivec3(i, j, k); wt = w; }
         }
      }
   }
}

void main()
{
   g_face = s249_face();
   gl_Position = global.MVP * Position;
   // pkg261: the quad is the face plus the beam spot's spill: S6_MARGIN output px on every side (12 px >= 5 sigma_tot of the 0.60 mm spot at 0.2 .. 0.27 mm per px), so the lit edge (Gaussian CDF centred ON the aperture edge, corner())
   // is drawn on both sides of the aperture and the aperture keeps its size. vTexCoord keeps its face-relative value for every pixel (0..1 over the face, slightly outside 0..1 in the margin): the face interior is untouched.
   const float S6_MARGIN = 12.0;
   vec2  s6_S = (g_face.xy + vec2(2.0 * S6_MARGIN)) / g_face.xy;
   gl_Position.xy *= (g_face.xy + vec2(2.0 * S6_MARGIN)) * global.OutputSize.zw;   // pkg258: the quad IS the face (centred): the dark bezel is never rasterised, RetroArch's swapchain pass is cleared to black outside it
   // pkg201: sampling tie-break (ours, measured): the mask-lattice floor()/fract() lands exactly on a cell edge for output pixels whose centre coincides with a lattice boundary; scaling the coordinate by 1 + 1e-5 (0.02 px at 2160p)
   // moves those ties to one side deterministically. Removing it changes ~1 % of pixels (mean 1.3 codes, max 57, mask-cell flips). Pure numerical tie-break, no physical meaning.
   const float UV_TIE_BREAK = 1.0e-5;
   vTexCoord = ((TexCoord - 0.5) * s6_S + 0.5) * (1.0 + UV_TIE_BREAK);   // pkg258: the quad is the face, TexCoord already runs 0..1 over it (was the viewport -> face remap)
   int   vt   = int(global.VCRT_MTYPE + 0.5);
   float vph  = global.VCRT_PH, vpv = global.VCRT_PV, vbr = (vt == 1) ? global.VCRT_BR : 0.0;
   float vmmp = global.VCRT_SCRH / (global.VCRT_MRES > 0.5 ? global.VCRT_MRES : min(OUTPUT_SIZE.x, OUTPUT_SIZE.y));
   // pkg126 WHOLE-PIXEL MINIMUM TRIAD: with the whole-pixel lattice on (VCRT_MSCALE 1, in-line masks) a triad is never drawn narrower than 3 output px (one px per colour stripe: the least the R-G-B stripes can
   // occupy on a pixel grid). It only bites where the physical triad rounds to < 3 px (<= 2.5 px: 1080p, 1.92 px), so 2160p is unchanged; VCRT_MPXMIN above 3 still raises it, MSCALE 0 = strictly physical.
   float vmpx = global.VCRT_MPXMIN;
   if (global.VCRT_MSCALE > 0.5 && vt != 0 && floor(vph / vmmp + 0.5) < 3.0) vmpx = max(vmpx, 3.0);
   float vmml = (vmpx > 0.0) ? min(vmmp, ((vt == 0) ? 0.72 : vph) / vmpx) : vmmp;
   int   vlay = int(global.VCRT_SUBPX + 0.5);
   float vuf  = global.VCRT_PANELH / OUTPUT_SIZE.y;
   float vup  = (vlay > 0 && vuf > 1.49 && abs(vuf - floor(vuf + 0.5)) < 0.02) ? clamp(floor(vuf + 0.5), 1.0, 4.0) : 1.0;
   float vsw  = global.VCRT_STRIPE * vph * (1.0 / 3.0);
   float vwb  = vbr * vpv;
   mkA = vec4(OUTPUT_SIZE.xy * vmml, vmml, 1.0 / vup);
   mkB = vec4(vsw * vsw * (1.0 / 12.0), vwb * vwb * (1.0 / 12.0), 0.7213475 * vph * vph, 0.7213475 * vpv * vpv);
   mkC = vec4(vph * 0.3989423, vwb * 0.3989423, 1.0 / vph, 1.0 / vpv);
   mkD = vec4(1.0 / (1.0 - vbr), global.VCRT_MASK_PEAK - 1.0, 1.0 * (1.0 - (global.VCRT_VEILP * 0.01 + ((global.VCRT_MTYPE > 1.5) ? F_REB * F_GRILLE_HIT : F_REB) + F_LONG)), 1.0);   // .w (pkg205): slot stagger parity gain, triads of parity 1 vs parity 0 (1 = off); was unused since pkg179   // STRAY: direct share 1 - (glass + rebound); .w unused since pkg179 (dither removed)
   float vtmm = global.VCRT_SCRH / global.SourceSize.y;   // mm of glass per texel of the veil texture (= SCREEN_H_MM / textureSize(Source, 0).y)
   // pkg178 (PERF, outputs bit-identical): .z = the glass + rebound + long-range share fv, .w = 1 / PANEL_GAMMA (both were re-derived by every output pixel; flat varying components cost one interpolator move each, a division / sum of uniforms costs more)
   mkE = vec4(clamp(log2(40.0 / vtmm), 0.0, 12.0), clamp(log2(80.0 / vtmm), 0.0, 12.0), global.VCRT_VEILP * 0.01 + ((global.VCRT_MTYPE > 1.5) ? F_REB * F_GRILLE_HIT : F_REB) + F_LONG, 1.0 / PANEL_GAMMA);
   vec3 vsxo = vec3(0.0);   // sub-pixel centre offsets in pixel widths for R, G, B (same table as the fragment stage)
   if      (vlay == 1) vsxo = vec3(-1.0 / 3.0, 0.0, 1.0 / 3.0);
   else if (vlay == 2) vsxo = vec3(1.0 / 3.0, 0.0, -1.0 / 3.0);
   else if (vlay == 3) vsxo = vec3(-0.375, 0.375, 0.125);
   else if (vlay == 4) vsxo = vec3(-0.375, -0.125, 0.375);
   else if (vlay == 5) vsxo = vec3(0.375, 0.125, -0.125);
   else if (vlay == 6) vsxo = vec3(0.125, 0.375, -0.375);   // pkg207: WOLED B-W-R-G (LG G5 TV panel)
   // pkg92 WHOLE-PIXEL LATTICE (VCRT_MSCALE 1, in-line masks only): a real mask is translation-invariant, every triad identical. A 3.84 px triad sampled on a 1 px grid is not (steps 4,4,4,3, beat
   // period 25 triads = 96 px), which shows as vertical lines of unequal brightness. The triad is rounded to a whole number of output pixels (>= MPXMIN, >= 2) and the slot period to whole rows (>= 2),
   // the lattice is laid flat from the pixel index (no glass curvature, no dFdx), so every triad is sampled identically. Whole lattice mm per px follow from the rounded counts.
   float vTx  = max(floor(((vt == 0) ? 0.72 : vph) / vmmp + 0.5), max(floor(vmpx + 0.5), 2.0));
   float vmmx = ((vt == 0) ? 0.72 : vph) / vTx;
   float vTy  = (vt == 1) ? max(floor(vpv / vmmx + 0.5), 2.0) : 1.0;
   float vmmy = (vt == 1) ? vpv / vTy : vmmx;
   bool  vscaled = (global.VCRT_MSCALE > 0.5) && (vt != 0);
   mkG = vec4(vmmx, vmmy, vscaled ? 1.0 : 0.0, global.VCRT_SCRH * (1.0 / 405.0));   // .w (pkg178): mm of glass per unit of the doming offset scale
   // The band-limit sigma was 0.5 output px (box-equivalent 1.73 px) to keep a NON-INTEGER lattice from aliasing (pkg91). The lattice is whole-pixel since pkg92, so there is nothing to suppress and a real panel
   // samples each colour through its own sub-pixel: aperture width w = 1/3 px (RGB stripe), 1/4 px (WOLED), 1 px (no sub-pixel layout; a 4K panel showing 1/u resolution draws each output px as u panel px: w/u), height 1 px.
   // A box of width w has sigma = w / sqrt(12). It adds (in variance) to the phosphor stripe width already in mkB.x / mkB.y, exactly as before. T1 geometry (panel layout), T3 maths.
   float vwap = (vlay == 0) ? 1.0 : ((vlay <= 2) ? (1.0 / 3.0) : 0.25);
   bool  vtate = (TATE > 0.5);   // pkg157: TATE uses the same whole-pixel lattice with the axes swapped (tube x = output y, tube y = output x; panel sub-pixels stay on output x = tube y)
   bool  vsc1 = vscaled;
   // pkg126 SAMPLING-LIMITED LATTICE: where the physical triad rounds to fewer than VCRT_MPXMIN output px (1080p: 1.92 px), the lattice is drawn at VCRT_MPXMIN px, i.e. LARGER than the tube's
   // (T4 stand-in: the physical triad is below the output grid's Nyquist and cannot be shown). Such an enlarged lattice is a band-limited representation, not a panel-sub-pixel sample, so it keeps the
   // 0.5 output px Gaussian band-limit (T3, the pkg91 rule: no harmonic above the sampling Nyquist); a triad that is physical (>= MPXMIN after rounding: 2160p) keeps the panel-aperture sampling unchanged.
   float vTxp = max(floor(((vt == 0) ? 0.72 : vph) / vmmp + 0.5), 2.0);
   bool  vforced = vTx > vTxp + 0.5;
   float vsgx = (vsc1 && !vforced) ? (vtate ? 0.28867513 : vwap * (1.0 / vup) * 0.28867513) : 0.5;   // sigma in output px along the TUBE x axis (landscape: output x; TATE: output y, 1 px)
   float vsgy = (vsc1 && !vforced) ? (vtate ? vwap * (1.0 / vup) * 0.28867513 : 0.28867513) : 0.5;   // along the tube y axis (TATE: output x, the panel sub-pixel aperture)
   vec3  vinv = vec3(1.0);
   float vpkz = 1.0;
   vec4  vlat = vec4(0.0);
   // pkg223: least-squares mapping applies to the in-line lattices drawn at their physical whole-pixel triad (4-8 px), one panel pixel per output pixel, landscape; elsewhere the Gaussian path is unchanged
   bool  vls = vsc1 && (vt != 0) && !vforced && !vtate && (vup < 1.5) && (vTx > 3.5) && (vTx <= 8.0);
   float lsW[24];   // pkg238: balanced drive weight of panel pixel p (0..7) of the triad, colour c: lsW[8 c + p], sum over p = 1
   vec3  lsPk = vec3(0.0), lsW0 = vec3(0.0), lsW1 = vec3(0.0);   // packed pixel indices + triad width, first two weights (for the fragment stage)
   for (int q = 0; q < 24; ++q) lsW[q] = 0.0;
   float vshf = 0.0;   // pkg205 lattice phase, in triad widths (0 = stripes at (c + 0.5) / 3 from the pixel-grid origin)
   if (vsc1) {
      // PER-COLOUR MEAN: with the broad filter the sampled lattice had mean 1 for any phase; with the narrow aperture 3 or 4 samples per triad do not integrate the lattice. The exact periodic mean of the
      // sampled lattice (the same expressions as the fragment stage, over the whole repeat cell: 2 triads in x because the slot stagger alternates per stripe, vTy rows in y, u panel sub-pixel sequences) is
      // formed here (4 vertices, once) and each colour is divided by it, so mean light and white point do not move.
      // pkg207 SAMPLING-AWARE FILTER WIDTH + COLOUR-AWARE PHASE (landscape, in-line masks): with one sample per output px per colour and a triad of 3-8 px the sampled stripes alias (the 3rd harmonic folds onto the
      // fundamental) and the luminance-only phase of pkg205 left red and blue 40 % off (R-W-B-G, 4 px). The filter width (sigma_tot over 0.20 ... 0.60 px, never below the panel aperture) and the phase are now chosen TOGETHER
      // once per frame (triads of 4 px and more; a 3 px triad keeps the pkg205 luminance-only phase and the panel aperture, see Change 22) to minimise the RMS of three fundamental errors, each normalised to its ideal: luminance (Rec.709) and the two colour differences (R-G, B-(R+G)/2). No weighting by acuity (no assumption). T3 maths.
      int   qnk = int(vup + 0.5);
      float vsg_ap = vsgx;   // the sharpest filter the panel allows (its sub-pixel aperture, or 0.5 px where the lattice is enlarged)
      float vsel   = vsgx;
      // pkg205 LATTICE PHASE (landscape only): where the mask sits relative to the panel's pixel grid is free (a tube is not registered to a panel), but it decides how well the sampled lattice reproduces the part of the
      // lattice the eye resolves, its fundamental (period = one triad). Each colour is displayed at its own sub-pixel positions (1 sample per output px per colour), so the three stripes land on the sub-pixel grid at
      // different rounding errors. Measured (bench model of the sampled lattice, WOLED R-W-B-G, 4 px triad): the LUMINANCE fundamental (Rec.709 weights) is 28 % off at phase 0 and 3 % off at the best phase.
      // The phase (in 1/8 output px steps over one triad) that minimises |F_Y(sampled) - F_Y(ideal)| is chosen here, once per frame, from the same Gaussian-stripe expression and sub-pixel table as the fragment stage;
      // F = 2 sum(v exp(-i 2 pi x / P)) / sum(v) per colour (mean-normalised, as vinv), ideal = a rectangular stripe of width VCRT_STRIPE/3 of a triad: 2 sinc(pi w) at the stripe centre. T3 maths, no slider.
      if (!vtate && vTx <= 8.0) {
         const vec3 wlum = vec3(0.2126, 0.7152, 0.0722);
         float wst  = global.VCRT_STRIPE * (1.0 / 3.0);
         float Aid  = (wst > 1e-4) ? 2.0 * sin(3.14159265 * wst) / (3.14159265 * wst) : 2.0;
         vec2  Id0 = Aid * vec2(cos(-1.0471976), sin(-1.0471976));   // ideal fundamentals at phase 0: stripe centres (c + 0.5) / 3 of a triad
         vec2  Id1 = Aid * vec2(cos(-3.1415927), sin(-3.1415927));
         vec2  Id2 = Aid * vec2(cos(-5.2359878), sin(-5.2359878));
         float nY  = length(wlum.x * Id0 + wlum.y * Id1 + wlum.z * Id2);
         float n1  = length(Id0 - Id1);
         float n2  = length(Id2 - 0.5 * (Id0 + Id1));
         float swp = wst * vTx;                                    // phosphor stripe width in output px
         float sbx = swp * swp * (1.0 / 12.0);                     // its box variance (px^2); the filter variance adds to it
         int   nsh = int(8.0 * vTx + 0.5);
         float bestE = 1e9;
         if (vls) {
            // pkg238 BALANCED DRIVE: the three colours are driven to the SAME fraction alpha of their ideal stripe fundamental (the ideal lattice at reduced depth, exact 120 deg spacing, no hue error). alpha is the largest
            // fraction every colour can reach at once: min over R, G, B of the radial reach of the polygon of reachable fundamentals; the lattice phase (1/8 px steps) is the one that maximises it. Each colour's drive is then the
            // sparsest non-negative mean-1 drive on at most three panel pixels with exactly that fundamental. (pkg223 projected each colour independently onto the nearest polygon point: on R-W-B-G that reached 76 / 94 / 82 %
            // of the ideal amplitude for R / G / B with different phase errors, so the lattice was stronger in green than in red and blue.)
            int   lsTn = int(vTx + 0.5);
            float lsA  = -1.0;
            for (int is = 0; is < 64; ++is) {
               if (is >= nsh) break;
               float sht = float(is) * 0.125 / vTx;
               float co = cos(-6.2831853 * sht), si = sin(-6.2831853 * sht);
               vec2  zR = vec2(Id0.x * co - Id0.y * si, Id0.x * si + Id0.y * co);
               vec2  zG = vec2(Id1.x * co - Id1.y * si, Id1.x * si + Id1.y * co);
               vec2  zB = vec2(Id2.x * co - Id2.y * si, Id2.x * si + Id2.y * co);
               float al = min(ls_reach(zR, vsxo.x, lsTn, vTx), min(ls_reach(zG, vsxo.y, lsTn, vTx), ls_reach(zB, vsxo.z, lsTn, vTx)));
               if (al > lsA + 1.0e-6) { lsA = al; vshf = sht; }
            }
            lsA = min(lsA, 1.0);
            float co = cos(-6.2831853 * vshf), si = sin(-6.2831853 * vshf);
            for (int c = 0; c < 3; ++c) {
               vec2  Ic = (c == 0) ? Id0 : ((c == 1) ? Id1 : Id2);
               vec2  zc = lsA * vec2(Ic.x * co - Ic.y * si, Ic.x * si + Ic.y * co);
               ivec3 ixc; vec3 wc;
               ls_tri(zc, vsxo[c], lsTn, vTx, ixc, wc);
               lsW[8 * c + ixc.x] += wc.x; lsW[8 * c + ixc.y] += wc.y; lsW[8 * c + ixc.z] += wc.z;
               lsPk[c] = float(ixc.x + 8 * ixc.y + 64 * ixc.z) + 512.0 * vTx;
               lsW0[c] = wc.x; lsW1[c] = wc.y;
            }
         }
         for (int ic = 0; ic < 12; ++ic) {
            if (vls) break;
            float sgt = 0.20 + 0.04 * float(ic - 1);               // candidate total sigma (px); ic = 0 is the panel aperture itself
            float sp  = (ic == 0) ? vsg_ap : sqrt(max(sgt * sgt - sbx, 0.0));
            if (ic > 0 && (sp < vsg_ap + 1e-4 || vsg_ap > 0.45 || vTx < 3.5)) continue;   // never sharper than the panel aperture; an enlarged (0.5 px) lattice keeps its filter
            float cEx = 0.7213475 * vTx * vTx / (sbx + sp * sp);
            for (int is = 0; is < 64; ++is) {
               if (is >= nsh) break;
               float sht = float(is) * 0.125 / vTx;                // lattice shift in triad widths
               vec3  mS = vec3(0.0), rS = vec3(0.0), iS = vec3(0.0);
               for (int ix = 0; ix < 8; ++ix) {
                  if (float(ix) >= vTx) break;
                  for (int k = 0; k < 4; ++k) {
                     if (k >= qnk) break;
                     for (int c = 0; c < 3; ++c) {
                        float qsp = (vsxo[c] + float(k) - 0.5 * (vup - 1.0)) / vup;
                        float xp  = float(ix) + 0.5 + qsp;
                        float t   = xp / vTx - (0.5 + float(c)) * (1.0 / 3.0) - sht;
                        float f   = t - floor(t + 0.5);
                        float mx  = exp2(-cEx * f * f);
                        float ang = 6.2831853 * xp / vTx;
                        mS[c] += mx; rS[c] += mx * cos(ang); iS[c] -= mx * sin(ang);
                     }
                  }
               }
               vec2 Fr = 2.0 * vec2(rS.x, iS.x) / max(mS.x, 1e-6);
               vec2 Fg = 2.0 * vec2(rS.y, iS.y) / max(mS.y, 1e-6);
               vec2 Fb = 2.0 * vec2(rS.z, iS.z) / max(mS.z, 1e-6);
               float co = cos(-6.2831853 * sht), si = sin(-6.2831853 * sht);
               vec2 dR = Fr - vec2(Id0.x * co - Id0.y * si, Id0.x * si + Id0.y * co);   // error of each colour against the ideal shifted with the lattice
               vec2 dG = Fg - vec2(Id1.x * co - Id1.y * si, Id1.x * si + Id1.y * co);
               vec2 dB = Fb - vec2(Id2.x * co - Id2.y * si, Id2.x * si + Id2.y * co);
               float eY = length(wlum.x * dR + wlum.y * dG + wlum.z * dB) / nY;
               float e1 = length(dR - dG) / n1;
               float e2 = length(dB - 0.5 * (dR + dG)) / n2;
               float e  = (vTx < 3.5) ? eY * eY : eY * eY + e1 * e1 + e2 * e2;   // a 3 px triad: pkg205 rule (luminance fundamental only, panel aperture): the joint model did not reproduce in the render there (pkg207 bench)
               if (e < bestE - 1e-6) { bestE = e; vshf = sht; vsel = sp; }
            }
         }
         if (!vls) vsgx = vsel;
      }
      float fsx = vsgx * vmmx, fsy = vsgy * vmmy;
      float qgx2 = mkB.x + fsx * fsx, qgy2 = mkB.y + fsy * fsy;
      float qrx = inversesqrt(qgx2), qry = inversesqrt(qgy2);
      float qAx = mkC.x * qrx, qEx = mkB.z * qrx * qrx, qGy = mkC.y * qry, qEy = mkB.w * qry * qry;
      float qsf = (vt == 1) ? smoothstep(2.0, 3.0, vpv / vmmy) : 0.0;
      vlat = vec4(qAx, qEx, qGy, qEy);
      int   qnx = int(min(2.0 * vTx, 16.0)), qny = (vt == 1) ? int(min(vTy, 16.0)) : 1;
      vec3  qsum = vec3(0.0), qmax = vec3(0.0);
      for (int ix = 0; ix < 16; ++ix) {
         if (ix >= qnx) break;
         for (int iy = 0; iy < 16; ++iy) {
            if (iy >= qny) break;
            vec3 qpx = vec3(0.0);   // the pixel value: mean over the u panel sub-pixel sequences, as in the fragment stage
            for (int k = 0; k < 4; ++k) {
               if (k >= qnk) break;
               for (int c = 0; c < 3; ++c) {
                  float qsp = (vsxo[c] + float(k) - 0.5 * (vup - 1.0)) / vup;   // sub-pixel offset in output px, along output x (= tube x landscape, tube y TATE)
                  float t  = (float(ix) + 0.5 + (vtate ? 0.0 : qsp)) / vTx - (0.5 + float(c)) * (1.0 / 3.0) - vshf;
                  float ii = floor(t + 0.5);
                  float f  = t - ii;
                  float u  = (float(iy) + 0.5 + (vtate ? qsp : 0.0)) / vTy - 0.5 * (ii - 2.0 * floor(0.5 * ii));
                  float d  = u - floor(u + 0.5);
                  float mx = qAx * exp2(-qEx * f * f);
                  if (vls) {   // pkg223: the drive of this panel pixel (unit mean per colour over the triad), see ls_tri (pkg238)
                     float pi0 = float(ix) - vTx * floor(float(ix) / vTx);
                     mx = vTx * lsW[8 * c + int(pi0 + 0.5)];
                  }
                  float my = 1.0;
                  if (vt == 1) { float g = qGy * exp2(-qEy * d * d); my = 1.0 + qsf * ((1.0 - g) * mkD.x - 1.0); }
                  qpx[c] += (mx * my) / float(qnk);
               }
            }
            qsum += qpx; qmax = max(qmax, qpx);
         }
      }
      vinv = float(qnx * qny) / max(qsum, vec3(1e-6));   // 1 / (periodic mean of the sampled lattice) per colour
      // pkg205 SLOT STAGGER PARITY: the slot bridges of adjacent triads are half a period apart. Sampled on whole rows (3 rows per slot period at 2160p) a half-row offset cannot be represented: the bridge sits on a row
      // centre in one triad and straddles two rows in the next, so adjacent triads carry different mean light (measured, Astro 2160p: odd/even triad energy 0.931, R = G = B). A real slot mask transmits the same through every
      // triad. The mean vertical transmission of each parity (T0, T1: the same row samples as the fragment stage) is formed here and every triad is scaled to their mean Tm: factors r0 = Tm / T0 (folded into vinv)
      // and r1 = Tm / T1 (mkD.w = r1 / r0). The mean of the whole cell is unchanged. Slot masks only (MTYPE 1); T3 maths.
      if (vt == 1) {
         float T0 = 0.0, T1 = 0.0;
         for (int iy = 0; iy < 16; ++iy) {
            if (iy >= qny) break;
            for (int pp = 0; pp < 2; ++pp) {
               float u = (float(iy) + 0.5) / vTy - 0.5 * float(pp);
               float d = u - floor(u + 0.5);
               float g = qGy * exp2(-qEy * d * d);
               float my = 1.0 + qsf * ((1.0 - g) * mkD.x - 1.0);
               if (pp == 0) T0 += my; else T1 += my;
            }
         }
         float Tm = 0.5 * (T0 + T1);
         float vr0 = Tm / max(T0, 1e-6), vr1 = Tm / max(T1, 1e-6);
         vinv *= vr0;
         mkD.w = vr1 / vr0;
      }
      // The headroom limiter works from the lattice PEAK ("peak = VCRT_MASK_PEAK at any resolution"). With a narrow aperture the sampled lattice does not reach the continuous peak mkC.x * qrx * mkD.x, so the peak is the
      // largest sampled (and normalised) value; z = that peak over the continuous one (the fragment stage scales Mpk by it).
      vpkz = max(qmax.r * vinv.r, max(qmax.g * vinv.g, qmax.b * vinv.b)) / (mkC.x * qrx * mkD.x) * max(1.0, mkD.w);   // pkg205: vinv carries r0; the larger parity gain scales the peak
   }
   mkH = vec4(vsgx, vsgy, vpkz, vshf);
   mkI = vinv;
   {  // whole-pixel lattice: the per-frame scalars of the fragment stage (same expressions; only valid when vsc1, which is exactly the fragment's flat_lat condition)
      float vMpk = vlat.x * mkD.x * vpkz;
      mkJ = vlat;
      // pkg126: a lattice drawn larger than the tube's (vforced) carries the depth the PHYSICAL lattice has after the same 0.5 px Gaussian band-limit: T(P) = exp(-2 pi^2 sigma^2 / P^2) is the transmission of
      // a lattice of period P output px, so the factor is T(P_phys) / T(P_drawn) = exp(-2 pi^2 sigma^2 (1/P_phys^2 - 1/P_drawn^2)), <= 1 (T3 maths, sigma 0.5 px = the output band-limit; no slider).
      float vPp = ((vt == 0) ? 0.72 : vph) / vmmp, vPr = vph / vmmx;
      // pkg161: forced-lattice band-limit depth factor removed (user glass w51/1080p Jaguar: faint 3 px cells read as blocks, triads must show)
      float vbl = 1.0;
      mkK = vec4((vforced ? smoothstep(2.0, 3.4, vph / vmmx) : 1.0) * vbl, (vt == 1) ? smoothstep(2.0, 3.0, vpv / vmmy) : 0.0, clamp(mkD.y / max(vMpk - 1.0, 1e-4), 0.0, 1.0), 0.0);
   }
   float vsc = (vscaled ? (vtate ? vmmy : vmmx) : vmml) * (1.0 / vup);   // mm of glass per output px along output x (the panel sub-pixel direction)
   soA = (vsxo + vec3(0.0 - 0.5 * (vup - 1.0))) * vsc;
   soB = (vsxo + vec3(1.0 - 0.5 * (vup - 1.0))) * vsc;
   soC = (vsxo + vec3(2.0 - 0.5 * (vup - 1.0))) * vsc;
   soD = (vsxo + vec3(3.0 - 0.5 * (vup - 1.0))) * vsc;
   // pkg223: with one panel pixel per output pixel (vup = 1) only soA is read, so the least-squares drive rides in the idle soB / soC / soD (see below)
   if (vls) { soB = lsPk; soC = lsW0; soD = lsW1; }   // pkg238: soB = pixel indices (i0 + 8 i1 + 64 i2) + 512 x triad width per colour (the sub-pixel offsets it otherwise holds are < 1), soC / soD = the first two weights (the third is 1 - w0 - w1)
   {  // corner() frame constants (pkg261): edge width, corner radius (output px) and the exact-1 radius for the fast path
      // pkg261: the lit edge is the BEAM SPOT's, not a pixel box. The raster stops where the scan stops; the edge of the lit region is the unit step convolved with the spot (Gaussian, sigma 0.60 mm = the chain's vertical spot, MS9-29 640 dots x 405 lines,
      // T4 band 0.57 .. 0.78) and with the output pixel footprint (box, variance 1/12): sigma_tot^2 = (0.60 / mm_px)^2 + 1/12 output px^2. The profile is the Gaussian CDF (erfc), applied to the light before the mask, so the mask sees a smooth envelope.
      float emm   = global.VCRT_SCRH / min(OUTPUT_SIZE.x, OUTPUT_SIZE.y);                 // mm of glass per output px (same as the mask lattice)
      float esg   = sqrt((0.60 * 0.60) / (emm * emm) + (1.0 / 12.0));                      // sigma_tot (output px)
      vec2  chalf = 0.5 * OUTPUT_SIZE.xy;
      float crad  = clamp(CORNER_R, 0.0, 1.0) * chalf.x;                                  // circular corner of radius CORNER_R x half-width (as before: a circle in pixels)
      // the 50 % point sits ON the aperture edge (the quad carries 12 px of spill outside it, >= 5 sigma); full coverage (>= 1 - 3.2e-5) needs d <= -4 sigma: |p| <= half - 4 sigma on both axes and outside the corner square
      float em    = 4.0 * esg;
      float cr1   = min(min(1.0 - em / chalf.x, 1.0 - em / chalf.y), 1.0 - crad / chalf.x);
      mkF = vec4(esg, 0.0, crad, cr1);
      // pkg118 / pkg168: corner(Warp(uv)) is exactly 1 for every pixel whose warped position is inside the fast-path rectangle. The pkg168 map is p = q (1 + wx u^2 + wy v^2 - wc u^2 v^2) / (1 + w) per axis (u, v = p): for |q| <= rr
      // every term is bounded by (1 + (wx + wy) rr^2) / (1 + w_axis) = the gain at rr, which grows with rr, so a square |2 uv - 1| <= rr maps inside the rectangle when rr * gain(cl) <= the tightest limit cl (same argument as before).
      float cl  = mkF.w - 2e-4;
      float cs2 = (CURV_H + CURV_V) * cl * cl;
      float cgx = (1.0 + cs2) / (1.0 + CURV_H), cgy = (1.0 + cs2) / (1.0 + CURV_V);
      mkK.w = (CURV_H >= 0.0 && CURV_V >= 0.0 && cl > 0.0) ? cl / max(max(cgx, cgy), 1.0) : 0.0;
   }
}

#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 1) flat in vec4 mkA;
layout(location = 2) flat in vec4 mkB;
layout(location = 3) flat in vec4 mkC;
layout(location = 4) flat in vec4 mkD;
layout(location = 5) flat in vec4 mkE;
layout(location = 6) flat in vec3 soA;
layout(location = 7) flat in vec3 soB;
layout(location = 8) flat in vec3 soC;
layout(location = 9) flat in vec3 soD;
layout(location = 12) flat in vec4 mkH;
layout(location = 13) flat in vec3 mkI;
layout(location = 10) flat in vec4 mkF;
layout(location = 11) flat in vec4 mkG;
layout(location = 14) flat in vec4 mkJ;
layout(location = 15) flat in vec4 mkK;
layout(location = 0) out vec4 FragColor;
layout(set = 0, binding = 7) uniform sampler2D Source;      // V40 rev 6: the 1/32-viewport veil texture (vcrt_veil_down.slang, previous pass), mip-mapped for the 40 / 80 mm veil boxes
// (PERF 2026-11-19: the ToneLUT sampler declaration (binding 9) is removed together with the read-back, see below)
layout(set = 0, binding = 10) uniform sampler2D CalText;     // pkg225: the setup chart's text (static 1920 x 1440 image), read only when VCRT_GAMMA_CAL is on
layout(set = 0, binding = 9) uniform sampler2D VeilPass;      // STANDINS item 3: the veil downsample pass (alias); only its texel (0,0) alpha is read (mean mask temperature)
layout(set = 0, binding = 8) uniform sampler2D ChromaPass;  // V40 rev 6: the beam picture (Chroma output, alias), read at lod 0 with an exact bilinear (independent of the alias's filter setting)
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

vec3 fetchChroma(vec2 uv)
{
	// pkg114 (RECON) / pkg115 (RECON-HW): the beam picture is 1400 samples wide (ChromaPass) and is reconstructed to the output pixel with a cubic-convolution kernel along x (cub4_weights); a bilinear read cannot
	// return a peak that falls between two samples (an isolated 1-pixel feature changed height by 2 pct on Astro, 7-12 pct on Sony / Blast with the sample phase).
	// COST (pkg115): the two inner taps of the kernel have the same sign, so they are ONE hardware-bilinear fetch placed at the weighted centre of the pair (weight w1 + w2); the two outer taps are single fetches at
	// texel centres (a bilinear fetch at a texel centre is that texel).  3 fetches for any y: y is the output row grid (ChromaPass is viewport tall) and the sampler interpolates it linearly for free.
	// This needs ChromaPass to be sampled LINEAR: RetroArch samples the output of pass i with the filter of pass i+1, and every law preset sets filter_linear14 = true (this file is law-only).
	vec2  sz = vec2(textureSize(ChromaPass, 0));
	float px = uv.x * sz.x - 0.5;
	float fx = floor(px);
	vec4  w  = cub4_weights(px - fx);
	float s  = 1.0 - w.x - w.w;                           // = w.y + w.z (the weights sum to 1)
	float xc = fx + 0.5 + w.z / (w.y + w.z);              // centre of the inner pair, in texels
	vec2  r  = vec2(1.0 / sz.x, 1.0 / sz.y);
	// no explicit clamps: the sampler is clamp_to_edge (wrap_mode14 of every law preset), which is exactly the edge-texel clamp of the 4 taps
	vec3 c = w.x * texture(ChromaPass, vec2((fx - 0.5) * r.x, uv.y)).rgb + s * texture(ChromaPass, vec2(xc * r.x, uv.y)).rgb + w.w * texture(ChromaPass, vec2((fx + 2.5) * r.x, uv.y)).rgb;
	return max(c, vec3(0.0));
}

// appears at x' = x D / (D + z) to a viewer on the axis at distance D (pinhole projection). Sag surface of the tube face, in normalised coordinates u = x / half-width, v = y / half-height:
//   z = A u^2 + B v^2 - c (A + B) u^2 v^2   (A = sag at the mid-side edge, B = sag at the mid-top edge, c = CURV_C, the corner term; MS9-29 tube spec: A 27.3, B 18.6, corner 37.3 mm -> c 0.187)
// CURV_H = A / D, CURV_V = B / D (dimensionless; D is the viewing distance, a per-chassis constant carried by these two numbers: arcade 1.5 picture widths), CURV_C = c.  The map is solved for the glass position
// of each display position (fixed point, 3 steps: the contraction factor is about 2 z / D = 0.08) and rescaled so the raster mid-edges stay on the picture edge.  Warp(pos): display uv -> glass uv.
vec2 Warp(vec2 pos) {
    vec2  q  = pos * 2.0 - 1.0;
    vec2  w  = max(vec2(CURV_H, CURV_V), vec2(0.0));
    if (TATE > 0.5) w = w.yx;   // pkg171: TATE = tube turned 90 degrees
    float wc = CURV_C * (w.x + w.y);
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

// pkg261: the visible raster ends at the tube's aperture: a rectangle of half-extents (hx, hy) with circular corners of radius R (T1: MS9-29 / MS-2931 useful screen 540.8 x 405.6 mm). The lit edge is the beam spot's: coverage = the Gaussian CDF of the signed
// distance d (px, negative inside) with sigma_tot (spot 0.60 mm and the pixel footprint, vertex stage), centred on the aperture edge (the quad carries 12 px of spill outside it). d is the signed distance to a rounded rectangle (textbook SDF).
// erfc: Abramowitz and Stegun 7.1.26 (|error| <= 1.5e-7). No edge-softness slider.
float s261_erfc(float x) {
	float ax = abs(x), t = 1.0 / (1.0 + 0.3275911 * ax);
	float r = t * (0.254829592 + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429)))) * exp(-ax * ax);
	return (x >= 0.0) ? r : 2.0 - r;
}
float corner(vec2 pos) {
	vec2 p = abs(pos - 0.5) * OUTPUT_SIZE.xy;                         // output px from the screen centre
	vec2 q = p - (0.5 * OUTPUT_SIZE.xy - mkF.z);                     // relative to the inner rectangle (half - R)
	if (max(abs(2.0 * pos.x - 1.0), abs(2.0 * pos.y - 1.0)) <= mkF.w) return 1.0;   // exact fast path: |p| <= half - 4 sigma, clear of the corner arcs (proof at mkF, vertex stage)
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - mkF.z;
	return 0.5 * s261_erfc(d * (0.70710678 / mkF.x));
}


// ---- pkg193b: FIELD-RATE READOUT (diagnostic, FPS_READOUT = 1; default OFF = output unchanged) ------------------------------------------------------------------------------------------
//   Row F: the field rate the beam passes use for the mains-hum phase (same selection as s193_init in the beam core / chroma pass) + where it came from:
//          C = the core's own fps from the frontend (OriginalFPS)      M = manual FIELD_HZ       D = default 59.94 (frontend gave nothing sensible)
//          N = this frontend does not provide OriginalFPS (_HAS_FRAMETIME_UNIFORMS not defined): 59.94 is assumed unless FIELD_HZ is set
//   Row B: the visible mains beat in Hz = fps x distance of (f_mains / fps) to the nearest whole number = the up-down wobble frequency of the scan lines (0.00 = locked, still).
//   Row T: wall-clock rate of THIS shader run = 1e6 / FrameTimeDelta (the time between the last two frames as measured by the frontend); '-----' if the frontend does not provide it.
//          It flickers by a few hundredths frame to frame (frame pacing); it shows what the display / sync actually delivers, which is what the beat really follows in the room.
const uint G193[20] = uint[20](
    31599u, 11415u, 29671u, 29647u, 23497u, 31183u, 31215u, 29257u, 31727u, 31695u,   // 0..9
    2u, 448u, 0u,                                                                       // 10 '.'  11 '-'  12 blank
    31015u, 24557u, 27502u, 27566u, 29842u, 31597u, 31140u);                             // 13 C  14 M  15 D  16 B  17 T  18 N  19 F
float s193_digit_glyph(int g, ivec2 c) {      // c = cell inside the 3 x 5 glyph (x 0..2 left to right, y 0..4 top to bottom)
    uint bits = G193[g];
    int  sh   = 14 - (c.y * 3 + c.x);
    return float((bits >> uint(sh)) & 1u);
}
int s193_char(int row, int col, int fps_i, int beat_i, int wall_i, int src) {
    // fixed layout, 9 columns: label, blank, d d . d d, blank, source letter (row F only)
    if (col == 0) return row == 0 ? 19 : (row == 1 ? 16 : 17);       // F B T
    if (col == 1 || col == 7) return 12;
    int n = row == 0 ? fps_i : (row == 1 ? beat_i : wall_i);
    if (col == 8) return row == 0 ? src : 12;
    if (n < 0) return (col == 4) ? 10 : 11;                           // no data: -- . --
    if (col == 2) return (n / 1000) % 10;
    if (col == 3) return (n / 100) % 10;
    if (col == 4) return 10;
    if (col == 5) return (n / 10) % 10;
    if (col == 6) return n % 10;
    if (col == 8) return row == 0 ? src : 12;
    return 12;
}
vec3 s193_readout(vec3 col, vec2 pix, float outh) {
    float cell = max(1.0, floor(outh / 270.0));                        // 8 px at 2160p: glyph 24 x 40 px
    vec2  p    = pix / cell - vec2(2.0, 2.0);                          // cells, origin = top-left of the box, 2 cells of margin
    const int NC = 9, NR = 3;
    vec2  bs   = vec2(float(NC) * 4.0 + 1.0, float(NR) * 6.0 + 1.0);
    if (p.x < 0.0 || p.y < 0.0 || p.x >= bs.x || p.y >= bs.y) return col;
    // the numbers (same selection as s193_init)
    float fps = global.FIELD_HZ;
    bool  man = fps >= 1.0;
#ifdef _HAS_FRAMETIME_UNIFORMS
    if (!man) fps = global.OriginalFPS;
    float wall = global.FrameTimeDelta > 0u ? 1.0e6 / float(global.FrameTimeDelta) : -1.0;
#else
    if (!man) fps = 0.0;
    float wall = -1.0;
#endif
    bool ok  = fps > 20.0 && fps < 130.0;
    int  src = ok ? (man ? 14 : 13) : 15;                              // M, C, D
#ifndef _HAS_FRAMETIME_UNIFORMS
    if (!man) src = 18;                                                // N
#endif
    float used = ok ? fps : 59.94;
    float mains_hz = (global.MAINS_SEL < 0.5) ? ((used > 55.0) ? 60.0 : 50.0) : ((global.MAINS_SEL < 1.5) ? 50.0 : 60.0);   // pkg267: 0 Auto = the mains of the region the field rate comes from (>55 Hz = 60 Hz mains, else 50 Hz: hum locked, as on a set built for that supply); 1 = 50 Hz (the old default, bit-identical), 2 = 60 Hz
    float a    = fract(mains_hz / used);
    float beat = used * min(a, 1.0 - a);
    int fps_i  = int(clamp(used, 0.0, 99.99) * 100.0 + 0.5);
    int beat_i = int(clamp(beat, 0.0, 99.99) * 100.0 + 0.5);
    int wall_i = wall > 0.0 ? int(clamp(wall, 0.0, 99.99) * 100.0 + 0.5) : -1;
    ivec2 q  = ivec2(floor(p));
    int row  = q.y / 6, cy = q.y - row * 6;
    int colm = (q.x) / 4, cx = q.x - colm * 4;
    float ink = 0.0;
    if (row < NR && colm < NC && cx < 3 && cy < 5) ink = s193_digit_glyph(s193_char(row, colm, fps_i, beat_i, wall_i, src), ivec2(cx, cy));
    return vec3(ink);                                                  // white ink on an opaque black box
}


// ---- pkg225 PANEL SETUP CHART (VCRT_GAMMA_CAL = 1) ---------------------------------------------------------------------------------------------------------------------------------------------------
// The shader encodes light with PANEL_GAMMA and assumes a display that decodes with the same power law, shows true black and clips nothing, maps one output pixel to one panel pixel and takes RGB 4:4:4. This chart lets
// the user bring THE TV to that standard display once, with the TV's own controls; every pattern is an exact 8-bit code that bypasses the whole shader chain (no mask, no veil, no dither), so a correct TV needs no
// shader-side compensation and the chart is independent of every shader setting except PANEL_GAMMA. Layout: a 4:3 box centred in the viewport (rectangles below, in 1920 x 1440 units), text from cal_text_s143.png.
//  1 GAMMA   flat grey (codes 48 72 96 128 160) with an inset of 1 px columns alternating HI and 0, HI = code x 2^(1/PANEL_GAMMA): black emits nothing, so the inset's mean light is (HI/255)^g / 2 against the flat
//            square's (code/255)^g, equal exactly when the display's exponent g = PANEL_GAMMA (standard gamma-pattern method, T2). Inset darker = display exponent below PANEL_GAMMA, brighter = above.
//  2 BLACK / 3 WHITE   near-black and near-white code steps: the display must show true black at 0 without crushing the steps above it, and must not clip the top steps (T4 rules of thumb, dark room).
//  4 PIXEL-EXACT   1 px columns / rows / checker of code 190 and 0: any TV scaling or sharpening shows as bands, shimmer or halos.   5 FULL COLOUR RESOLUTION   1 px columns of red / blue and green / magenta: chroma subsampling blurs them.
//  6 COLOUR   neutral grey steps (colour temperature, enhancers) and the primaries' own gamma insets (code 89 flat, HI / 0 inset): a colour inset that does not vanish while the grey ones do is the TV's colour processing.
// kinds: 0 solid colour, 1 / 2 / 3 columns / rows / checker (on colour P.yzw, off colour Q.xyz), 5 columns with the on colour scaled by 2^(1/PANEL_GAMMA), 6 solid colour = on x 2^(-1/PANEL_GAMMA) (pkg229: the half-light reference swatch inside the 4:4:4 patches).
// pkg229 block 5: 1 px columns fuse at any normal viewing distance, so the 4:4:4 test is a brightness match: green / magenta columns fuse to half of white's light (code 186 at 2.2), red / blue to half of magenta; chroma subsampling lowers the fused light to ~0.54 / ~0.45 of that (simulated 4:2:2 and 4:2:0, linear light at 2.2), a clearly visible step. Columns and rows are made an odd number of pixels so both edges are 'on'.
const int CAL_N = 43;
const vec4 CAL_R[CAL_N] = vec4[CAL_N](
	vec4(0.03333333, 0.12222222, 0.20000000, 0.25416667),
	vec4(0.06458333, 0.15000000, 0.16927083, 0.22638889),
	vec4(0.22500000, 0.12222222, 0.39166667, 0.25416667),
	vec4(0.25625000, 0.15000000, 0.36093750, 0.22638889),
	vec4(0.41666667, 0.12222222, 0.58333333, 0.25416667),
	vec4(0.44791667, 0.15000000, 0.55260417, 0.22638889),
	vec4(0.60833333, 0.12222222, 0.77500000, 0.25416667),
	vec4(0.63958333, 0.15000000, 0.74427083, 0.22638889),
	vec4(0.80000000, 0.12222222, 0.96666667, 0.25416667),
	vec4(0.83125000, 0.15000000, 0.93593750, 0.22638889),
	vec4(0.02083333, 0.40972222, 0.06666667, 0.47083333),
	vec4(0.07291667, 0.40972222, 0.11875000, 0.47083333),
	vec4(0.12500000, 0.40972222, 0.17083333, 0.47083333),
	vec4(0.17708333, 0.40972222, 0.22291667, 0.47083333),
	vec4(0.22916667, 0.40972222, 0.27500000, 0.47083333),
	vec4(0.28125000, 0.40972222, 0.32708333, 0.47083333),
	vec4(0.33333333, 0.40972222, 0.37916667, 0.47083333),
	vec4(0.38541667, 0.40972222, 0.43125000, 0.47083333),
	vec4(0.43750000, 0.40972222, 0.48333333, 0.47083333),
	vec4(0.51041667, 0.40972222, 0.59791667, 0.47083333),
	vec4(0.60416667, 0.40972222, 0.69166667, 0.47083333),
	vec4(0.69791667, 0.40972222, 0.78541667, 0.47083333),
	vec4(0.79166667, 0.40972222, 0.87916667, 0.47083333),
	vec4(0.88541667, 0.40972222, 0.97291667, 0.47083333),
	vec4(0.02083333, 0.61111111, 0.16718750, 0.68819444),
	vec4(0.17708333, 0.61111111, 0.32343750, 0.68819444),
	vec4(0.33333333, 0.61111111, 0.47968750, 0.68819444),
	vec4(0.51041667, 0.61111111, 0.72968750, 0.68819444),
	vec4(0.58854167, 0.63194444, 0.65156250, 0.66666667),
	vec4(0.74479167, 0.61111111, 0.96406250, 0.68819444),
	vec4(0.82291667, 0.63194444, 0.88593750, 0.66666667),
	vec4(0.02083333, 0.82916667, 0.06666667, 0.88472222),
	vec4(0.07291667, 0.82916667, 0.11875000, 0.88472222),
	vec4(0.12500000, 0.82916667, 0.17083333, 0.88472222),
	vec4(0.17708333, 0.82916667, 0.22291667, 0.88472222),
	vec4(0.22916667, 0.82916667, 0.27500000, 0.88472222),
	vec4(0.28125000, 0.82916667, 0.32708333, 0.88472222),
	vec4(0.36458333, 0.82916667, 0.50000000, 0.88472222),
	vec4(0.39583333, 0.83958333, 0.46927083, 0.87430556),
	vec4(0.57291667, 0.82916667, 0.70833333, 0.88472222),
	vec4(0.60416667, 0.83958333, 0.67760417, 0.87430556),
	vec4(0.78125000, 0.82916667, 0.91666667, 0.88472222),
	vec4(0.81250000, 0.83958333, 0.88593750, 0.87430556));
const vec4 CAL_P[CAL_N] = vec4[CAL_N](
	vec4(0.0, 48.0, 48.0, 48.0),
	vec4(5.0, 48.0, 48.0, 48.0),
	vec4(0.0, 72.0, 72.0, 72.0),
	vec4(5.0, 72.0, 72.0, 72.0),
	vec4(0.0, 96.0, 96.0, 96.0),
	vec4(5.0, 96.0, 96.0, 96.0),
	vec4(0.0, 128.0, 128.0, 128.0),
	vec4(5.0, 128.0, 128.0, 128.0),
	vec4(0.0, 160.0, 160.0, 160.0),
	vec4(5.0, 160.0, 160.0, 160.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 1.0, 1.0, 1.0),
	vec4(0.0, 2.0, 2.0, 2.0),
	vec4(0.0, 3.0, 3.0, 3.0),
	vec4(0.0, 4.0, 4.0, 4.0),
	vec4(0.0, 6.0, 6.0, 6.0),
	vec4(0.0, 8.0, 8.0, 8.0),
	vec4(0.0, 12.0, 12.0, 12.0),
	vec4(0.0, 16.0, 16.0, 16.0),
	vec4(0.0, 235.0, 235.0, 235.0),
	vec4(0.0, 240.0, 240.0, 240.0),
	vec4(0.0, 245.0, 245.0, 245.0),
	vec4(0.0, 250.0, 250.0, 250.0),
	vec4(0.0, 255.0, 255.0, 255.0),
	vec4(1.0, 190.0, 190.0, 190.0),
	vec4(2.0, 190.0, 190.0, 190.0),
	vec4(3.0, 190.0, 190.0, 190.0),
	vec4(1.0, 255.0, 0.0, 0.0),
	vec4(6.0, 255.0, 0.0, 255.0),
	vec4(1.0, 0.0, 255.0, 0.0),
	vec4(6.0, 255.0, 255.0, 255.0),
	vec4(0.0, 32.0, 32.0, 32.0),
	vec4(0.0, 64.0, 64.0, 64.0),
	vec4(0.0, 96.0, 96.0, 96.0),
	vec4(0.0, 128.0, 128.0, 128.0),
	vec4(0.0, 192.0, 192.0, 192.0),
	vec4(0.0, 255.0, 255.0, 255.0),
	vec4(0.0, 89.0, 0.0, 0.0),
	vec4(5.0, 89.0, 0.0, 0.0),
	vec4(0.0, 0.0, 89.0, 0.0),
	vec4(5.0, 0.0, 89.0, 0.0),
	vec4(0.0, 0.0, 0.0, 89.0),
	vec4(5.0, 0.0, 0.0, 89.0));
const vec4 CAL_Q[CAL_N] = vec4[CAL_N](
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 255.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(255.0, 0.0, 255.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0),
	vec4(0.0, 0.0, 0.0, 0.0));
vec3 cal_chart(vec2 pix, vec2 osz)
{
	float bw = floor(min(osz.x, osz.y * (4.0 / 3.0)));
	float bh = floor(bw * 0.75);
	vec2  lp = pix - floor((osz - vec2(bw, bh)) * 0.5);
	vec2  bs = vec2(bw, bh);
	vec3  c  = vec3(0.0);
	if (lp.x < 0.0 || lp.y < 0.0 || lp.x >= bw || lp.y >= bh) return c;
	float hs = exp2(1.0 / PANEL_GAMMA);
	for (int i = 0; i < CAL_N; ++i) {
		vec2 a = floor(CAL_R[i].xy * bs + 0.5), b = floor(CAL_R[i].zw * bs + 0.5);
		int  k = int(CAL_P[i].x + 0.5);
		if ((k == 1 || k == 5) && mod(b.x - a.x, 2.0) < 0.5) b.x -= 1.0;
		if (k == 2 && mod(b.y - a.y, 2.0) < 0.5) b.y -= 1.0;
		if (lp.x >= a.x && lp.x < b.x && lp.y >= a.y && lp.y < b.y) {
			vec3 on = CAL_P[i].yzw, off = CAL_Q[i].xyz;
			if      (k == 0) c = on;
			else if (k == 1) c = (mod(lp.x - a.x, 2.0) < 0.5) ? on : off;
			else if (k == 2) c = (mod(lp.y - a.y, 2.0) < 0.5) ? on : off;
			else if (k == 3) c = (mod(lp.x - a.x + lp.y - a.y, 2.0) < 0.5) ? on : off;
			else if (k == 6) c = floor(on / hs + 0.5);
			else             c = (mod(lp.x - a.x, 2.0) < 0.5) ? floor(on * hs + 0.5) : off;
		}
	}
	c *= (1.0 / 255.0);
	return max(c, vec3(textureLod(CalText, lp / bs, 0.0).r * 0.85));
}

void main()
{
   g_face = s249_face();
	vec2 pos1 = UV_OUT.xy;
	vec2 qa   = abs(pos1 * 2.0 - 1.0);
	float f_post = 1.0;   // pkg118: corner(Warp(uv)) is exactly 1 inside the radius mkK.w (vertex stage, proof there); only the frame edge evaluates it
	if (max(qa.x, qa.y) >= mkK.w) f_post = corner(Warp(UV_OUT.xy));   // was f_vig * f_hum * post_br * f_crn with f_vig = f_hum = post_br = 1.0 exactly: the corner factor alone
	if (f_post < 1.0e-5) { FragColor = vec4(0.0, 0.0, 0.0, 1.0); return; }   // pkg261: the spill margin outside the aperture (Gaussian tail < 1e-5 of the light = 0.003 code): black, no shading

	// Input: display-linear light D (ChromaPass exit). Output: one encode, pow(., 1/PANEL_GAMMA).
	vec3 D = max(fetchChroma(pos1), vec3(0.0));
	D *= global.VCRT_WHITE;   // pkg143: DISPLAY HEADROOM (the pkg140 mechanism, default 1.0 = pkg142 bit-identical). The tube's own white (line MEAN) sits at VCRT_WHITE of the display's SDR ceiling so the line crests (1/VCRT_WHITE x the mean at white) are not clipped at code 255.
	// pkg142: the pkg124 purity test (dim-gun scaling of a saturated pixel, T4, VCRT_PUR) is removed: it is not a tube mechanism, and the glass preferred it off. Output with VCRT_PUR 0 (pkg141) is unchanged.
	// PERF 2026-11-19 (agent PERF, this file is LAW1-only): the ToneLUT read-back is REMOVED. Under LAW1 the table (vcrt_tone_lut_phys.slang, LAW1 = 1) is the identity D -> D ("no VCRT_LAW, no 14-knot trim": the gun law is applied once, in the
	// Cathode pass), so this block returned D through 3 sqrt, 6 exact fetches of a 128-bit float texture and a manual lerp per output pixel (8.3 Mpx at 2160p), and only approximately: the piecewise-linear read-back of D = 4 u^2
	// (4096 texels) has a chord error of up to 6e-8 in D (4 / (8 x 4095^2)), and returns 6e-8 instead of 0 for black. The identity is exact and free. Measured effect on the render: see REPORT_PERF (max 1 code, from that 6e-8).
	// Original block (kept for LAW1 = 0 history, deleted from the compiled path):
	//   vec3 tu = sqrt(min(D, vec3(4.0)) * 0.25) * 4096.0 - 0.5; ... D = mix(v0, v1, tf);

	// Shadow-mask triads: SAME lattice as the Chroma dot grain (0.72 mm triad pitch, rows 0.72*sqrt(3)/2, odd rows shifted half a pitch, 405 mm screen height),
	// so a phosphor dot and its grain value sit in the same cell. Each colour's dots form the lattice O_c + i*(P,0) + j*(P/2,RP); the three dots of a triad are
	// mutually A = P/sqrt(3) apart (hexagonal packing).
	const float TP = 0.72, TRP = 0.72 * 0.8660254, TA = 0.72 / 1.7320508, SCREEN_H_MM = 405.0;
	// OUTPUT RESOLUTION: mm per output pixel is the physical screen height over the output height (VCRT_MRES overrides the output height; 0 = auto from the final viewport).
	// If one triad would cover fewer than VCRT_MPXMIN output pixels (a physical 0.72 mm triad is 1.9 px at 1080p on 405 mm), the WHOLE lattice (pitch, slot, bridge, dot) is scaled up
	// uniformly until it does (mm per mask pixel = pitch / VCRT_MPXMIN), so the mask stays visible and resolved at any output resolution; VCRT_MPXMIN = 0 keeps the strict physical size.
	int   mtyp = int(global.VCRT_MTYPE + 0.5);
	float ph   = global.VCRT_PH, pv = global.VCRT_PV, brf = (mtyp == 1) ? global.VCRT_BR : 0.0;
	float mm_px  = global.VCRT_SCRH / (global.VCRT_MRES > 0.5 ? global.VCRT_MRES : min(OUTPUT_SIZE.x, OUTPUT_SIZE.y));
	float mpx_eff = global.VCRT_MPXMIN;   // pkg126: same whole-pixel minimum triad as the vertex stage (3 px where the physical triad rounds to < 3 px; MSCALE 1, in-line masks)
	if (global.VCRT_MSCALE > 0.5 && mtyp != 0 && floor(ph / mm_px + 0.5) < 3.0) mpx_eff = max(mpx_eff, 3.0);
	float mm_lat = (mpx_eff > 0.0) ? min(mm_px, ((mtyp == 0) ? TP : ph) / mpx_eff) : mm_px;   // (hex path only; the in-line path reads the vertex-stage copy mkA)
	// CURVED GLASS: the mask is part of the tube face, the picture is painted on that same face, and ChromaPass already draws the picture warped, so the glass coordinate of the output pixel is
	// Warp(uv) (raster-linear = glass-linear) -- the lattice is laid in that coordinate. Foreshortening at the edges (local pitch in output pixels = pitch / |J|) follows from the Jacobian J of
	// the same map, taken by +-0.5 px central differences (px of glass per px of output). The panel sub-pixels (flat, unwarped) are placed through J as well.
	vec2  w0, Jx, Jy, mmp;
	float fxl, fyl;
	if (mkG.z > 0.5) {   // pkg92 whole-pixel lattice: flat, from the viewport pixel index (no Warp / MaskGlass / derivatives), lattice mm per px from the vertex stage
		Jx = vec2(1.0, 0.0); Jy = vec2(0.0, 1.0);
		mmp = (floor(vTexCoord * OUTPUT_SIZE.xy) + 0.5) * ((TATE > 0.5) ? mkG.yx : mkG.xy);   // pkg157: TATE: output x runs along the tube's y axis, output y along its x axis
		fxl = (TATE > 0.5) ? mkG.y : mkG.x; fyl = (TATE > 0.5) ? mkG.x : mkG.y;
	} else {
		if (1.0 > 0.5) w0 = (TATE > 0.5) ? MaskGlass(vTexCoord.yx, global.VCRT_MPG, global.VCRT_MPGY, global.VCRT_MRAD).yx : MaskGlass(vTexCoord, global.VCRT_MPG, global.VCRT_MPGY, global.VCRT_MRAD);   // Change 13 (experiment, VCRT_MGEO = 0 default: unchanged)
		else                           w0 = mix(vTexCoord, Warp(vTexCoord), 1.0);
		Jx = dFdx(w0) * OUTPUT_SIZE.xy;   // glass px per output px along x / y: the map is smooth, so the screen-space derivative equals the central difference (4 Warp calls saved)
		Jy = dFdy(w0) * OUTPUT_SIZE.xy;
		mmp   = w0 * mkA.xy;                      // = w0 * OUTPUT_SIZE.xy * mm_lat
		fxl = length(Jx) * mkA.z; fyl = length(Jy) * mkA.z;   // mm of glass per output pixel along output x and y
	}
	// TATE: the tube is turned 90 degrees, so the lattice axes (stripes, slot period) run along output y and x: tube axes = output axes swapped. The panel sub-pixels stay on the output x axis.
	bool  tate = TATE > 0.5;
	float fxt = tate ? fyl : fxl, fyt = tate ? fxl : fyl;           // mm of glass per output pixel along the tube's x and y
	// dot centres inside cell (0,0): R (0.24, 0.1039), G (0.24, 0.5196), B (0.60, 0.3118) -- triangle centred on the cell centre
	vec2 O[3] = vec2[3](vec2(0.24, 0.103923), vec2(0.24, 0.519615), vec2(0.60, 0.311769));
	// a dot is a disc of radius R: Gaussian of equal variance (R/2 per axis) widened by the pixel footprint (box, variance w^2/12), unit integral;
	// normalised by the cell area, so the lattice mean of M is exactly 1 at every output resolution and the structure fades to 1 as it stops being resolved
	// PANEL SUB-PIXEL SAMPLING (VCRT_SUBPX = panel layout, left to right): 0 = off (pixel-centre); 1 = RGB stripe; 2 = BGR stripe; 3 = WOLED R-W-B-G; 4 = WOLED R-G-W-B.
	// Each colour's lattice value is taken at the centre of its own sub-pixel and integrated over that sub-pixel's aperture (horizontal footprint (slot width)^2/12, vertical w^2/12).
	// Stripe layouts: 3 slots of w/3. WOLED layouts: 4 equal slots of w/4 (centres -3/8, -1/8, +1/8, +3/8 of the pixel), one of them white. The white sub-pixel is NOT modelled:
	// the TV derives it from the colour values it receives, so only the colour sub-pixels' true positions and widths are used here (position error of the unmodelled white term only).
	int   lay  = int(global.VCRT_SUBPX + 0.5);
	float spx  = lay > 0 ? 1.0 : 0.0;
	vec3  sxo  = vec3(0.0);   // sub-pixel centre offsets from the pixel centre, in pixel widths, for R, G, B
	float wslot = 1.0;
	if      (lay == 1) { sxo = vec3(-1.0 / 3.0, 0.0, 1.0 / 3.0); wslot = 1.0 / 3.0; }
	else if (lay == 2) { sxo = vec3(1.0 / 3.0, 0.0, -1.0 / 3.0); wslot = 1.0 / 3.0; }
	else if (lay == 3) { sxo = vec3(-0.375, 0.375, 0.125);       wslot = 0.25; }
	else if (lay == 4) { sxo = vec3(-0.375, -0.125, 0.375);      wslot = 0.25; }
	else if (lay == 6) { sxo = vec3(0.125, 0.375, -0.375);       wslot = 0.25; }
	else if (lay == 5) { sxo = vec3(0.375, 0.125, -0.125);       wslot = 0.25; }   // WOLED W-B-G-R (RTINGS Sony A8H): R +3/8, G +1/8, B -1/8
	// BAND-LIMIT (output-resolution awareness): the lattice is low-passed by a Gaussian of 0.5 output pixel (sigma) before it is sampled, so no harmonic above the sampling Nyquist survives to alias
	// (measured: low-frequency moire energy with the old 0.07-0.29 px footprint 0.4-7 % of the mask energy, with 0.5 px 0.0-0.4 % at 1080p and 4K for the 0.72 / 0.80 mm triads). The sub-pixel
	// SAMPLE POSITIONS (sxo) are kept; only the filter width is set by the output sampling, not by the 1/4 or 1/3 pixel aperture of the panel.
	// A triad narrower than about 2 px cannot be shown at all (its fundamental folds below Nyquist as a beat): the mask depth fades out between 2.0 and 3.4 px per triad (a = 0: mask off, mean light kept).
	vec3 M = vec3(1.0);
	if (global.VCRT_MASK_PEAK > 1.0001) {   // uniform branch: mask off (peak 1.0) costs nothing
	float sprx  = mkH.x * fxt, spry = mkH.y * fyt;   // pack 9: (0.5, 0.5) = the old band-limit; the whole-pixel in-line lattice uses the panel sub-pixel aperture (vertex stage)      // band-limit sigma along x and y in mm of glass (0.5 output px, local)
	float Mpk;
	float sigx2 = 0.0, sigy2 = 0.0;
	// in-line (slot or grille) lattice: vertical phosphor stripes R,G,B left to right at P_h/3 spacing; slot mask: bridges every P_v, staggered half a period between adjacent stripes
	// variances: stripe width box (swd^2/12 = mkB.x) + the band-limit sprx^2 (the sub-pixel aperture box w^2/12 with w = 3.4641 sprx is exactly sprx^2); bridge width box (mkB.y) + spry^2
	// pkg118: the whole-pixel in-line lattice (MSCALE 1, MTYPE 1/2, not TATE) has per-FRAME constants only (flat_lat): the vertex stage evaluates the same expressions once (mkJ, mkK) instead of every pixel
	bool  flat_lat = (mkG.z > 0.5) && (mtyp != 0);
	float sgx2 = 0.0, sgy2 = 0.0, rsx = 0.0;
	if (!flat_lat) {
		sgx2 = mkB.x + sprx * sprx;
		sgy2 = mkB.y + spry * spry;
		rsx  = inversesqrt(sgx2);                                              // 1 / sigma_x
	}
	if (mtyp == 0) {
		sigx2 = 0.25 * global.VCRT_DOT_R * global.VCRT_DOT_R + sprx * sprx;
		sigy2 = 0.25 * global.VCRT_DOT_R * global.VCRT_DOT_R + spry * spry;
		Mpk = (TP * TRP) / (6.2831853 * sqrt(sigx2 * sigy2));
	} else {
		Mpk = (flat_lat ? mkJ.x : mkC.x * rsx) * mkD.x;                     // ph / sqrt(2 pi sgx2) / (1 - bridge)
	}
	Mpk *= mkH.z;
	float res_fade, slot_fade;
	if (flat_lat) { res_fade = mkK.x; slot_fade = mkK.y; }
	else {
		float triad_px = ((mtyp == 0) ? TP : ph) / fxt;                 // local triad width in output pixels (after the minimum-size scaling and the glass foreshortening)
		float bl_pp = triad_px * mm_lat / mm_px;                          // pkg126: physical triad width in output px at this pixel (same foreshortening)
		float bl_f  = (mpx_eff > 0.0 && mm_lat < mm_px * 0.9999) ? min(1.0, exp(-4.9348022 * (1.0 / (bl_pp * bl_pp) - 1.0 / (triad_px * triad_px)))) : 1.0;
		res_fade = smoothstep(2.0, 3.4, triad_px) * bl_f;                // bites below 3.4 px per triad (the physical triad at 1080p is 1.9 - 2.1 px: mask off, mean kept)
		slot_fade = smoothstep(2.0, 3.0, pv / fyt);                     // slot period in output pixels: the bridge shadow is resolvable above ~2 px
	}
	// PANEL SUB-PIXELS PER OUTPUT PIXEL: a 4K panel showing a lower output resolution by an integer factor u draws every output pixel as u panel pixels, each with its own sub-pixel sequence
	// (centres ((k - (u-1)/2) + sxo)/u in output pixels); the mask is the mean over them. u = 1 for a 1:1 panel, VCRT_SUBPX = 0 and non-integer ratios.
	float uf = global.VCRT_PANELH / OUTPUT_SIZE.y;
	int   upx = (lay > 0 && uf > 1.49 && abs(uf - floor(uf + 0.5)) < 0.02) ? int(clamp(floor(uf + 0.5), 1.0, 4.0)) : 1;
	bool cneut = global.VCRT_CHROMA > 0.5 && (global.VCRT_CHROMA < 1.5 || lay >= 3);   // pkg215 (Change 26): 0 = RGB lattice, 1 = neutral, 2 = neutral on panels with a white sub-pixel (layouts 3-6), RGB lattice on RGB-stripe panels
	float lpsh = 0.0;   // pixel shift of the evaluated lattice sample (output pixels): 0
	M = vec3(0.0);
	if (mtyp == 0) {
	for (int k = 0; k < 4; ++k) {
		if (k >= upx) break;
		float ko = float(k) - 0.5 * float(upx - 1);
	for (int c = 0; c < 3; ++c) {
		vec2 smp = mmp + Jx * (((sxo[c] + ko) / float(upx)) * mm_lat);
		if (tate) smp = smp.yx;
		float jr = floor((smp.y - O[c].y) / TRP);
		float best = 1e9;
		for (int dj = 0; dj < 2; ++dj) {
			float j  = jr + float(dj);
			float sh = 0.5 * TP * mod(j, 2.0);
			float i  = floor((smp.x - O[c].x - sh) / TP + 0.5);
			vec2  dc = vec2(O[c].x + sh + i * TP, O[c].y + j * TRP);
			vec2  dv = smp - dc;
			best = min(best, dv.x * dv.x / sigx2 + dv.y * dv.y / sigy2);
		}
		M[c] += Mpk * exp(-0.5 * best) / float(upx);
	}
	}
	} else {
	// IN-LINE LATTICE, evaluated for the three colours at once (same maths as before, folded): exp(-0.5 a) = exp2(-0.7213475 a); constants hoisted; the slot parity needs two bridge Gaussians, not three.
	float iph = mkC.z, ipv = mkC.w;
	float Ax, Ex, Gy, Ey;
	if (flat_lat) { Ax = mkJ.x; Ex = mkJ.y; Gy = mkJ.z; Ey = mkJ.w; }
	else {
		Ax  = mkC.x * rsx;
		Ex  = mkB.z * rsx * rsx;                                     // exponent per (fractional triad)^2
		float rsy = inversesqrt(sgy2);
		Gy  = mkC.y * rsy;
		Ey  = mkB.w * rsy * rsy;
	}
	float lsT = floor(soB.x * (1.0 / 512.0));   // pkg223 / pkg238: triad width in px when the least-squares drive is on (vertex stage packs it in soB), else 0
	float lsp = floor(vTexCoord.x * OUTPUT_SIZE.x) + lpsh; lsp -= lsT * floor(lsp / max(lsT, 1.0));   // pkg223: pixel index within the triad
	float ib  = mkD.x;
	float sfd = (mtyp == 1) ? slot_fade : 0.0;
	const vec3 xo3 = vec3(0.5, 1.5, 2.5) * (1.0 / 3.0);          // stripe centres in triad widths
	float t0 = (tate ? mmp.y : mmp.x) * iph, jxi = (tate ? Jx.y : Jx.x) * iph;   // phase base and slope along the tube x axis, per pixel
	float u0 = (tate ? mmp.x : mmp.y) * ipv, jyi = (tate ? Jx.x : Jx.y) * ipv;   // along the tube y axis
	for (int k = 0; k < 4; ++k) {
		if (k >= upx) break;
		vec3  so = (k == 0) ? soA : ((k == 1) ? soB : ((k == 2) ? soC : soD));   // = (sxo + (k - (upx-1)/2)) * mm_lat / upx, from the vertex stage
		// AFFINE LATTICE PHASE: the lattice phase is affine in the sub-pixel offset so, t_c = (mx0 + jx*so_c)/ph - xo_c, u_c = (my0 + jy*so_c)/pv - parity, so the per-pixel bases and slopes
		// (TATE axis swap included) are formed ONCE per pixel and each sub-pixel costs one mad per axis (identical maths, re-associated: error <= 1e-4 triad, see REPORT)
		for (int c = 0; c < 3; ++c) {
			float t  = fma(jxi, so[c], t0) - xo3[c] - mkH.w;
			float ii = floor(t + 0.5);
			float f  = t - ii;
			float par = ii - 2.0 * floor(0.5 * ii);
			float u  = fma(jyi, so[c], u0) - 0.5 * par;
			float d  = u - floor(u + 0.5);
			float mxs = Ax * exp2(-Ex * f * f);
			if (lsT > 0.5) {   // pkg238: balanced least-squares drive (vertex stage): colour c of this panel pixel carries weight w of up to three pixels of the triad (unit mean)
				float pk = soB[c] - 512.0 * lsT;
				float q2 = floor(pk * (1.0 / 64.0)); pk -= 64.0 * q2;
				float q1 = floor(pk * 0.125);        float q0 = pk - 8.0 * q1;
				float w0 = soC[c], w1 = soD[c];
				mxs = lsT * ((abs(lsp - q0) < 0.5 ? w0 : 0.0) + (abs(lsp - q1) < 0.5 ? w1 : 0.0) + (abs(lsp - q2) < 0.5 ? 1.0 - w0 - w1 : 0.0));
			}
			float mys = 1.0;
			if (mtyp == 1) {
				float g = Gy * exp2(-Ey * d * d);
				mys = 1.0 + sfd * ((1.0 - g) * ib - 1.0);
			}
			M[c] += (mxs * mys) * mkA.w * mix(1.0, mkD.w, par);   // pkg205: equal mean light in both stagger parities
		}
	}
	}
	M *= mkI;   // pack 9: unit mean per colour of the sampled lattice (vertex stage); mkI = 1 where the aperture is unchanged
	if (cneut) M = vec3(dot(M, vec3(0.2126, 0.7152, 0.0722)));   // pkg93: colour-neutral mask (luma of the lattice on all three channels): no chroma carrier for a 4:2:2 / 4:2:0 link to alias
	M = vec3(1.0) + res_fade * (M - vec3(1.0));
	float kdep = flat_lat ? mkK.z : clamp(mkD.y / max(Mpk - 1.0, 1e-4), 0.0, 1.0);   // panel headroom, not a taste dial: peak = VCRT_MASK_PEAK at any resolution
	// energy-preserving depth limited by headroom: a dot can carry at most the panel's 1.0, so the mask fades out as the pixel's light rises (peak M*Y <= 1) -- no clipping, mean M stays 1
	vec3 kc = vec3(kdep);   // VCRT_HEAD 0 = full requested depth at every level, peaks clip at 1.0 (mean falls at high light, as a real tube's mask does when the dot cannot be driven harder)
	if (1.0 > 0.5) {   // uniform branch. VCRT_HEAD 1 = fade the depth as the light rises (mean kept, no clipping)
		vec3 Yp = mkD.z * D;
		// pkg239 SCANLINE-LEVEL HEADROOM (landscape, scanlines resolved by >= 2.5 output rows): the dots of one scanline are fed by ONE beam, so the mask depth that keeps its brightest dot at the panel ceiling
		// is set by the scanline's PEAK, not by each output row on its own. Per row the dim trench kept full depth while the bright centre was capped, so trench dots rose with VCRT_MASK_PEAK while the centre
		// dots could not (Astro, grey 200: trench / centre dot peak 0.79 at Mask Peak 2.5, 0.88 at 4; the beam profile alone gives 0.57 - 0.60). With one depth per scanline every dot of the line is the beam
		// profile times the same lattice, so trench / centre = the beam ratio at any Mask Peak. The peak is the maximum of the beam picture over one line pitch (the pixel and the two taps at +-1/2 pitch); only the brightest channel is used (it clips first), as the pkg204 depth below. Flat or vertically uniform picture: the maximum is the pixel itself (identical to pkg238). T3 maths.
		float Ypp = max(Yp.r, max(Yp.g, Yp.b));
		float Lrow = OUTPUT_SIZE.y / max(global.OriginalSize.y, 1.0);   // output rows per source line
		if (TATE < 0.5 && Lrow > 2.5) {
			// 2 taps at +-1/2 line pitch (the neighbouring line centres seen from a trench row; for a centre row the pixel itself is the peak)
			float dyl = 0.5 / max(global.OriginalSize.y, 1.0);
			vec3  ta = texture(ChromaPass, vec2(pos1.x, pos1.y - dyl)).rgb;
			vec3  tb = texture(ChromaPass, vec2(pos1.x, pos1.y + dyl)).rgb;
			Ypp = max(Ypp, mkD.z * global.VCRT_WHITE * max(max(ta.r, max(ta.g, ta.b)), max(tb.r, max(tb.g, tb.b))));
		}
		kc = vec3(clamp((1.0 - Ypp) / (max(Ypp, 1e-4) * max(Mpk - 1.0, 1e-4)), 0.0, kdep));   // = (1/Y - 1)/(Mpk - 1); the brightest channel of the scanline peak sets the depth (the pkg204 min over channels is this)
	}
	// pkg204: ONE mask depth for all three colours. The mask is geometry (apertures and a black matrix): its transmission cannot depend on the colour of the light behind it. The per-colour headroom limit above gave the
	// dimmer channels of a coloured pixel a deeper mask than the brightest one (measured on a Sony frame: period-4 depth R 0.52 / G 1.01 / B 1.69 on a tan wall), i.e. a blue-yellow fringe the tube does not have. The brightest
	// channel sets the depth (it is the one that would clip); mean per colour is unchanged (M = 1 + kc (M0 - 1) has mean 1 for any kc).
	kc = vec3(min(kc.r, min(kc.g, kc.b)));
	if (cneut) kc = vec3(min(kc.r, min(kc.g, kc.b)));   // neutral mask: the brightest channel limits the depth, so no channel clips
	M = vec3(1.0) + kc * (M - vec3(1.0));
	}

	// glass veil: a fraction of the light is scattered inside the faceplate (not masked); box-filtered at 40 mm and 80 mm from the mip chain of the input
	// STRAY (2026-11-19): fv = glass halo share + electron-rebound share F_REB (T3, see vcrt_veil_field_law1.slang); Source = VeilField (vcrt_veil_field_law1.slang) = the beam picture convolved with the MIXTURE of the
	// faceplate halo kernel and the rebound kernel (weights fvg : F_REB). The scattered share is removed from the direct light below (1 - fv), so flat fields keep their calibrated level.
	float fv = mkE.z;   // pkg178: same expression, evaluated in the vertex stage
	vec4 veil4 = texture(Source, pos1);
	vec3 veil = veil4.rgb * global.VCRT_WHITE;
	// pkg143: scattered light scales with the picture
	// STANDINS item 3 (2026-11-21): SHADOW-MASK DOMING.  veil4.a = the mask's thermal state h (vcrt_veil_field_law1.slang: heat balance per 6 mm cell, tau 45 s, iron mask).  The bimetal mask supports compensate the UNIFORM expansion (flat fields and
	// whole-frame brightness are untouched); what remains is the difference of the local heat to the mean (mean = vcrt_veil_down_dome.slang texel (0,0) alpha): the mask there is bigger / smaller than its neighbourhood, so its apertures sit displaced radially,
	// the beams land off the phosphor stripes by delta = DOME_D x min(r / DOME_R, 1) x |h - mean| x (cross-stripe share of the radial direction), and the part of the Gaussian beam (sigma_b) that leaves the stripe (width w) is lost on the black matrix:
	//   T(delta) = 0.5 [erf((w/2 - delta) / (sqrt2 sigma_b)) + erf((w/2 + delta) / (sqrt2 sigma_b))],  light factor T(delta) / T(0).
	//   Geometry (T1 NanaoMS929 2-6-2 trio pitch 0.72 mm -> stripe pitch 0.24 mm; stripe fill 0.6 as in the preset's mask model): w = 0.144 mm, sigma_b = 0.040 mm (T4; the guard band per side G = w/2 - 1.2 sigma_b = 0.024 mm = 10 % of the stripe pitch).
	//   The matrix gap (0.096 mm) is wider than the beam, so no light reaches the NEIGHBOURING colour until delta > 0.12 mm: doming here dims, it does not tint.  (Beyond 0.12 mm it would; not reached: the law saturates at DOME_D.)
	//   Amplitude DOME_D = 0.030 mm: the monitor is specified to hold purity with the 180 x 180 mm white window (T1 NanaoMS929 2-3-5, 2-3-1): the rated window (local h - mean = 0.8 after lateral conduction), placed at the worst position
	//   (r >= DOME_R = 197 mm = 2/3 of the half width, where local doming peaks, T2 EP1617455B1 Table 2 point P1) lands the beams at the guard band, G = 0.024 mm (T4 stand-in, bounded by the spec); doming data for the 29 inch class: 34 - 60 um of mask
	//   displacement 12 cm off centre (T2 US6717342B2 Table 2), 255 - 580 um beam movement for uncompensated 51 - 60 cm masks (T2 EP1617455B1 Tables 1, 2).  Effect: a bright window held for minutes loses ~5.5 % at that position, real content < 0.5 %.
	// pkg137: doming is a property of a SHADOW MASK (slot / dot, MTYPE 0 and 1: a thin iron sheet heated by the 80 % of the beam it stops). An aperture grille (MTYPE 2, Sony) is a tensioned wire frame with no domed sheet: the term is off there, not scaled.
	if (global.VCRT_MTYPE < 1.5) {   // pkg178: an aperture grille (MTYPE 2) has no domed mask: dd = 0 and the factor is exactly 1.0, so the block (one fetch, ~25 operations per pixel) is skipped for it
		float h_mean = texelFetch(VeilPass, ivec2(0, 0), 0).a;   // mean of the mask thermal state, written by vcrt_veil_down_dome.slang into texel (0,0)  (NOT readable in the vertex stage: RetroArch drops the chain, pkg118 test)
		bool  dtate = TATE > 0.5;
		vec2  dm = (pos1 - vec2(0.5)) * (dtate ? vec2(405.6, 540.8) : vec2(540.8, 405.6)) * mkG.w;   // pkg137: the mask's physical size follows the tube (VCRT_SCRH; 405 = the MS9-29 / MS-2931 data the constants below are from)
		// dd = DOME_D x min(r / DOME_R, 1) x |h - mean| x |dm.x| / r  =  0.030 x |h - mean| x |dm.x| / max(r, DOME_R)   (identical for r >= 1e-3 mm; the pixel at r < 1e-3 mm does not exist)
		float dd = 0.030 * abs(veil4.a - h_mean) * abs(dtate ? dm.y : dm.x) * inversesqrt(max(dot(dm, dm), 197.0 * 197.0));
		// light factor T(dd) / T(0) with T(d) = 0.5 [erf((w/2 - d) / (sqrt2 sigma_b)) + erf((w/2 + d) / (sqrt2 sigma_b))], w/2 = 0.072 mm, sigma_b = 0.040 mm.  T is even and smooth in d, 0 <= dd <= 0.030 mm (|h - mean| <= 1, h clamped to 0..1
		// in vcrt_veil_field_law1.slang), so it is a polynomial in z = (dd / 0.030)^2: degree 4, fitted on Chebyshev nodes of [0, 0.030]; max error 3.0e-9 (the erf of Abramowitz and Stegun 7.1.26 it replaces has 1.5e-7),
		// F(0) = 1 exactly (the calibrated white already contains T(0)).  Replaces 3 exp, 2 divide, 2 degree-5 polynomials and a branch per pixel.
		float dz = dd * dd * 1111.11111;
		D *= 1.0 + dz * (-8.612620538e-02 + dz * (-9.680267610e-04 + dz * (5.198016765e-04 + dz * -3.386350245e-05)));
	}

	// pkg175: ONE gamma. Every term is combined in linear DELIVERED light (picture x mask + veil, which add linearly) and encoded ONCE with pow(., 1/PANEL_GAMMA), PANEL_GAMMA = the gamma of the user's panel.
	// pkg76 had a second, hidden gamma here (VCRT_PANELG, 2.2): the veil and the mask were encoded for a 2.2 panel while the picture followed PANEL_GAMMA, so at any PANEL_GAMMA other than 2.2 the veil / mask were delivered
	// as light^(PANEL_GAMMA / 2.2) (measured pkg174, PANEL_GAMMA 2.0 on a 2.0 panel: the veil code stayed 10.1 = 1.57e-3 of white instead of 5.6e-4, 2.8x too strong: raised black, washed colours around bright content).
	// With one gamma the delivered light of the picture, the mask and the veil is the same at every PANEL_GAMMA. At PANEL_GAMMA 2.2 (every shipped preset) the output is bit-identical to pkg174.
	vec3 pic   = mkD.z * D * M;   // pkg178: mkD.z = 1.0 * (1.0 - fv), the same value
	if (mtyp == 2) {   // pkg206 DAMPER WIRES (aperture grille only; Change 21 in the header). Two tungsten wires lie across the grille at 1/3 and 2/3 of the tube height and shade the screen.
		bool  wt  = TATE > 0.5;                                    // wires run across the grille stripes: along the tube x axis, so TATE swaps the screen axis
		float wn  = wt ? OUTPUT_SIZE.x : OUTPUT_SIZE.y;            // output px along the tube y axis
		float wy  = (wt ? vTexCoord.x : vTexCoord.y) * wn;         // this pixel's centre along it
		float wmm = global.VCRT_SCRH / wn;                         // mm of glass per output px along it
		float ws2 = 0.0395 * global.VCRT_PH / wmm;                 // shadow sigma in px (T3 macro: FWHM 0.093 of a triad)
		ws2 = ws2 * ws2 + 0.25 + (1.0 / 12.0);                     // plus the 0.5 px band-limit and the pixel footprint, like the mask
		float wk  = (0.024 / wmm) * inversesqrt(6.2831853 * ws2);  // peak of the pixel-integrated shadow: area 0.024 mm / (sigma_eff sqrt(2 pi))
		float we1 = wy - wn * (1.0 / 3.0), we2 = wy - wn * (2.0 / 3.0);
		pic *= 1.0 - wk * (exp2(-0.7213475 * we1 * we1 / ws2) + exp2(-0.7213475 * we2 * we2 / ws2));
	}
	vec3 color = pic + fv * max(veil, vec3(0.0));
	color = min(color, 1.0);
	color = pow(color, vec3(mkE.w));   // pkg178: 1 / PANEL_GAMMA from the vertex stage

	// pkg179: the pkg173 output dither was REMOVED because it masked an aliased veil field (non-monotonic glow under a bright line, fixed at the source in vcrt_veil_field_law1.slang: mip-prefiltered ring quadrature).
	// pkg198: the field is smooth (verified: x128 debug render of the same frame has no steps), but plain rounding of a smooth glow to the 8-bit link makes concentric 1-code CONTOURS around bright objects (user report 2026-12-07,
	// Mystic Defender: a 'disc of light' that grows / shrinks, a 'fog band' that follows objects): invisible on a CRT, an LCD or an OLED lifted by its own black, plainly visible on a true-black OLED at codes 1-20.
	// A tube's light is continuous; the 8-bit link is not. The link is therefore fed floor(c + u) with u in [0, 1) (rectangular dither, one code peak to peak): E[floor(c + u)] = c EXACTLY for every c (T3, signal theory, no tube parameter),
	// so no pixel loses or gains light on average; exact black (c = 0) and full white (c = 255) are never changed (floor(0 + u) = 0, floor(255 + u) = 255); every pixel moves by at most one code. u = interleaved gradient noise
	// (Jimenez 2014) of the output pixel: low-discrepancy, no frame term, so the pattern is fixed to the screen and cannot shimmer or flicker.
	vec3 outc = color * f_post;
	{
		vec2 dp = floor(vTexCoord * OUTPUT_SIZE.xy);
		float du = fract(52.9829189 * fract(dot(dp, vec2(0.06711056, 0.00583715))));
		vec3 dc = outc * 255.0;
		outc = min(floor(dc + du) * (1.0 / 255.0), vec3(1.0));
	}
	// pkg225 PANEL SETUP CHART (VCRT_GAMMA_CAL 1; default 0 = output unchanged, bit-identical): exact-code display targets, no mask / veil / dither, see cal_chart().
	if (global.VCRT_GAMMA_CAL > 0.5) outc = cal_chart(floor(vTexCoord * OUTPUT_SIZE.xy), OUTPUT_SIZE.xy);
	if (global.FPS_READOUT > 0.5) outc = s193_readout(outc, floor(vTexCoord * OUTPUT_SIZE.xy), OUTPUT_SIZE.y);   // pkg193b: diagnostic overlay, OFF by default
	FragColor = vec4(outc, 1.0);
}

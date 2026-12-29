# Retro Perceptual CRT (shaders for RetroArch)

Three hypothetical TVs, one per type of phosphor mask, each with the colors that type of TV is remembered for. The mask is drawn in whole pixels of your screen (3 pixels per triad, 6 on 4K screens), so it never beats against the pixel grid: no moiré, at any resolution. Values come from the [research](https://github.com/KALAVER084/Retro-Perceptual/tree/main/research) behind [Retro Perceptual](https://github.com/KALAVER084/Retro-Perceptual), a Windows CRT simulator.

The shaders follow the same process as [Retro Perceptual](https://github.com/KALAVER084/Retro-Perceptual), a Windows CRT simulator built on libretro cores, in a simpler form: the console's picture becomes an NTSC signal, goes through the cable and the TV's decoder, and lights the tube's phosphors through the beam and the mask. The app goes further (each console's own signal, many more TVs and monitors, a beam that draws line by line), and its [technical document](https://github.com/KALAVER084/Retro-Perceptual/blob/main/docs/technical.md) explains each step with its sources.

These are not models of specific TVs: they are hypothetical TVs built to look right on a modern screen.

## Presets

| TV | Mask | Colors | Preset |
|---|---|---|---|
| Dots | Delta dots, 2 × 2 pixels each | RCA CT-100 (1954): early P22 phosphors, illuminant C white, I and Q demodulators of the 1953 standard | `dots-ct100` |
| Slots | Slot mask (the "bricks" of most TVs) | Commodore 1084S: SMPTE C primaries, 9300 K white, standard decoder axes | `slots-1084s` |
| Grille | Aperture grille, optional damper wires | Trinitron of the family room: SMPTE C primaries, 9300 K white, Sony CXA2025AS decoder (warmer reds and skin), 2-line comb filter | `grille-trinitron` |

The 9300 K white is not adapted to your screen: it looks bluish, as it did in front of those TVs.

One preset per TV, starting on the RGB cable; the cable is a shader parameter (see Cables). The `cables` folder also has a preset for each TV and cable (`dots-ct100-composite`, `grille-trinitron-rf`...), for one-click loading or so RetroArch remembers the cable without saving anything.

## A bit of history

**RCA CT-100 (1954).** RCA started building it in March 1954 in Bloomington, Indiana (sources give dates from the 15th to the 25th), and it reached dealers in April, a few weeks after Westinghouse's set. It was the first color TV made in quantity: about 4,400 to 5,000 units, each with a 15-inch 15GP22 tube behind a red mahogany cabinet. It cost $1,000, a price often compared to that of a new car, at a time when there was little to watch in color (Sound & Vision notes that color broadcasts were limited to NBC stations in 35 cities), so few sold. RCA sold them at a loss and cut the price to $495 when the 21-inch model arrived that December. Many unsold sets were donated to trade schools, which is where most of today's survivors come from. Its decoder follows the brand-new 1953 NTSC standard, with a wide I channel and a narrow Q channel.

**Commodore 1084S (1987–1988).** Commodore's 13-inch monitor for the C64, C128 and Amiga; the 1084S is the model with stereo sound, which suited the Amiga. It took composite, separate luma and chroma (S-Video in all but name) and RGB. The first units were built by Philips, as a variant of its CM8833, and Commodore later moved production to Daewoo and back more than once, with tubes from several makers. A 1991 catalog sold it for $319.

**Sony Trinitron (1968).** Sony announced it on 15 April 1968 and the first set, the 12-inch KV-1310, went on sale in Japan that October. Instead of three guns firing through a sheet with round holes, it used one gun with three beams and a grille of fine vertical wires, which let more of the beam through and gave a brighter picture. The name joins "trinity" and "tron" (electron tube). In 1973 it became the first consumer electronics product to win an Emmy, and Sony went on to sell about 280 million Trinitrons, as TVs and computer monitors, until production ended in 2008. The tall grille wires needed one or more thin horizontal damper wires, depending on the tube's size, to keep them still, which you can see as faint lines on the screen. This pack's grille uses the colors of a 1990s 27-inch family-room set with the Sony CXA2025AS decoder chip, as in the KV-27S25 of 1996.

History sources: [Early Television Museum, CT-100](https://www.earlytelevision.org/Reitan/ct-100_gallery.html); [Wikipedia, CT-100](https://en.wikipedia.org/wiki/CT-100); [Sound & Vision, RCA CT-100](https://www.soundandvision.com/content/rca-ct-100-color-tv); [Commodore 1084S manual (1988)](https://bio.nic.funet.fi/pub/cbm/manuals/monitors/1084S_Color_Monitor_Manual_319650-01_(1988).pdf); [Dave Farquhar, Commodore 1084 monitor](https://dfarq.homeip.net/commodore-1084-monitor/); [Big Book of Amiga Hardware, 1084S](https://bigbookofamigahardware.com/bboah/product.aspx?id=850); [IEEE Spectrum, Sony Trinitron](https://spectrum.ieee.org/the-consumer-electronics-hall-of-fame-sony-trinitron); [Science Museum Group, Sony Trinitron](https://collection.sciencemuseumgroup.org.uk/objects/co8066774/sony-trinitron-colour-television-1969-1970); [Sound & Vision, Sony Trinitron](https://www.soundandvision.com/content/sony-trinitron-television); [Wikipedia, Aperture grille](https://en.wikipedia.org/wiki/Aperture_grille); [CRT Database, Sony KV-27S25](https://crtdatabase.com/crts/sony/sony-kv-27s25).

## The mask in whole pixels

A real tube's mask has a fixed pitch in millimetres (0.42 mm between the slots of a 1084S, for example). On a modern screen that pitch falls on fractions of a pixel, so the mask and the screen's pixels drift in and out of step, and the picture fills with moiré: broad bands of light and dark, or of color, that were never on the tube.

These are hypothetical tubes built the other way round: every triad is exactly 3 pixels of your screen (6 on 4K screens, see below), so each phosphor lands on whole pixels and the pattern repeats in step with the screen. That holds at any screen resolution and any scaling of the game: the mask follows your screen, not the game.

- **Grille:** one phosphor stripe per pixel, red, green and blue. Each stripe covers 60 % of its third of the triad (the 3:2 ratio of the makers' patents); at this size the stripe fills its pixel, with the light that 60 % lets through.
- **Slots:** the same three stripes, cut by bridges every 6 rows that take 20 % of the height, shifted half a slot on every other triad: the "bricks".
- **Dots:** dots of 2 × 2 pixels rotating red, blue and green along each row, with each row of dots shifted one pixel (half a dot), the delta arrangement of the shadow-mask tubes.

The mask concentrates the light without losing it: its average over a triad is the light of the picture without a mask. Where the concentrated light would not fit in your screen's maximum, the mask loses contrast instead of clipping, so pure white shows almost no mask.

What this costs: the triad's size is set by your screen's pixels, not by a real tube. Three pixels are about 0.9 mm on a 27-inch 1080p monitor and 0.7 mm at 1440p, but only 0.47 mm at 4K, too fine to see from a normal distance. So from 1800 lines up the mask doubles by default: each mask pixel becomes 2 × 2, a 6-pixel triad of about 0.95 mm on a 27-inch 4K monitor, still in whole pixels and still free of moiré. The Mask size parameter overrides this. Scaling a screenshot brings the moiré back, so look at screenshots at 100 %.

## Cables

Each preset starts on RGB. To change the cable: Quick Menu → Shaders → Shader Parameters → **Cable** (0 RGB, 1 S-Video, 2 composite, 3 RF). The change applies at once.

RetroArch does not remember parameter changes by itself. To keep a TV on a cable, either load its preset from the `cables` folder, or save your own: Quick Menu → Shaders → Save → Save Shader Preset As… (or save it for the core or the game, so it loads automatically).

- **RGB:** each channel at 4.2 MHz. No encoder or decoder, so the TV's decoder does not change the colors.
- **S-Video:** luma at 4.2 MHz, color at 0.8 MHz (CT-100: I at 1.5 MHz, Q at 0.5 MHz).
- **Composite:** brightness and color in one signal, the color riding on the NTSC subcarrier. The TV takes the color out with a 2 to 4 MHz band-pass and a narrow trap in the luma (±0.31 MHz); what slips through are the dots that crawl along color edges. The Trinitron uses a 2-line comb filter instead: almost full luma detail, with the comb's own artifacts on vertical color changes.
- **RF:** as composite, through the channel band, with snow: white noise from the receiver, new every frame, that also stains the color.

## Parameters

| Parameter | Values |
|---|---|
| TV | 0 dots, 1 slots, 2 grille |
| Cable | 0 RGB, 1 S-Video, 2 composite, 3 RF |
| RF snow | 0 good (35 dB, default), 1 noticeable (29 dB), 2 distant channel (25 dB) |
| Trinitron damper wires | on / off |
| Phosphor mask | on / off |
| Phosphors | 0 the TV's own, 1 RCA CT-100 (1954: early P22, illuminant C white), 2 SMPTE C with 9300 K white (the 1084S and the Trinitron). Only the phosphors and the white change; the mask and the decoder stay the TV's own. |
| Mask size | 0 auto (a 6-pixel triad from 1800 lines up, 3 pixels below), 1 always 3 pixels, 2 always 6 pixels (each mask pixel drawn as 2 × 2) |
| Beam current limiter (ABL) | on (default) / off: a mostly bright picture is dimmed, as the TV's current limiter did |

## Installation

1. Copy the `retro-perceptual-crt` folder into RetroArch's `shaders` folder (inside `shaders_slang`, if you have it).
2. In a game: Quick Menu → Shaders → Load, and pick a `.slangp` preset.
3. It needs a video driver that runs slang shaders (Vulkan, glcore or Direct3D 11/12).

For the mask to look right, run RetroArch at your screen's native resolution. Integer scaling can be on or off: the mask follows your screen's pixels, not the game's.

## How it works

The main presets run 7 passes; the presets in `cables` leave out the signal passes their cable does not use (RGB and S-Video run 5, composite 6, RF 7). The signal passes work on lines of 753 samples (4 × the NTSC color subcarrier over the 52.6 µs of active video), so blur, color dots and snow keep their physical size whatever the game's resolution. Only the tube runs at your screen's resolution.

1. **Encode** (`rp-encode.slang`): the console's RGB as each cable carries it. In composite and RF the color rides on the subcarrier, in one signal with the brightness; RF adds the receiver's snow.
2. **Channel** (`rp-channel.slang`): RF only, the TV channel's 4.2 MHz band (signal and snow together).
3. **Separate** (`rp-separate.slang`): composite and RF only. The TV takes the color out with a band-pass and a narrow trap in the brightness (the trap's leftovers are the dot crawl at the edges), or with a 2-line comb filter on the Trinitron, and demodulates it.
4. **Decode** (`rp-decode.slang`): brightness and color filters (I and Q on the CT-100), each TV's decoder axes, and the tube gamma 2.4 (voltage to light).
5. **Beam current limiter** (`rp-abl-mean.slang`, `rp-abl.slang`): the mean light of the decoded picture, measured in 32 × 24 cells and followed through time with a 55 ms constant, as the TV's current sensor did. Past the limit (47 % of white), the tube lowers the drive of the whole picture: a mostly bright screen looks dimmer, while small bright things in a dark scene keep their full strength.
6. **Tube** (`rp-tube.slang`): the limiter's gain, beam spot (scanlines), the tube's phosphors and white converted to sRGB, and the mask. The beam spot grows with the current, as in Retro Perceptual: dark lines are thinner than bright ones. The mask concentrates the light (its average is the light without a mask); where the concentrated light would not fit in your screen, the mask loses contrast instead of clipping.

RetroArch does not tell the shader which console is running, so the color subcarrier follows the NTSC standard (227.5 cycles per line: the phase flips on each line and each frame). Each real console has its own pattern, which [Retro Perceptual](https://github.com/KALAVER084/Retro-Perceptual) reproduces and this pack does not.

## Data and sources

The full research record, with every value and its source, is in the Retro Perceptual repository: [CRT picture chain record](https://github.com/KALAVER084/Retro-Perceptual/blob/main/research/CRT-picture-chain-record.md) (also as PDF in the same [research folder](https://github.com/KALAVER084/Retro-Perceptual/tree/main/research)). The values this pack uses:

| Value | Source |
|---|---|
| CT-100 phosphors (zinc phosphate red, willemite green, zinc sulfide blue) | RCA, "Phosphors for Cathode-Ray Tubes", TPM-1508A, 1961 |
| CT-100 I and Q bandwidths | Kirkwood and Torre, RCA Review, September 1954 |
| SMPTE C primaries, 9300 K + 27 MPCD white | Standard values; the Philips M34EAQ tube of the 1084S |
| CXA2025AS axes: R-Y 112° × 0.83, G-Y 252° × 0.30 | Sony CXA2025AS datasheet, US axis |
| Beam spot 2.30 × 3.49 mm (27" tube) | RCA patent EP0443582 |
| Phosphor stripe on 60 % of each third of the triad | Makers' patents (3:2 ratio) |
| Damper wires 25 µm, at 1/3 and 2/3 of the height | Sony CTV-25 service manual; US5382871 |
| Snow levels (35, 29 and 25 dB RF; video = RF - 4 dB) | TASO picture-quality grades; Jerrold CATV handbook |
| Current limiter: 1.4 mA mean against 4 mA at white × 0.75 of the time with picture (limit at 47 % of white) | RCA Licensing patent US 5,313,294; 3.5 to 4 mA peak in TV tubes |
| Current limiter time constant, 55 ms | Sony patent US 3,980,822 (50 to 60 ms, 3 or 4 fields) |

Approximations: Gaussian filters with the stated -3 dB bandwidths; the limiter assumes 60 frames per second for its time constant; the mask sizes (3 pixels per triad, 2 × 2 dots, slots 6 pixels tall, all doubled on 4K screens) are chosen for the screen, not measured.

## Related projects

Other projects that also follow the signal from the console to the tube, or study a part of it. Each one makes its own choices, and all of them are worth trying:

- [Lola Retro](https://github.com/zoran123456/lola-retro) by zoran123456: a CRT shader for RetroArch (with versions for Amiberry and 86Box) that simulates the whole chain, from the console's video encoder through the cable, the TV decoder, the beam and the mask to the glass, with presets for each system and TV.
- [crt-beans](https://forums.libretro.com/t/crt-beans-feedback-and-updates/44500): a CRT shader in RetroArch's slang-shaders collection, whose NTSC presets encode the picture into a composite signal and decode it as a TV would.
- [VCRT](https://github.com/oldpainless1234/Oldpainless-CRT-Shaders) by Oldpainless: a 23-pass slang chain that models the tube from the video amplifier and its beam limiter to the glass (beam spot, high-tension sag, phosphor afterglow, mask drawn on your panel's sub-pixels), with presets for Nanao and Eizo arcade monitors and a Sony KV-32XBR48, built for 4K screens.
- [Scanline Classic](https://github.com/anikom15/scanline-classic) by anikom15: a signal-processing and CRT shader package for RetroArch with RGB, S-Video, composite and RF.
- [PlainOldPants's shaders and presets](https://forums.libretro.com/t/plainoldpantss-shader-presets/45498): NTSC shaders that aim for each console's real video signal and colors. Retro Perceptual uses his colorimeter measurements of a 1989 RCA ColorTrak.
- [gamutthingy](https://github.com/ChthonVII/gamutthingy) and [chthons_color_correction](https://github.com/ChthonVII/chthons_color_correction) by ChthonVII: CRT color conversion done carefully, as a LUT generator and as a shader.
- [NTSC-CRT](https://github.com/LMP88959/NTSC-CRT) by EMMIR (LMP88959): NTSC encoding and decoding in C, with sync and color burst detection, used as a filter inside emulators rather than as a shader.
- [Cathode-Retro](https://hackaday.com/2023/11/18/bringing-back-the-crt-tv-experience-in-software): shaders and C++ code that emulate composite video on a CRT.
- The [CRT beam simulator](https://www.libretro.com/index.php/tag/crt/) by Mark Rejhon (Blur Busters) and Timothy Lottes: a RetroArch subframe shader that draws the picture the way the beam does, on screens of 120 Hz or more. Retro Perceptual's F8 mode is built on it.

## License

MIT, like Retro Perceptual. See `LICENSE`.

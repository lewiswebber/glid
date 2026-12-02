//
//  WaveShader.metal
//  Glid
//
//  Created by Lewis Webber on 03/11/2026.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: - Settings
// Everything to tweak is here. Distances are in screen heights (0 is the top of the screen, 1 the bottom) unless
// it says points.

// Blur of the ridges' edges and the light along them: none down to `blurStart`, growing evenly to `maxBlur` points
// at the bottom.
constant constexpr float blurStart = 0.55;
constant constexpr float maxBlur = 150.0;

// The gradient under the ridges, the same as the Glow theme's at the top: black at the top, then the variant's colour
// from the middle down. Where each is, in dark and light mode. The thumbnails have no black, just the colour.
constant constexpr float gradientBlackAtDark = -0.05;
constant constexpr float gradientBlackAtLight = -0.15;
constant constexpr float gradientColourAtDark = 0.5;
constant constexpr float gradientColourAtLight = 0.5;

// The light along each ridge's edge is blended over what is under it with overlay, like Glow's white lights: it
// lifts the middle tones and saturates them. How strong it is, in dark and light mode, and how far it reaches down
// from the edge. `rimGlowColour` is how much of the variant's glow colour the light has instead of white: 0 is white,
// 1 is the glow colour, which saturates more.
constant constexpr float rimStrengthDark = 1.0;
constant constexpr float rimStrengthLight = 1.0;
constant constexpr float rimReach = 0.1;
constant constexpr float rimGlowColour = 0.0;

// The ridges' bodies are blended with black with overlay, like Glow's black lights: deeper blacks and richer colour
// instead of a plain dimming. `bodyDepthShade` is how dark a body gets with the distance from its edge, in dark and
// light mode, reached at `bodyDepthReach`; `bodyToneShade` is how much darker a ridge with a `tone` under 1 is. Each is
// 0 for none, 1 for all.
constant constexpr float bodyDepthShadeDark = 0.9;
constant constexpr float bodyDepthShadeLight = 0.9;
// The same for the thumbnails, in both modes: lighter, as the circle is small.
constant constexpr float bodyDepthShadeThumbnail = 0.2;
constant constexpr float bodyDepthReach = 0.3;
constant constexpr float bodyToneShade = 1.0;

// The bottom fades to the variant's colour, behind the action buttons and the transactions, like the Color theme's (the
// thumbnails too): how much (1 is all the way to the colour at the very bottom), and from where.
constant constexpr float bottomFade = 1.0;
constant constexpr float bottomFadeStart = 0.35;

// Dark mode only: the variant's colour alone is too dark at the bottom for the action buttons to read, so a light is
// blended over it with overlay, like the rim, which lifts it and keeps its colour rather than greying it. How strong it
// is at the very bottom (0 for none), and from where it starts.
constant constexpr float bottomLiftDark = 0.6;
constant constexpr float bottomLiftStart = 0.35;

// The thumbnails stretch the ridge's rise and fall (its slope and waves) by this much around where it crosses the
// middle, so it reaches nearly across the whole circle instead of a part of it. 1 is the same as the background.
constant constexpr float thumbnailRidgeScale = 1.8;

// MARK: - Ridges

/// One ridge: a large smooth fold with a crisp edge. Everything below its edge is the ridge's surface, lit along the
/// edge.
struct Ridge {
    /// Where the edge crosses the middle of the screen, from the top (0) to the bottom (1), and how far it climbs
    /// or falls per screen height going right.
    float baseY;
    float slope;
    /// How far the whole ridge is moved to the right, in screen heights (negative for the left).
    float shiftX;
    /// The edge's two waves: how high they are, how tight, and how fast they move. The speeds are whole numbers, so the
    /// movement repeats exactly every loop (see `WaveRidges` in WaveBackground.swift, which sets how long that is).
    /// To keep a ridge from ever going flat, or tilting the other way, as the waves pass, keep `amp1 * freq1 + amp2 * freq2`
    /// (the most the waves can tilt the edge) under `slope`.
    float amp1, freq1, speed1;
    float amp2, freq2, speed2;
    /// Starts each ridge at a different point of its waves.
    float phase;
    /// How bright the ridge's surface is (under 1 darkens it), and how strong the light along its edge is.
    float tone;
    float rim;
};

constant constexpr int ridgeCount = 2;

constant Ridge ridges[ridgeCount] = {
//    baseY  slope shiftX amp1  freq1 s1  amp2   freq2 s2  phase tone  rim
    { 0.50, -0.30, 0.20, 0.040, 4.0, 2.0, 0.020, 7.0, 4.0, 2.1, 1.00, 0.60 },
    { 0.58,  0.45, 0.00, 0.050, 3.5, 3.0, 0.020, 8.0, 3.0, 4.2, 0.90, 0.70 }
};

/// Where a ridge's edge is at `x`, from the top of the screen.
static float ridgeEdge(Ridge ridge, float screenX, float motion) {
    float x = screenX - ridge.shiftX;
    return ridge.baseY + ridge.slope * x
        + ridge.amp1 * sin(ridge.freq1 * x + ridge.speed1 * motion + ridge.phase)
        + ridge.amp2 * sin(ridge.freq2 * x - ridge.speed2 * motion + ridge.phase * 1.7);
}

/// The overlay blend of `source` over `base`, for each channel: the same as SwiftUI's `.blendMode(.overlay)`.
static float3 overlay(float3 base, float3 source) {
    float3 dark = 2.0 * base * source;
    float3 light = 1.0 - 2.0 * (1.0 - base) * (1.0 - source);
    return select(light, dark, base <= 0.5);
}

/// The gradient at `y`: black, then `colour` from the middle down.
static float3 gradient(float y, float3 colour, bool isDark) {
    float blackAt = isDark ? gradientBlackAtDark : gradientBlackAtLight;
    float colourAt = isDark ? gradientColourAtDark : gradientColourAtLight;
    return mix(float3(0.0), colour, saturate((y - blackAt) / (colourAt - blackAt)));
}

/// The Wave theme's background: a few silky ridges over a gradient, in one pass.
///
/// `motion` is where the ridges are in their loop, as an angle from 0 to 2π, so it keeps its precision as a float.
/// `bounds` is the view's x, y, width and height. `baseColor` is the variant's gradient colour and `glowColor` its glow.
/// `isDark` is 1 in dark mode, 0 in light. `isThumbnail` is 1 for the small circles in the theme switcher, which leave
/// out the back ridge, the black at the top and the dark mode lift at the bottom, shade the ridge's body less and
/// stretch the ridge (`thumbnailRidgeScale`), so that they show just the shape; 0 for the background.
[[ stitchable ]] half4 waveRidges(
    float2 position, half4 currentColor, float4 bounds, float motion, half4 baseColor, half4 glowColor, float isDark, float isThumbnail
) {
    float2 size = bounds.zw;
    // In screen heights, with x from the middle of the screen.
    float x = (position.x - size.x / 2) / size.y;
    float y = position.y / size.y;
    float pixel = 1.0 / size.y;
    bool dark = isDark > 0.5;
    bool thumbnail = isThumbnail > 0.5;
    // The thumbnails draw the front ridge alone.
    int firstRidge = thumbnail ? ridgeCount - 1 : 0;

    // How soft edges are at this height, in screen heights: 0 down to `blurStart`, then growing to `maxBlur` points.
    float soft = maxBlur * saturate((y - blurStart) / (1.0 - blurStart)) / size.y;

    float3 base = float3(baseColor.rgb);
    float3 rimLight = mix(float3(1.0), float3(glowColor.rgb), rimGlowColour);

    // Each ridge's surface is made from the backdrop alone, not from what is under it, so a ridge is solid and the
    // ridges behind it don't show through. Only its soft edge blends with them.
    float3 backdrop = thumbnail ? base : gradient(y, base, dark);
    float3 colour = backdrop;

    for (int i = firstRidge; i < ridgeCount; i++) {
        Ridge ridge = ridges[i];
        float edge = ridgeEdge(ridge, x, motion);
        if (thumbnail) {
            edge = ridge.baseY + (edge - ridge.baseY) * thumbnailRidgeScale;
        }

        // How far below the edge this point is.
        float below = y - edge;
        // A one pixel soft edge, so it is crisp without stair steps, as wide as the blur where there is one.
        float cover = smoothstep(-(pixel + soft), pixel + soft, below);

        // The body gets darker the further it is from its edge, and darker still if the ridge's tone is under 1. It is
        // blended with black with overlay, which keeps the colour rich while it deepens.
        float depth = saturate(below / bodyDepthReach);
        float depthShade = thumbnail ? bodyDepthShadeThumbnail : (dark ? bodyDepthShadeDark : bodyDepthShadeLight);
        float shade = saturate(depth * depthShade + (1.0 - ridge.tone) * bodyToneShade);
        float3 surface = mix(backdrop, overlay(backdrop, float3(0.0)), shade);

        // The light along the edge, stronger in some places than others, blended with overlay. Blurred, it spreads wider
        // and gets weaker, as light does when it is blurred.
        float along = 0.5 + 0.5 * sin(x * 2.5 + ridge.phase);
        float spread = sqrt(rimReach * rimReach + soft * soft);
        float rim = ridge.rim * (dark ? rimStrengthDark : rimStrengthLight) * (rimReach / spread)
            * exp(-max(below, 0.0) / spread) * (0.4 + 0.6 * along);
        surface = mix(surface, overlay(surface, rimLight), saturate(rim));

        colour = mix(colour, surface, cover);
    }

    // The bottom fades to the variant's colour, behind the action buttons and the transactions.
    colour = mix(colour, base, bottomFade * smoothstep(bottomFadeStart, 1.0, y));

    // In dark mode, lifted so the action buttons show.
    if (dark && !thumbnail) {
        colour = mix(colour, overlay(colour, float3(1.0)), bottomLiftDark * smoothstep(bottomLiftStart, 1.0, y));
    }

    return half4(half3(colour), 1.0h);
}

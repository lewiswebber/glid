//
//  GlowShader.metal
//  Glid
//
//  Created by Lewis Webber on 02/11/2026.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// The overlay blend of `source` over `base`, for each channel: the same as SwiftUI's `.blendMode(.overlay)`.
static half3 overlay(half3 base, half3 source) {
    half3 dark = 2.0h * base * source;
    half3 light = 1.0h - 2.0h * (1.0h - base) * (1.0h - source);
    return select(light, dark, base <= 0.5h);
}

/// The Glow theme's lights, drawn over the layer under them (the gradient) in one pass, in place of a blurred circle
/// view for each light.
///
/// `lights` holds six numbers for each light, one light after the other:
/// the centre's x and y, the circle's radius, the blur's radius, the colour (0 black, 1 white), and how solid it is.
/// Each is blended over what is under it with overlay, in order, like the views were.
[[ stitchable ]] half4 glow(float2 position, SwiftUI::Layer layer, device const float *lights, int count) {
    half4 base = layer.sample(position);
    half3 colour = base.rgb;

    for (int i = 0; i + 5 < count; i += 6) {
        float2 centre = float2(lights[i], lights[i + 1]);
        float radius = lights[i + 2];
        float sigma = max(lights[i + 3], 1.0);
        half tone = half(lights[i + 4]);
        float alpha = lights[i + 5];

        // A circle blurred by `sigma`: a soft edge, which a logistic curve follows closely (it is close to the normal
        // curve a blur is made of). A blur also spreads the circle thin when it is small next to it, so the edge is
        // scaled down by how much of its middle is left: 1 - exp(-radius^2 / (2 sigma^2)), the exact value there.
        float distanceFromCentre = distance(position, centre);
        float edge = 1.0 / (1.0 + exp(-1.702 * (radius - distanceFromCentre) / sigma));
        float edgeAtCentre = 1.0 / (1.0 + exp(-1.702 * radius / sigma));
        float middleLeft = 1.0 - exp(-(radius * radius) / (2.0 * sigma * sigma));
        float coverage = edge * middleLeft / edgeAtCentre * alpha;

        colour = mix(colour, overlay(colour, half3(tone)), half(coverage));
    }

    return half4(colour * base.a, base.a);
}

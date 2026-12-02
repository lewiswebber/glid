//
//  GlowBackground.swift
//  Glid
//
//  Created by Lewis Webber on 31/10/2026.
//

import SwiftUI

/// The Glow theme's background: a gradient in the variant's colours with soft lights drifting over it.
/// It draws its own gradient rather than using the Color theme's, so the two themes can change independently.
///
/// The lights are drawn by a Metal shader (`GlowShader.metal`) in one pass over the gradient, not as blurred views.
struct GlowBackground: View {
    let variant: ThemeVariant
    /// The moment to draw, in seconds, from the shared `BackgroundClock`, and the size of the screen.
    let time: TimeInterval
    let size: CGSize
    @Environment(\.colorScheme) private var colorScheme

    /// One light. Positions are fractions of the screen, from the design (a 402 x 874 screen); the diameters are
    /// those of the design's circles.
    private struct Light {
        /// 1 for a white light, 0 for a black one.
        let tone: Float
        /// How solid the light is, in dark and light mode.
        let darkOpacity: Double
        let lightOpacity: Double
        let diameter: CGFloat
        /// The middle of the path it circles on.
        let centre: CGPoint
        /// The path's width and height from its middle: a circle when equal, an oval when not.
        let orbitRadii: CGSize
        /// Where on the lap it starts, in degrees, so the lights aren't at the same point of their paths.
        let startAngle: Double
        /// How much it swells and shrinks as it goes, where 0.1 is 10%.
        let scaleChange: CGFloat
        /// The least and most it is blurred, as it goes between the two.
        let blurRadii: ClosedRange<CGFloat>
    }

    private static let lights = [
        Light(
            tone: 1, darkOpacity: 1, lightOpacity: 0.8, diameter: 600, centre: CGPoint(x: 0.5, y: 0.2),
            orbitRadii: CGSize(width: 50, height: 20), startAngle: 0, scaleChange: 0.7, blurRadii: 80...140
        ),
        Light(
            tone: 0, darkOpacity: 1, lightOpacity: 1, diameter: 400, centre: CGPoint(x: 0.3, y: 0.2),
            orbitRadii: CGSize(width: 100, height: 30), startAngle: 180, scaleChange: 0.6, blurRadii: 70...120
        ),
        Light(
            tone: 0, darkOpacity: 0.6, lightOpacity: 0.5, diameter: 250, centre: CGPoint(x: 0.4, y: 0.4),
            orbitRadii: CGSize(width: 50, height: 50), startAngle: 90, scaleChange: 0.2, blurRadii: 40...80
        ),
        Light(
            tone: 1, darkOpacity: 0.6, lightOpacity: 0.4, diameter: 300, centre: CGPoint(x: 0.6, y: 0.4),
            orbitRadii: CGSize(width: 50, height: 50), startAngle: -90, scaleChange: 0.2, blurRadii: 40...80
        )
    ]

    /// How solid every light is, on top of its own opacity.
    private let lightOpacity = 0.7
    /// Seconds for one lap round a light's path, and for its blur to go from one end of its range and back. A swell
    /// or shrink takes this long each way.
    private let lapDuration = 4.0

    /// Where the lights are depends only on the time, not on when this view appeared. A background that is
    /// swapped for another (swiping to another wallet, picking a variant) then shows the lights exactly where the
    /// one it replaces has them, so the two fade across without the lights jumping.
    var body: some View {
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
            .layerEffect(
                ShaderLibrary.glow(.floatArray(shaderLights(at: time, in: size))),
                maxSampleOffset: .zero
            )
    }

    /// Background gradient, from the top (location 0) to the bottom (location 1): black at the top, the variant's
    /// colour in the middle, and grey at the bottom, lighter in light mode. Both modes use the variant's dark colour.
    private var stops: [Gradient.Stop] {
        let isDark = colorScheme == .dark
        return [
            .init(color: Color(hex: 0x000000), location: isDark ? -0.2 : -0.3),
            .init(color: variant.darkGradientColor, location: isDark ? 0.5 : 0.4),
            .init(color: Color(hex: isDark ? 0x7C7C7C : 0xBBBBBB), location: isDark ? 0.9 : 1)
        ]
    }

    /// The lights as the shader reads them, six numbers each: the centre's x and y, the circle's radius, the blur's
    /// radius, the colour, and how solid it is.
    private func shaderLights(at time: TimeInterval, in size: CGSize) -> [Float] {
        // The same for every light, so worked out once.
        let lapProgress = time.truncatingRemainder(dividingBy: lapDuration) / lapDuration
        let swell = 0.5 - 0.5 * cos(.pi * time / lapDuration)
        let blurSwell = 0.5 - 0.5 * cos(2 * .pi * time / lapDuration)
        let isDark = colorScheme == .dark

        return Self.lights.flatMap { light -> [Float] in
            let angle = Angle.degrees(light.startAngle + 360 * lapProgress).radians
            let centreX = size.width * light.centre.x + light.orbitRadii.width * cos(angle)
            let centreY = size.height * light.centre.y + light.orbitRadii.height * sin(angle)
            let radius = light.diameter / 2 * (1 + light.scaleChange * swell)
            let blurRadius = light.blurRadii.lowerBound + (light.blurRadii.upperBound - light.blurRadii.lowerBound) * blurSwell
            let opacity = (isDark ? light.darkOpacity : light.lightOpacity) * lightOpacity
            return [Float(centreX), Float(centreY), Float(radius), Float(blurRadius), light.tone, Float(opacity)]
        }
    }
}

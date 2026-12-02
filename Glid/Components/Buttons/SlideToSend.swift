//
//  SlideToSend.swift
//  Glid
//

import SwiftUI

/// A track with a thumb to slide across to confirm, like iOS's slide to power off. Letting go before the end sends the
/// thumb back; reaching it calls `onComplete` once.
struct SlideToSend: View {
    let title: LocalizedStringKey
    let onComplete: () -> Void

    /// How far the thumb has been dragged.
    @State private var offset: CGFloat = 0
    @State private var isComplete = false
    /// Counts completions, to trigger the haptic.
    @State private var completeCount = 0

    /// The gap between the thumb and the edge of the track.
    private let inset = UISettings.spacingXS
    /// The thumb is as big as the Close button, and the track is its size with the gap round it.
    private let thumbSize = PillSize.xl.height
    private var height: CGFloat { thumbSize + inset * 2 }
    /// How much the thumb holds back: 1 follows the finger exactly, and more is heavier.
    private let resistance: CGFloat = 1.3
    /// How far across the thumb has to be when let go to count, as a share of the way.
    private let completionThreshold: CGFloat = 0.85

    /// How long a band of light takes to cross the title, how long it waits before the next one, in seconds, and how
    /// wide it is as a share of the title.
    private let shimmerDuration = 2.0
    private let shimmerPause = 1.0
    private let shimmerWidth: CGFloat = 0.5

    @Environment(\.colorScheme) private var colorScheme

    /// How strong the title is outside the band and inside it. The band is the lighter of the two in both modes: brighter
    /// in dark mode, where the text is white, and fainter in light mode, where it is black.
    private var baseOpacity: Double { colorScheme == .dark ? 0.4 : 0.8 }
    private var bandOpacity: Double { colorScheme == .dark ? 1 : 0.3 }

    /// The title, with a band of lighter text sweeping across it from left to right, over and over, like the iOS slide to
    /// unlock. The base text is only seen outside the band, and the band's text only inside it, each through a gradient.
    private var shimmeringTitle: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let cycleTime = time.truncatingRemainder(dividingBy: shimmerDuration + shimmerPause)
            // Past the end of the sweep the band rests off the title, until the next one starts.
            let phase = CGFloat(min(cycleTime / shimmerDuration, 1))
            titleText
                .foregroundStyle(.primary.opacity(baseOpacity))
                .mask { band(phase: phase, isInverted: true) }
                .overlay {
                    titleText
                        .foregroundStyle(.primary.opacity(bandOpacity))
                        .mask { band(phase: phase, isInverted: false) }
                }
        }
    }

    /// The band as a mask: a soft strip moving across the title, or everything but it.
    private func band(phase: CGFloat, isInverted: Bool) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width * shimmerWidth
            let strip = LinearGradient(colors: [.clear, .white, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: width)
                .offset(x: -width + (proxy.size.width + width) * phase)
            if isInverted {
                ZStack(alignment: .leading) {
                    Color.white
                    strip.blendMode(.destinationOut)
                }
                .compositingGroup()
            } else {
                strip
            }
        }
    }

    private var titleText: some View {
        Text(title)
            .appFont(.small)
            .textCase(.uppercase)
    }

    var body: some View {
        GeometryReader { proxy in
            let travel = max(proxy.size.width - thumbSize - inset * 2, 1)

            ZStack(alignment: .leading) {
                // Fades as the thumb moves over it.
                shimmeringTitle
                    .frame(maxWidth: .infinity)
                    .opacity(max(1 - offset / travel * 2, 0))

                Circle()
                    .fill(.black.opacity(UISettings.blackOpacity))
                    .frame(width: thumbSize, height: thumbSize)
                    .overlay {
                        PillIcon.next
                            .foregroundStyle(.white)
                    }
                    .offset(x: inset + offset)
                    // Measured in the screen's coordinates, as the thumb moves with the finger.
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .global)
                            .onChanged { value in
                                guard !isComplete else { return }
                                // The thumb lags a little behind the finger, more at the start, and meets it at the end,
                                // so there is some resistance as it is pulled.
                                let fraction = min(max(value.translation.width / travel, 0), 1)
                                offset = travel * pow(fraction, resistance)
                            }
                            .onEnded { _ in
                                guard !isComplete else { return }
                                if offset >= travel * completionThreshold {
                                    withAnimation(.smooth(duration: 0.2)) { offset = travel }
                                    complete()
                                } else {
                                    withAnimation(.spring(duration: 0.4, bounce: 0.2)) { offset = 0 }
                                }
                            }
                    )
            }
            .frame(height: height)
            .background { FlatBackground(shape: Capsule()) }
        }
        .frame(height: height)
        .sensoryFeedback(.success, trigger: completeCount)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if !isComplete { complete() } }
    }

    private func complete() {
        isComplete = true
        completeCount += 1
        onComplete()
    }
}

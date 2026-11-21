import SwiftUI

private final class BatterySheenPhase {
    var lastTime: TimeInterval?
    var phase: Double = 0

    func advance(to time: TimeInterval, speed: Double) -> Double {
        if let lastTime {
            let dt = min(max(time - lastTime, 0), 0.1)
            var next = (phase + dt * speed).truncatingRemainder(dividingBy: 1.0)
            if next < 0 { next += 1.0 }
            phase = next
        }
        lastTime = time
        return phase
    }
}

// MARK: - Battery Bar

struct BatteryBarView: View {
    let percentage: Int?
    let scenario: PowerScenario

    @Environment(\.colorScheme) private var colorScheme
    @State private var sheenPhase = BatterySheenPhase()

    private var isAnimated: Bool {
        scenario == .charging || scenario == .discharging || scenario == .underpowered
    }

    var body: some View {
        GeometryReader { geo in
            let fillWidth = max(percentage == nil ? 0 : 20, geo.size.width * normalizedPercentage)
            let clampedFillWidth = min(geo.size.width, fillWidth)

            ZStack(alignment: .leading) {
                // Recessed track
                Capsule()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08))
                    .overlay {
                        Capsule()
                            .strokeBorder(
                                colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.07),
                                lineWidth: 0.5
                            )
                    }

                // Animated scenario-colored fill
                if percentage != nil {
                    TimelineView(.animation(paused: !isAnimated)) { timeline in
                        Canvas { ctx, size in
                            let rect = CGRect(origin: .zero, size: size)
                            let palette = scenario.barPalette

                            // Base gradient
                            ctx.fill(
                                Path(rect),
                                with: .linearGradient(
                                    Gradient(colors: [palette.primary, palette.secondary]),
                                    startPoint: CGPoint(x: 0, y: rect.midY),
                                    endPoint: CGPoint(x: size.width, y: rect.midY)
                                )
                            )

                            // Purely horizontal smooth bell-curve sheen
                            if isAnimated {
                                let time = timeline.date.timeIntervalSinceReferenceDate
                                let span = max(size.width * 1.5, 90)
                                let direction: Double = scenario == .discharging ? -1.0 : 1.0
                                let phase = sheenPhase.advance(to: time, speed: 0.22 * direction)
                                let offset = CGFloat(phase) * span

                                let sheen = StreamPalette.smoothBellGradient(
                                    color: palette.highlight,
                                    peakOpacity: 0.30,
                                    exponent: 3.0
                                )

                                ctx.drawLayer { shineLayer in
                                    shineLayer.blendMode = .plusLighter
                                    for tile in -1...1 {
                                        let startX = offset + CGFloat(tile) * span
                                        shineLayer.fill(
                                            Path(rect),
                                            with: .linearGradient(
                                                sheen,
                                                startPoint: CGPoint(x: startX, y: rect.midY),
                                                endPoint: CGPoint(x: startX + span, y: rect.midY)
                                            )
                                        )
                                    }
                                }
                            }
                        }
                    }
                    .frame(width: clampedFillWidth)
                    .overlay(
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.24), Color.clear],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                            .padding(0.5)
                    )
                    .clipShape(Capsule())
                    .padding(1.5)
                    .shadow(color: scenario.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.16), radius: 4, y: 1)
                }

                // Trailing percentage readout overlaid on the bar
                HStack {
                    Spacer()
                    Text(percentageText)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(percentageForeground)
                        .shadow(
                            color: usesLightText ? Color.black.opacity(0.4) : .clear,
                            radius: 2,
                            y: 0.5
                        )
                        .contentTransition(.numericText(value: Double(percentage ?? 0)))
                        .animation(.snappy(duration: 0.3), value: percentage)
                }
                .padding(.horizontal, 9)
                .allowsHitTesting(false)
            }
        }
        .frame(height: 22)
        .animation(.smooth(duration: 0.6), value: percentage)
        .animation(.smooth(duration: 0.4), value: scenario)
        .help("\(scenario.title) — \(scenario.shortDescription)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery \(percentageText), \(scenario.title)")
    }

    private var usesLightText: Bool {
        colorScheme == .dark || (percentage ?? 0) >= 84
    }

    private var percentageForeground: Color {
        usesLightText ? Color.white.opacity(0.95) : Color.primary.opacity(0.88)
    }

    private var percentageText: String {
        guard let percentage else { return "—%" }
        return "\(percentage)%"
    }

    private var normalizedPercentage: Double {
        guard let percentage else { return 0 }
        return Double(max(0, min(100, percentage))) / 100.0
    }
}

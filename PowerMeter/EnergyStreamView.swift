import SwiftUI

// MARK: - Unified Sankey Flow Geometry

nonisolated enum SankeyTopology: Equatable, Sendable {
    case straight
    case split
    case merge
}

nonisolated struct SankeyFlowShape: Shape {
    var topology: SankeyTopology
    var ratio: CGFloat
    var gap: CGFloat

    var animatableData: CGFloat {
        get { ratio }
        set { ratio = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }

        switch topology {
        case .straight:
            return Path(roundedRect: rect, cornerRadius: 8, style: .continuous)

        case .split:
            return splitPath(in: rect)

        case .merge:
            let flipped = CGAffineTransform(translationX: rect.maxX + rect.minX, y: 0)
                .scaledBy(x: -1, y: 1)
            return splitPath(in: rect).applying(flipped)
        }
    }

    private func splitPath(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height

        let gapH = min(gap, h * 0.35)
        let availH = h - gapH
        let topH = availH * ratio
        let botH = availH * (1 - ratio)

        let baseTop = gapH * 0.5
        let baseSplit = baseTop + topH
        let baseBottom = h - gapH * 0.5

        let baseR = min(6, availH * 0.2, w * 0.15)
        let headTopR = min(6, topH * 0.42, w * 0.15)
        let headBotR = min(6, botH * 0.42, w * 0.15)

        // Solid unified trunk emerges from x = 0 before opening into a smooth rounded fork wedge
        let apexX = w * 0.12
        let tipDx: CGFloat = 3.0
        let tipDy: CGFloat = 0.7

        let outerCp1X = w * 0.48
        let outerCp2X = w * 0.52
        let wedgeNearX = apexX + (w - apexX) * 0.30
        let wedgeFarX = apexX + (w - apexX) * 0.52

        var path = Path()

        // 1. Start at top-left (after corner)
        path.move(to: CGPoint(x: rect.minX + baseR, y: rect.minY + baseTop))

        // 2. Top outer curve -> top-right head
        path.addCurve(
            to: CGPoint(x: rect.maxX - headTopR, y: rect.minY),
            control1: CGPoint(x: rect.minX + outerCp1X, y: rect.minY + baseTop),
            control2: CGPoint(x: rect.minX + outerCp2X, y: rect.minY)
        )

        // 3. Top-right head rounded cap
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + headTopR),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + topH - headTopR))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - headTopR, y: rect.minY + topH),
            control: CGPoint(x: rect.maxX, y: rect.minY + topH)
        )

        // 4. Upper edge of the split wedge curving back to the unified trunk
        path.addCurve(
            to: CGPoint(x: rect.minX + apexX + tipDx, y: rect.minY + baseSplit - tipDy),
            control1: CGPoint(x: rect.minX + wedgeFarX, y: rect.minY + topH),
            control2: CGPoint(x: rect.minX + wedgeNearX, y: rect.minY + baseSplit - tipDy)
        )

        // 5. Smooth rounded wedge apex
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + apexX + tipDx, y: rect.minY + baseSplit + tipDy),
            control: CGPoint(x: rect.minX + apexX - 1.0, y: rect.minY + baseSplit)
        )

        // 6. Lower edge of the split wedge curving out to bottom-right head
        path.addCurve(
            to: CGPoint(x: rect.maxX - headBotR, y: rect.minY + topH + gapH),
            control1: CGPoint(x: rect.minX + wedgeNearX, y: rect.minY + baseSplit + tipDy),
            control2: CGPoint(x: rect.minX + wedgeFarX, y: rect.minY + topH + gapH)
        )

        // 7. Bottom-right head rounded cap
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + topH + gapH + headBotR),
            control: CGPoint(x: rect.maxX, y: rect.minY + topH + gapH)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - headBotR))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - headBotR, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )

        // 8. Bottom outer curve -> unified base
        path.addCurve(
            to: CGPoint(x: rect.minX + baseR, y: rect.minY + baseBottom),
            control1: CGPoint(x: rect.minX + outerCp2X, y: rect.maxY),
            control2: CGPoint(x: rect.minX + outerCp1X, y: rect.minY + baseBottom)
        )

        // 9. Unified non-split left vertical edge
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.minY + baseBottom - baseR),
            control: CGPoint(x: rect.minX, y: rect.minY + baseBottom)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + baseTop + baseR))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + baseR, y: rect.minY + baseTop),
            control: CGPoint(x: rect.minX, y: rect.minY + baseTop)
        )

        path.closeSubpath()
        return path
    }
}

// MARK: - Unified Flowing Gradient Stream

private struct StreamLabelSpec {
    let watts: Double?
    let helpText: String
}

private final class WavePhaseState {
    var lastTime: TimeInterval?
    var wave1Phase: Double = 0
    var wave2Phase: Double = 0.35

    func advance(to time: TimeInterval, speed: Double) -> (wave1: Double, wave2: Double) {
        if let lastTime {
            let dt = min(max(time - lastTime, 0), 0.1)
            wave1Phase = (wave1Phase + dt * speed).truncatingRemainder(dividingBy: 1.0)
            wave2Phase = (wave2Phase + dt * speed * 1.25).truncatingRemainder(dividingBy: 1.0)
        }
        lastTime = time
        return (wave1Phase, wave2Phase)
    }
}

private struct UnifiedFlowStreamView: View {
    let topology: SankeyTopology
    let ratio: CGFloat
    let gap: CGFloat
    let palette: StreamPalette
    let totalWatts: Double
    let isActive: Bool
    let primaryLabel: StreamLabelSpec
    let secondaryLabel: StreamLabelSpec?

    @Environment(\.colorScheme) private var colorScheme
    @State private var phaseState = WavePhaseState()

    private var shouldAnimate: Bool { isActive && totalWatts >= 0.05 }

    /// Flow speed scales gently with total flowing wattage.
    private var flowSpeed: Double {
        let normalized = min(1.0, max(0.0, totalWatts / 70.0))
        return 0.18 + normalized * 0.28
    }

    var body: some View {
        let shape = SankeyFlowShape(topology: topology, ratio: ratio, gap: gap)

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                TimelineView(.animation(paused: !shouldAnimate)) { timeline in
                    Canvas { ctx, size in
                        let rect = CGRect(origin: .zero, size: size)
                        let flowPath = shape.path(in: rect)

                        ctx.drawLayer { layer in
                            layer.clip(to: flowPath)

                            if !shouldAnimate {
                                drawIdleFill(ctx: &layer, rect: rect)
                            } else {
                                let time = timeline.date.timeIntervalSinceReferenceDate
                                drawFlowingGradient(ctx: &layer, rect: rect, time: time)
                            }
                        }

                        // Single continuous glass highlight along the outer perimeter of the unified shape
                        let edgeGradient = Gradient(colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.18 : 0.32),
                            Color.white.opacity(0.03)
                        ])
                        ctx.stroke(
                            flowPath,
                            with: .linearGradient(
                                edgeGradient,
                                startPoint: CGPoint(x: 0, y: 0),
                                endPoint: CGPoint(x: 0, y: size.height)
                            ),
                            lineWidth: 0.65
                        )
                    }
                }
                .allowsHitTesting(false)

                // Wattage labels positioned cleanly inside the unified shape / arms
                if topology == .straight {
                    wattageLabel(primaryLabel)
                        .position(x: w * 0.5, y: h * 0.5)
                } else {
                    let positions = branchLabelPositions(width: w, height: h)

                    wattageLabel(primaryLabel)
                        .position(positions.top)

                    if let secondaryLabel {
                        wattageLabel(secondaryLabel)
                            .position(positions.bottom)
                    }
                }
            }
        }
    }

    private func wattageLabel(_ label: StreamLabelSpec) -> some View {
        Text(formattedWatts(label.watts))
            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
            .shadow(color: Color.black.opacity(0.42), radius: 2.5, y: 1)
            .contentTransition(.numericText(value: max(0, label.watts ?? 0)))
            .animation(.snappy(duration: 0.25), value: label.watts)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .help(label.helpText)
            .accessibilityLabel("\(label.helpText): \(formattedWatts(label.watts))")
    }

    private func branchLabelPositions(width w: CGFloat, height h: CGFloat) -> (top: CGPoint, bottom: CGPoint) {
        let gapH = min(gap, h * 0.35)
        let availH = h - gapH
        let topH = availH * ratio
        let baseTop = gapH * 0.5
        let baseSplit = baseTop + topH
        let baseBottom = h - gapH * 0.5

        // Place labels slightly toward the split side so each sits squarely in its own arm
        let xFrac: CGFloat = topology == .split ? 0.54 : 0.46
        let outerProgress: CGFloat = 0.56
        let innerProgress: CGFloat = 0.466

        let yOuterTop = baseTop * (1 - outerProgress)
        let yInnerTop = baseSplit * (1 - innerProgress) + topH * innerProgress
        let topY = (yOuterTop + yInnerTop) * 0.5

        let yInnerBot = baseSplit * (1 - innerProgress) + (topH + gapH) * innerProgress
        let yOuterBot = baseBottom * (1 - outerProgress) + h * outerProgress
        let botY = (yInnerBot + yOuterBot) * 0.5

        return (
            top: CGPoint(x: w * xFrac, y: topY),
            bottom: CGPoint(x: w * xFrac, y: botY)
        )
    }

    private func drawIdleFill(ctx: inout GraphicsContext, rect: CGRect) {
        let baseOpacity = colorScheme == .dark ? 0.42 : 0.68
        let shading = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [
                palette.base.opacity(baseOpacity),
                palette.primary.opacity(baseOpacity * 0.85)
            ]),
            startPoint: CGPoint(x: rect.minX, y: rect.midY),
            endPoint: CGPoint(x: rect.maxX, y: rect.midY)
        )
        ctx.fill(Path(rect), with: shading)
    }

    private func drawFlowingGradient(ctx: inout GraphicsContext, rect: CGRect, time: Double) {
        let w = rect.width
        let midY = rect.midY
        let isDark = colorScheme == .dark

        // 1. Silky horizontal base gradient (slightly deeper on left, richer toward destination)
        let baseGradient = Gradient(colors: [
            palette.base.opacity(isDark ? 0.52 : 0.78),
            palette.primary.opacity(isDark ? 0.62 : 0.86)
        ])
        ctx.fill(
            Path(rect),
            with: .linearGradient(
                baseGradient,
                startPoint: CGPoint(x: 0, y: midY),
                endPoint: CGPoint(x: w, y: midY)
            )
        )

        let phases = phaseState.advance(to: time, speed: flowSpeed)

        // 2. Smooth purely horizontal primary color wave (24-stop bell curve, zero seams or kinks)
        let wave1Span = w * 2.0
        let wave1Offset = CGFloat(phases.wave1) * wave1Span

        let wave1Gradient = StreamPalette.smoothBellGradient(
            color: palette.secondary,
            peakOpacity: isDark ? 0.58 : 0.52,
            exponent: 2.0
        )

        for tile in -1...1 {
            let startX = wave1Offset + CGFloat(tile) * wave1Span
            ctx.fill(
                Path(rect),
                with: .linearGradient(
                    wave1Gradient,
                    startPoint: CGPoint(x: startX, y: midY),
                    endPoint: CGPoint(x: startX + wave1Span, y: midY)
                )
            )
        }

        // 3. Soft purely horizontal additive shine wave (photographic light sweep)
        let wave2Span = w * 1.45
        let wave2Offset = CGFloat(phases.wave2) * wave2Span

        let shineGradient = StreamPalette.smoothBellGradient(
            color: palette.highlight,
            peakOpacity: isDark ? 0.26 : 0.28,
            exponent: 3.0
        )

        ctx.drawLayer { shineLayer in
            shineLayer.blendMode = .plusLighter
            for tile in -1...1 {
                let startX = wave2Offset + CGFloat(tile) * wave2Span
                shineLayer.fill(
                    Path(rect),
                    with: .linearGradient(
                        shineGradient,
                        startPoint: CGPoint(x: startX, y: midY),
                        endPoint: CGPoint(x: startX + wave2Span, y: midY)
                    )
                )
            }
        }
    }

    private func formattedWatts(_ watts: Double?) -> String {
        guard let watts else { return "— W" }
        return watts.formatted(.number.precision(.fractionLength(2))) + " W"
    }
}

// MARK: - Complete Sankey Power Flow Diagram

struct PowerSankeyDiagramView: View {
    let snapshot: PowerSnapshot

    private let diagramHeight: CGFloat = 122
    private let nodeWidth: CGFloat = 50
    private let columnSpacing: CGFloat = 5
    private let splitGap: CGFloat = 16

    private var splitRatio: CGFloat {
        switch snapshot.scenario {
        case .charging:
            return clampedSplitRatio(
                top: snapshot.batteryWatts ?? 0,
                bottom: snapshot.computerWatts ?? 0
            )
        case .underpowered:
            return clampedSplitRatio(
                top: snapshot.chargerWatts ?? 0,
                bottom: snapshot.batteryWatts ?? 0
            )
        case .chargerHold, .discharging:
            return 0.5
        }
    }

    var body: some View {
        let ratio = splitRatio
        let availableHeight = diagramHeight - splitGap
        let topCardHeight = availableHeight * ratio
        let bottomCardHeight = availableHeight * (1 - ratio)

        HStack(spacing: columnSpacing) {
            leftColumn(topHeight: topCardHeight, bottomHeight: bottomCardHeight)
                .frame(width: nodeWidth, height: diagramHeight)

            centerStream(ratio: ratio)
                .frame(maxWidth: .infinity)
                .frame(height: diagramHeight)

            rightColumn(topHeight: topCardHeight, bottomHeight: bottomCardHeight)
                .frame(width: nodeWidth, height: diagramHeight)
        }
        .animation(.smooth(duration: 0.45), value: snapshot.scenario)
        .animation(.smooth(duration: 0.45), value: ratio)
    }

    // MARK: - Columns

    @ViewBuilder
    private func leftColumn(topHeight: CGFloat, bottomHeight: CGFloat) -> some View {
        switch snapshot.scenario {
        case .chargerHold:
            PowerNodeCard(
                symbol: "bolt.fill",
                iconColor: Color(red: 0.96, green: 0.80, blue: 0.28),
                totalWatts: nil,
                helpText: "Charger Input"
            )

        case .discharging:
            PowerNodeCard(
                symbol: batterySymbol,
                iconColor: Color(red: 0.98, green: 0.68, blue: 0.22),
                totalWatts: nil,
                helpText: "Battery Output"
            )

        case .charging:
            PowerNodeCard(
                symbol: "bolt.fill",
                iconColor: Color(red: 0.98, green: 0.80, blue: 0.24),
                totalWatts: snapshot.chargerWatts,
                helpText: "Total Charger Input"
            )

        case .underpowered:
            VStack(spacing: splitGap) {
                PowerNodeCard(
                    symbol: "bolt.fill",
                    iconColor: Color(red: 0.56, green: 0.78, blue: 1.00),
                    totalWatts: nil,
                    helpText: "Charger Input"
                )
                .frame(height: topHeight)

                PowerNodeCard(
                    symbol: batterySymbol,
                    iconColor: Color(red: 0.90, green: 0.92, blue: 0.96),
                    totalWatts: nil,
                    helpText: "Battery Assist"
                )
                .frame(height: bottomHeight)
            }
        }
    }

    @ViewBuilder
    private func rightColumn(topHeight: CGFloat, bottomHeight: CGFloat) -> some View {
        switch snapshot.scenario {
        case .chargerHold:
            PowerNodeCard(
                symbol: "laptopcomputer",
                iconColor: Color(red: 0.40, green: 0.70, blue: 1.00),
                totalWatts: nil,
                helpText: "Mac System Load"
            )

        case .discharging:
            PowerNodeCard(
                symbol: "laptopcomputer",
                iconColor: .primary.opacity(0.85),
                totalWatts: nil,
                helpText: "Mac System Load"
            )

        case .charging:
            VStack(spacing: splitGap) {
                PowerNodeCard(
                    symbol: "battery.100percent.bolt",
                    iconColor: Color(red: 0.24, green: 0.86, blue: 0.52),
                    totalWatts: nil,
                    helpText: "Battery Charging"
                )
                .frame(height: topHeight)

                PowerNodeCard(
                    symbol: "laptopcomputer",
                    iconColor: .primary.opacity(0.88),
                    totalWatts: nil,
                    helpText: "Mac System Load"
                )
                .frame(height: bottomHeight)
            }

        case .underpowered:
            PowerNodeCard(
                symbol: "laptopcomputer",
                iconColor: Color(red: 0.45, green: 0.74, blue: 1.00),
                totalWatts: snapshot.computerWatts,
                helpText: "Total Mac Consumption"
            )
        }
    }

    // MARK: - Center Stream

    private func centerStream(ratio: CGFloat) -> some View {
        let topology: SankeyTopology
        let totalWatts: Double
        let primaryLabel: StreamLabelSpec
        let secondaryLabel: StreamLabelSpec?

        switch snapshot.scenario {
        case .chargerHold:
            let watts = snapshot.computerWatts ?? snapshot.chargerWatts
            topology = .straight
            totalWatts = max(0, watts ?? 0)
            primaryLabel = StreamLabelSpec(watts: watts, helpText: "Charger to Mac")
            secondaryLabel = nil

        case .discharging:
            let watts = snapshot.computerWatts ?? snapshot.batteryWatts
            topology = .straight
            totalWatts = max(0, watts ?? 0)
            primaryLabel = StreamLabelSpec(watts: watts, helpText: "Battery to Mac")
            secondaryLabel = nil

        case .charging:
            let total = snapshot.chargerWatts ?? ((snapshot.batteryWatts ?? 0) + (snapshot.computerWatts ?? 0))
            topology = .split
            totalWatts = max(0, total)
            primaryLabel = StreamLabelSpec(watts: snapshot.batteryWatts, helpText: "Charger to Battery")
            secondaryLabel = StreamLabelSpec(watts: snapshot.computerWatts, helpText: "Charger to Mac")

        case .underpowered:
            let total = snapshot.computerWatts ?? ((snapshot.chargerWatts ?? 0) + (snapshot.batteryWatts ?? 0))
            topology = .merge
            totalWatts = max(0, total)
            primaryLabel = StreamLabelSpec(watts: snapshot.chargerWatts, helpText: "Charger to Mac")
            secondaryLabel = StreamLabelSpec(watts: snapshot.batteryWatts, helpText: "Battery to Mac")
        }

        return UnifiedFlowStreamView(
            topology: topology,
            ratio: topology == .straight ? 0.5 : ratio,
            gap: splitGap,
            palette: snapshot.scenario.palette,
            totalWatts: totalWatts,
            isActive: totalWatts > 0.05,
            primaryLabel: primaryLabel,
            secondaryLabel: secondaryLabel
        )
    }

    // MARK: - Helpers

    private func clampedSplitRatio(top: Double, bottom: Double) -> CGFloat {
        let total = top + bottom
        guard total > 0.1 else { return 0.5 }
        let raw = CGFloat(top / total)
        return min(0.70, max(0.30, raw))
    }

    private var batterySymbol: String {
        guard let pct = snapshot.batteryPercentage else { return "battery.100percent" }
        switch pct {
        case 88...100: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}

import SwiftUI

// MARK: - Energy Line Animation

struct EnergyLineView: View {
    let color: Color
    let watts: Double
    let isActive: Bool
    let isReversed: Bool

    private var intensity: Double { min(1.0, max(0.15, watts / 35.0)) }
    private var speed: Double { 0.3 + intensity * 0.5 }

    var body: some View {
        TimelineView(.animation(paused: !isActive)) { timeline in
            Canvas { ctx, size in
                if !isActive || watts < 0.05 {
                    drawInactiveTrack(ctx: &ctx, size: size)
                    return
                }
                let time = timeline.date.timeIntervalSinceReferenceDate
                drawEnergyLine(ctx: &ctx, size: size, time: time)
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    private func drawInactiveTrack(ctx: inout GraphicsContext, size: CGSize) {
        let track = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2)
        ctx.fill(track, with: .color(.secondary.opacity(0.06)))
    }

    private func drawEnergyLine(ctx: inout GraphicsContext, size: CGSize, time: Double) {
        let w = size.width
        let h = size.height
        let track = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: h / 2)

        // 1. Track background
        ctx.fill(track, with: .color(color.opacity(0.06)))

        // 2. Ambient glow
        ctx.drawLayer { layer in
            layer.addFilter(.blur(radius: 6))
            let shimmer = 0.85 + sin(time * 1.8) * 0.15
            layer.fill(track, with: .color(color.opacity(0.1 * intensity * shimmer)))
        }

        // 3. Flowing gradient bands (clipped to track)
        ctx.clip(to: track)

        let flow: Double = isReversed ? -1 : 1
        let bandWidth: CGFloat = 28
        let scrollOffset = CGFloat(time * speed * 50 * flow)
            .truncatingRemainder(dividingBy: bandWidth * 2)

        let step: CGFloat = 2
        for px in stride(from: CGFloat(0), through: w, by: step) {
            let adjustedX = px - scrollOffset
            let wave = (sin(adjustedX / bandWidth * .pi * 2) + 1) / 2
            let alpha = 0.08 + wave * 0.3 * intensity

            let rect = CGRect(x: px, y: 0, width: step + 0.5, height: h)
            ctx.fill(Path(rect), with: .color(color.opacity(alpha)))
        }

        // 4. Bright traveling pulses
        let pulseCount = max(2, min(4, Int(watts / 10) + 1))
        for i in 0..<pulseCount {
            let seed = Double(i) / Double(pulseCount)
            let speedVar = 1.0 + sin(Double(i) * 1.7) * 0.1
            var phase = (seed + time * speed * 0.7 * speedVar * flow)
                .truncatingRemainder(dividingBy: 1.0)
            if phase < 0 { phase += 1.0 }

            let pulseX = CGFloat(phase) * w
            let edgeFade = min(pulseX / 15, (w - pulseX) / 15, 1.0)
            guard edgeFade > 0 else { continue }

            // Glow
            let glowRect = CGRect(x: pulseX - 10, y: -2, width: 20, height: h + 4)
            ctx.drawLayer { layer in
                layer.addFilter(.blur(radius: 5))
                layer.fill(
                    Path(glowRect),
                    with: .color(Color.white.opacity(0.2 * intensity * edgeFade))
                )
            }

            // Core
            let coreRect = CGRect(x: pulseX - 3, y: 0, width: 6, height: h)
            ctx.fill(
                Path(coreRect),
                with: .color(Color.white.opacity(0.4 * intensity * edgeFade))
            )
        }
    }
}

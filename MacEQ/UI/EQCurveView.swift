import SwiftUI
import MacEQCore

struct EQCurveView: View {
    let points: [FrequencyResponsePoint]
    let mode: BandMode

    var body: some View {
        Canvas { context, size in
            drawGrid(context: &context, size: size)
            drawCurve(context: &context, size: size)
            drawBandNodes(context: &context, size: size)
        }
        .frame(height: EQDesignTokens.curveHeight)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
        }
        .overlay(alignment: .topLeading) {
            Text("+12")
                .font(.system(size: 8, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.leading, 7)
                .padding(.top, 4)
        }
        .overlay(alignment: .bottomLeading) {
            Text("-12")
                .font(.system(size: 8, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.leading, 7)
                .padding(.bottom, 4)
        }
    }

    private func xPosition(frequency: Double, width: CGFloat) -> CGFloat {
        let minLog = log10(20.0)
        let maxLog = log10(20_000.0)
        let value = log10(max(20, min(20_000, frequency)))
        return CGFloat((value - minLog) / (maxLog - minLog)) * width
    }

    private func yPosition(db: Double, height: CGFloat) -> CGFloat {
        let clamped = max(-12, min(12, db))
        return height / 2 - CGFloat(clamped / 12.0) * (height / 2 - 4)
    }

    private func drawGrid(context: inout GraphicsContext, size: CGSize) {
        for frequency in [50.0, 100.0, 200.0, 500.0, 1_000.0, 2_000.0, 5_000.0, 10_000.0] {
            let x = xPosition(frequency: frequency, width: size.width)
            var path = Path()
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(path, with: .color(EQDesignTokens.neutralGrid), lineWidth: 0.5)
        }

        for db in [-12.0, -6.0, 0.0, 6.0, 12.0] {
            let y = yPosition(db: db, height: size.height)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(
                path,
                with: .color(db == 0 ? EQDesignTokens.strongGrid : EQDesignTokens.neutralGrid),
                lineWidth: db == 0 ? 1 : 0.5
            )
        }
    }

    private func curvePath(size: CGSize) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: CGPoint(
            x: xPosition(frequency: first.frequencyHz, width: size.width),
            y: yPosition(db: first.magnitudeDB, height: size.height)
        ))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(
                x: xPosition(frequency: point.frequencyHz, width: size.width),
                y: yPosition(db: point.magnitudeDB, height: size.height)
            ))
        }
        return path
    }

    private func drawCurve(context: inout GraphicsContext, size: CGSize) {
        guard points.count > 1 else { return }
        let line = curvePath(size: size)

        var fill = line
        fill.addLine(to: CGPoint(x: size.width, y: size.height / 2))
        fill.addLine(to: CGPoint(x: 0, y: size.height / 2))
        fill.closeSubpath()
        context.fill(fill, with: .color(EQDesignTokens.accentBlue.opacity(0.16)))
        context.stroke(line, with: .color(EQDesignTokens.accentBlue), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    private func drawBandNodes(context: inout GraphicsContext, size: CGSize) {
        for frequency in mode.frequenciesHz {
            let x = xPosition(frequency: frequency, width: size.width)
            var path = Path()
            path.addEllipse(in: CGRect(x: x - 2, y: size.height / 2 - 2, width: 4, height: 4))
            context.fill(path, with: .color(EQDesignTokens.accentBlue.opacity(0.48)))
        }
    }
}

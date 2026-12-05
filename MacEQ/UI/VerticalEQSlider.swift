import SwiftUI
import AppKit
import MacEQCore

struct VerticalEQSlider: View {
    let gain: EQGain
    let frequencyLabel: String
    let accessibilityName: String
    let onInteractionStart: () -> Void
    let onGainChange: (EQGain) -> Void

    @State private var dragStartGain = 0.0
    @State private var dragStartY: CGFloat = 0
    @State private var isDragging = false
    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            let normalized = CGFloat((gain.decibels + 12) / 24)
            let thumbDiameter: CGFloat = isDragging || isFocused ? 18 : 15
            let thumbInset = thumbDiameter / 2 + 1
            let thumbTravelHeight = max(1, height - thumbInset * 2)
            let thumbY = height - thumbInset - normalized * thumbTravelHeight

            ZStack(alignment: .center) {
                Capsule()
                    .fill(EQDesignTokens.track)
                    .frame(width: 5)

                Capsule()
                    .fill(EQDesignTokens.accentBlue.opacity(0.58))
                    .frame(width: 5, height: abs(thumbY - height / 2))
                    .offset(y: (thumbY + height / 2) / 2 - height / 2)

                Rectangle()
                    .fill(Color.primary.opacity(0.24))
                    .frame(width: 13, height: 1)
                    .position(x: geometry.size.width / 2, y: height / 2)

                Circle()
                    .fill(EQDesignTokens.thumb)
                    .frame(width: thumbDiameter, height: thumbDiameter)
                    .overlay {
                        Circle()
                            .stroke(EQDesignTokens.thumbStroke, lineWidth: 0.8)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                    .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
                    .overlay {
                        Circle()
                            .fill(EQDesignTokens.accentBlue.opacity(gain.tenths == 0 ? 0 : 0.72))
                            .frame(width: 5, height: 5)
                    }
                    .position(x: geometry.size.width / 2, y: thumbY)
            }
            .frame(width: geometry.size.width, height: height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isDragging {
                            isDragging = true
                            dragStartGain = gain.decibels
                            dragStartY = value.startLocation.y
                            onInteractionStart()
                        }
                        var delta = Double((dragStartY - value.location.y) / max(1, thumbTravelHeight)) * 24.0
                        if NSEvent.modifierFlags.contains(.option) || NSEvent.modifierFlags.contains(.shift) {
                            delta *= 0.2
                        }
                        onGainChange(EQGain(decibels: dragStartGain + delta))
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
            .simultaneousGesture(
                TapGesture(count: 2)
                    .onEnded {
                        onInteractionStart()
                        onGainChange(.zero)
                    }
            )
        }
        .frame(width: EQDesignTokens.sliderWidth, height: EQDesignTokens.sliderHeight)
        .focusable()
        .focused($isFocused)
        .accessibilityElement()
        .accessibilityLabel("\(accessibilityName) at \(frequencyLabel)")
        .accessibilityValue(Text("\(gain.formatted) decibels"))
        .accessibilityAdjustableAction { direction in
            onInteractionStart()
            let step: Double = direction == .increment ? 0.1 : -0.1
            onGainChange(EQGain(decibels: gain.decibels + step))
        }
        .onKeyPress(.upArrow, phases: [.down, .repeat]) { press in
            adjustKeyboard(press.modifiers.contains(.shift) ? 1.0 : 0.1)
            return .handled
        }
        .onKeyPress(.downArrow, phases: [.down, .repeat]) { press in
            adjustKeyboard(press.modifiers.contains(.shift) ? -1.0 : -0.1)
            return .handled
        }
        .onKeyPress(.leftArrow, phases: [.down, .repeat]) { press in
            adjustKeyboard(press.modifiers.contains(.shift) ? -1.0 : -0.1)
            return .handled
        }
        .onKeyPress(.rightArrow, phases: [.down, .repeat]) { press in
            adjustKeyboard(press.modifiers.contains(.shift) ? 1.0 : 0.1)
            return .handled
        }
    }

    private func adjustKeyboard(_ amount: Double) {
        onInteractionStart()
        onGainChange(EQGain(decibels: gain.decibels + amount))
    }
}

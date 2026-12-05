import SwiftUI
import MacEQCore

struct BandValueTextField: View {
    let gain: EQGain
    let label: String
    let onInteractionStart: () -> Void
    let onCommit: (EQGain) -> Void

    @State private var text: String
    @State private var lastValidGain: EQGain
    @FocusState private var isFocused: Bool

    init(gain: EQGain, label: String, onInteractionStart: @escaping () -> Void, onCommit: @escaping (EQGain) -> Void) {
        self.gain = gain
        self.label = label
        self.onInteractionStart = onInteractionStart
        self.onCommit = onCommit
        _text = State(initialValue: gain.formatted)
        _lastValidGain = State(initialValue: gain)
    }

    var body: some View {
        TextField("dB", text: $text)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.center)
            .font(.caption.monospacedDigit())
            .frame(width: EQDesignTokens.valueFieldWidth)
            .focused($isFocused)
            .accessibilityLabel("\(label) gain in decibels")
            .onAppear {
                text = gain.formatted
                lastValidGain = gain
            }
            .onChange(of: gain) { _, newValue in
                if !isFocused {
                    text = newValue.formatted
                }
                lastValidGain = newValue
            }
            .onChange(of: isFocused) { _, focused in
                if focused {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    onInteractionStart()
                    text = gain.formatted
                } else {
                    commitIfNeeded()
                }
            }
            .onSubmit {
                commitIfNeeded()
            }
            .onExitCommand {
                text = lastValidGain.formatted
                isFocused = false
            }
    }

    private func commitIfNeeded() {
        if let parsed = EQGain.parse(text) {
            text = parsed.formatted
            onInteractionStart()
            onCommit(parsed)
        } else {
            text = gain.formatted
        }
    }
}

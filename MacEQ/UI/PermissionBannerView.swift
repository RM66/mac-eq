import SwiftUI
import AppKit

struct PermissionBannerView: View {
    let controller: EQAppController

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(EQDesignTokens.warningOrange)
                Text("System Audio Recording permission is required")
                    .font(.subheadline.weight(.semibold))
            }

            Text("MacEQ captures output audio with a private Process Tap. Grant permission, then retry.")
                .font(.caption)
                .foregroundStyle(EQDesignTokens.secondaryText)

            HStack(spacing: 8) {
                Button("Open Privacy Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.glass)
                .controlSize(.small)

                Button("Retry") {
                    controller.retryAudioEngine()
                }
                .buttonStyle(.glassProminent)
                .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EQDesignTokens.warningOrange.opacity(0.13), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(EQDesignTokens.warningOrange.opacity(0.32))
        }
    }
}

import SwiftUI

struct EqualizerPopoverView: View {
    let controller: EQAppController
    @State private var showsKeyboardHelp = false

    var body: some View {
        VStack(spacing: EQDesignTokens.sectionSpacing) {
            DeviceHeaderView(controller: controller)

            if controller.engineState.isPermissionIssue {
                PermissionBannerView(controller: controller)
            }

            ModeControlsBarView(controller: controller)
            EQCurveView(points: controller.curvePoints, mode: controller.activeProfile.bandMode)
            EQSlidersBankView(controller: controller)
            FooterBarView(controller: controller, showsKeyboardHelp: $showsKeyboardHelp)
        }
        .padding(EQDesignTokens.panelPadding)
        .frame(width: EQDesignTokens.panelWidth)
        .overlay(alignment: .bottom) {
            if showsKeyboardHelp {
                KeyboardHelpOverlay()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.bottom, 52)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: showsKeyboardHelp)
        .animation(.easeInOut(duration: 0.18), value: controller.activeProfile.bandMode)
        .onAppear {
            controller.refreshLaunchAtLoginStatus()
        }
    }
}

struct KeyboardHelpOverlay: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Keyboard shortcuts")
                .font(.caption.weight(.semibold))
            Text("Tab / Shift-Tab — move between values")
            Text("Arrow keys — adjust focused slider")
            Text("Double-click a slider — reset that band")
            Text("Esc in a value field — cancel editing")
        }
        .font(.caption)
        .foregroundStyle(.white.opacity(0.86))
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.white.opacity(0.14))
        }
    }
}

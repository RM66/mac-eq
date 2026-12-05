# Agent Notes

- Use `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` or the provided scripts; the machine may otherwise point `xcode-select` at Command Line Tools.
- Build the app with `./Scripts/build.sh` or `CONFIGURATION=Release ./Scripts/build.sh`.
- Run core tests with `./Scripts/test.sh` from the repository root.
- The app target requires macOS 26.0 and bundle ID `com.github.RM66.MacEQ`.
- Do not hardcode `DEVELOPMENT_TEAM`; local signing overrides belong in gitignored `Config/Signing.local.xcconfig`.
- Do not enable the app sandbox or introduce a virtual HAL driver. The design uses a device-specific Core Audio Process Tap and a private aggregate device.
- Realtime audio callback code must not allocate, lock, log, or touch actor-isolated state.
- Validate audio changes with `./Scripts/test.sh` plus both Debug and Release xcodebuild builds.

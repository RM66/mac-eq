# MacEQ

MacEQ is a native macOS 26+ menu-bar equalizer. It applies a system-wide 5- or 10-band graphic EQ to audio playing through the current default output device using Core Audio Process Taps. It does not install a kernel extension, HAL audio driver, or virtual device and does not require administrator privileges.

![MacEQ demo showing automatic per-device profiles and band mode switching](docs/demo.gif)

## Download

Download the latest release: [MacEQ-macOS.zip](https://github.com/RM66/mac-eq/releases/latest)

The app is locally signed and not notarized. After downloading, macOS may require you to approve it manually in **System Settings → Privacy & Security** before the first launch.

## Features

- Menu-bar-only app (`LSUIElement`), English SwiftUI interface
- 5-band mode: 64, 250, 1k, 4k, 14k Hz
- 10-band mode: 32, 64, 125, 250, 500, 1k, 2k, 4k, 8k, 14k Hz
- Low-shelf first band, high-shelf last band, and peaking filters for the interior bands; shelf transitions are centered toward the neighboring band to avoid crossover gaps
- Gain range ±12 dB in 0.1 dB steps
- Mathematically lossless 5 → 10 → 5 interpolation
- Exact persistent restoration for an unedited 10 → 5 → 10 round trip
- Per-output-device profiles, including device data-source identity
- Real-time RBJ shelving/peaking filters, parameter smoothing, crossfades, automatic gain compensation, and soft limiting
- Device-specific Process Tap for the current default output device
- Private aggregate device with tap autostart and drift compensation
- Deferred engine teardown for bypassed or flat EQ
- Launch at Login through `SMAppService`
- No sandbox, no admin installer, no virtual audio driver

## Requirements

- macOS 26.0 or newer
- Xcode 27.x for building from source
- An output device supported by Core Audio Process Taps

The app targets Apple Silicon and Intel only insofar as the installed Xcode can build both architectures. The current project has been validated on an Apple Silicon Mac.

## Building

From a clone of this repository:

```sh
./Scripts/build.sh
```

For a Release build:

```sh
CONFIGURATION=Release ./Scripts/build.sh
```

Run the core unit tests:

```sh
./Scripts/test.sh
```

If `xcodebuild` cannot find the full Xcode toolchain, select Xcode or export the developer directory first:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

## Signing

The repository deliberately does not hardcode a development team. The default local build normally uses ad-hoc signing if no development certificate is available.

For a more stable local signature, copy the example configuration and edit it:

```sh
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
```

`Config/Signing.local.xcconfig` is gitignored. A stable signing identity is recommended because macOS privacy permissions are tied to the application's code identity. Without a stable identity, macOS may ask for System Audio Recording permission again after rebuilding.

A paid Apple Developer Program membership is not required to build or run the app locally. It is required for Developer ID notarization. An unnotarized app downloaded from GitHub may need to be approved manually in **System Settings → Privacy & Security**.

## First run and privacy permission

1. Build and launch `MacEQ.app`.
2. Open the MacEQ menu-bar item.
3. Adjust at least one EQ band away from `0.0 dB`.
4. When audio is playing, macOS should ask for **System Audio Recording** permission.
5. Grant the permission. MacEQ probes audio access with an unmuted tap first, so audio should continue playing while the prompt is being decided.

If permission was previously denied, open the permission banner in the MacEQ popover, choose **Open Privacy Settings**, enable MacEQ, and choose **Retry**.

To reset the privacy permission while debugging:

```sh
tccutil reset AudioCapture com.github.RM66.MacEQ
```

Process Tap creation can succeed even when capture permission is denied. In that case the tap can deliver silence with no error. During the initial access probe MacEQ uses independent output-process activity to distinguish likely permission denial from simply having no audio playing. Once audio access has been confirmed, silent input is treated as silence rather than a permission failure.

## Packaging a release zip

```sh
./Scripts/package-release.sh
```

The script creates `dist/MacEQ-macOS.zip`. Without Developer ID signing and notarization, users downloading this zip may need to approve the app manually through Gatekeeper.

## Profiles

Profiles are stored at:

```text
~/Library/Application Support/MacEQ/profiles.json
```

The JSON schema is versioned and written atomically. If the file is corrupted, MacEQ moves it aside as `profiles.corrupted.json` and starts with an empty document.

Profiles are keyed by the output device UID plus the output data-source ID when available. This keeps separate EQ settings for distinct ports or output modes of the same physical device.

### 10 → 5 → 10 behavior

Switching from 10 bands to 5 bands stores the exact original 10-band vector as `exactTenBandSnapshot`. If the user returns to 10 bands without editing any 5-band slider, the original vector is restored exactly, even after restarting the app. Editing any 5-band slider invalidates the snapshot; a later return to 10 bands uses interpolation instead.

The direct 5 → 10 → 5 transformation remains lossless by construction.

## Architecture

```text
SwiftUI menu-bar UI
        │
EQAppController (MainActor)
        │ writes EQParameterSnapshot
        ▼
TripleBuffer (lock-free single-writer/single-reader handoff)
        │ read on the Core Audio realtime thread
        ▼
EQDSPProcessor ── RBJ shelving/peaking biquads + smoothing + automatic gain + soft limiter
        ▲
ProcessTapAudioEngine
        │
Core Audio Process Tap → private aggregate device → current output device
```

Important implementation points:

- Only the current default output device is processed.
- There is intentionally no global-tap fallback. A global tap can capture audio destined for a different device and apply the wrong per-device profile.
- The app excludes itself by both process object ID and bundle ID to avoid an acoustic feedback loop.
- The aggregate device is private and uses `kAudioAggregateDeviceTapAutoStartKey`.
- The engine distinguishes `waitingForAudio` from permission denial because an autostarted tap legitimately produces no callbacks when no process is emitting audio.
- Flat all-zero EQ uses deferred teardown of approximately three seconds. Manual bypass uses a short 150 ms teardown delay so the wet/dry fade can finish without an unexpected delayed click.
- Starting a slider interaction can start the engine before a non-zero gain appears.
- Automatic gain compensation estimates the EQ curve's pink-noise power gain and applies a smoothed negative output trim with a 20% safety margin. This prevents hard clipping without dynamically changing the loudness of the source material; large boosts therefore become quieter instead of crackling.

## Repository layout

```text
MacEQ.xcodeproj/       Xcode app project and shared scheme
MacEQ/                 macOS app sources, resources, entitlements
Packages/MacEQCore/    standalone Swift package with DSP, models, interpolation, storage
Config/                shared and local signing xcconfig files
Scripts/               build, test, and release packaging helpers
docs/                  documentation assets, including the README demo animation
```

## Manual hardware validation checklist

Automated unit tests cannot validate the privacy prompt or real hardware timing. Before publishing a release, validate at least:

- Built-in speakers at 44.1/48 kHz
- USB audio output, if available
- Bluetooth A2DP output
- Bluetooth HFP/profile switching, including sample-rate changes
- Switching the default output device while audio is playing
- Sleep/wake while audio is playing
- Permission denial and subsequent re-enablement
- Audible continuity when enabling, bypassing, switching 5/10 modes, and switching devices
- End-to-end latency on built-in output and Bluetooth
- Text-field focus and Tab navigation inside the menu-bar popover

## Known distribution limitations

- No Developer ID certificate or notarization is included.
- Gatekeeper may require manual approval for downloaded builds.
- TCC permission persistence across rebuilds depends on stable code signing.
- Simultaneous independent multi-output processing is intentionally out of scope.

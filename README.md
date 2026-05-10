# LocalWhisper

LocalWhisper is a local macOS menu bar dictation app. Hold the right Command
key to record, release it to transcribe with Whisper, and the result is pasted
into the active app.

The app is designed to stay in the background: it has no Dock icon, runs from
the menu bar, records only while the right Command key is held, and uses local
Whisper models through `whisper.cpp`.

## What It Does

- Hold right Command to dictate, release to transcribe.
- Paste transcription output into the currently focused app.
- Run Whisper locally with Metal/GPU acceleration enabled.
- Choose the audio input source from the menu bar item.
- Choose between supported Whisper models from the menu bar item.
- Show status in the menu bar:
  - `waveform.circle`: idle
  - `waveform.circle.fill`: recording
  - `hourglass.circle`: processing

## Requirements

- macOS 13 or newer.
- Xcode installed.
- Apple Silicon recommended for Metal acceleration.
- Microphone permission.
- Accessibility permission, so the app can paste text into the active app.
- A supported Whisper model file in Application Support.

The current supported models are:

- `ggml-large-v3-turbo.bin`
- `ggml-large-v3.bin`

## Model Setup

Models are intentionally not checked into this repository or bundled into the
app. Put them here:

```sh
mkdir -p "$HOME/Library/Application Support/LocalWhisper/models"
```

Download the default turbo model:

```sh
curl -fL --progress-bar -C - \
  -o "$HOME/Library/Application Support/LocalWhisper/models/ggml-large-v3-turbo.bin" \
  "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin"
```

Optionally download the full large v3 model:

```sh
curl -fL --progress-bar -C - \
  -o "$HOME/Library/Application Support/LocalWhisper/models/ggml-large-v3.bin" \
  "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3.bin"
```

The model files come from the `ggerganov/whisper.cpp` model repository on
Hugging Face:

https://huggingface.co/ggerganov/whisper.cpp/tree/main

## Build And Run

Open the project in Xcode:

```sh
open LocalWhisper.xcodeproj
```

Select the `LocalWhisper` scheme and run it.

You can also build a Release app from the command line:

```sh
xcodebuild build \
  -project LocalWhisper.xcodeproj \
  -scheme LocalWhisper \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath build
```

The built app will be here:

```sh
build/Build/Products/Release/LocalWhisper.app
```

For personal use, you can copy that app into `/Applications`.

## Using The App

After launch, LocalWhisper appears only in the menu bar.

1. Open any text field in another app.
2. Hold the right Command key.
3. Speak.
4. Release the right Command key.
5. Wait for the menu bar icon to return from processing to idle.

The app pastes the transcription into the focused app and appends a trailing
space so you can continue typing naturally.

The menu bar menu includes:

- `Input Source`: choose System Default, AirPods, the Mac microphone, or another
  available input device.
- `Model`: choose between installed supported Whisper models.
- `Quit LocalWhisper`: stop the app.

## Permissions

LocalWhisper needs two macOS permissions:

- Microphone: required for recording.
- Accessibility: required for simulated paste into the active app.

If dictation records but no text appears, check:

```text
System Settings > Privacy & Security > Accessibility
System Settings > Privacy & Security > Microphone
```

After changing permissions, relaunch LocalWhisper.

## Data Locations

Model files:

```sh
~/Library/Application Support/LocalWhisper/models
```

Preferences:

```sh
~/Library/Preferences/dev.syntheticsea.LocalWhisper.plist
```

Stored preferences currently include:

- Selected audio input device UID.
- Selected audio input device name.
- Selected Whisper model ID.

To reset app preferences:

```sh
defaults delete dev.syntheticsea.LocalWhisper
```

## Troubleshooting

### The App Says A Model Is Missing

Make sure at least the default model exists:

```sh
ls -lh "$HOME/Library/Application Support/LocalWhisper/models/ggml-large-v3-turbo.bin"
```

Then quit and relaunch LocalWhisper.

### Recording Works But No Text Is Pasted

Check Accessibility permission first. LocalWhisper uses a simulated Command-V
paste after transcription finishes.

Also make sure the menu bar icon returns to idle before starting another
dictation. While the hourglass icon is shown, the app is still processing.

### The Mac Microphone Or AirPods Do Not Work

Open the menu bar item and choose the input under `Input Source`.

If a previously selected device is disconnected, LocalWhisper falls back to the
system default input. Reconnect the device or choose another input source.

### AirPods Audio Quality Changes While Dictating

This is expected Bluetooth headset behavior on macOS. When the AirPods
microphone is active, macOS may switch the AirPods into a bidirectional headset
profile. That can briefly interrupt playback and lower playback quality while
recording.

To avoid that, choose the Mac microphone as the input source while keeping
AirPods as the output device.

### CADefaultDeviceAggregate Appears Elsewhere

LocalWhisper filters macOS system wrapper devices from its input menu. If a
similar wrapper appears in another audio tool, prefer a real hardware input such
as the Mac microphone or AirPods.

## Personal Build Notes

This repo is currently set up for local personal use, not public distribution.

- The app uses automatic code signing from Xcode.
- The app is not currently packaged, notarized, or distributed through Homebrew.
- Whisper model files are stored outside the app bundle.
- Release builds can be copied into `/Applications` manually.

## License

MIT. See [LICENSE](LICENSE).

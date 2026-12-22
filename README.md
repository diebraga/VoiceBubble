# VoiceBubble

<img src="VoiceBubble.png" width="112" alt="Mint microphone with five sound bars">

An experimental macOS accessibility app for people who find keyboard shortcuts or holding down a key difficult. One click to start dictation, another to finish. The aim is to insert the result at the original caret without sending a message.

VoiceBubble is an independent project. It relies on the accessibility interface of the installed ChatGPT desktop app. Compatibility depends on the app version and must be tested before relying on it. Keep your usual dictation tool available.

## Privacy

ChatGPT handles transcription under your account settings. Dictation audio may leave your Mac. VoiceBubble does not need an API key. Its optional microphone meter measures local volume without saving audio. Never use it for secrets.

## Try on macOS 14 or later

1. From a checkout with Xcode command-line tools, run `./build.sh`. This runs the policy tests, builds the app with Swift and signs it locally. Alternatively open VoiceBubble.xcodeproj in Xcode. Regenerate with XcodeGen only after changing project.yml.
2. Copy .build/VoiceBubble.app to ~/Applications and open it. The waveform menu controls size, position lock, sound, launch at login and optional silence detection. Drag the floating button to reposition it.
3. The first click requests **System Settings → Privacy & Security → Accessibility**. Only grant this to a build you trust. Rebuilding with ad hoc signing can require reauthorization. Allow microphone access for the optional meter, or turn off Voice animation. ChatGPT needs its own microphone access.
4. Open a blank ChatGPT conversation with Dictate visible. Put the caret in a disposable TextEdit document, then click the bubble. ChatGPT stays behind your windows. It comes forward briefly only if it ignores the background press. Speak once the bars appear. Click again to finish and wait for the checkmark. The small X on the bubble cancels without inserting anything. Never type into the ChatGPT draft during transfer.
5. If automation stops, **check the ChatGPT microphone indicator and finish or cancel there**. Cancelling a transfer cannot always stop recording. Inspect both fields before retrying. If a transcript could not be inserted, put the caret in a field and click the bubble again to insert it.

## How it works and limitations

The panel does not take keyboard focus. The app looks for a uniquely labelled Dictate button near a single empty editable field. ChatGPT acknowledges accessibility presses on its dictation buttons without acting on them, so the app gives that exact button keyboard focus, checks it, and sends Space to ChatGPT only. It then confirms that recording started or stopped. It never presses Return, clicks Send, simulates global shortcuts or changes the clipboard. It requires a supported finish button and a stable, nonempty draft after Dictate returns. The labels Dictate, Stop dictation and Cancel dictation were verified on the live client in December 2026. UI changes or localization may break recognition.

The original field contents and UTF-16 selection are held in memory for the session. Insertion requires a writable AXSelectedText attribute and matching field, contents and selection. Web fields that accept the text without inserting it are typed into instead. Some web editors do not expose these. The source is cleared only after a successful read-back and only if unchanged. A secure field reported by macOS is rejected. Avoid sensitive fields even if an app fails to label them correctly.

Voice animation uses the default microphone. The five bars show recent volume samples. Reduce Motion disables movement. Automatic stop is off by default and requires the meter, a loud enough initial sound and subsequent quiet. Background noise or soft speech can affect it. Login launch depends on macOS login item approval and signing.

See [PLAN.md](PLAN.md) for validation status. This project is not affiliated with OpenAI.

# Instructions for AI assistants

VoiceBubble is a macOS accessibility app. It clicks the dictation buttons of the ChatGPT, Claude or Gemini desktop app and inserts the text where the user was typing. It has no speech engine of its own and needs no API key.

The user may find typing, holding keys or repeated clicking hard. Do every step you can yourself, group your questions, and give one short instruction at a time for the steps only they can do.

## Rules

- To install, do not edit the source. If something fails, find the cause first.
- Ask before installing any software, replacing an existing VoiceBubble or resetting a permission.
- The user signs in and grants macOS permissions themselves. Never ask for a password or a code. Never bypass Gatekeeper, SIP or the privacy database, and never use `sudo` to build.
- Never press Send, and never test in a real conversation, email or document.
- Report only what you checked. A successful build does not prove that dictation works.

## Install

### 1. Check the Mac

```bash
sw_vers -productVersion
sysctl -n hw.optional.arm64 2>/dev/null || echo 0
xcode-select -p
xcrun swiftc --version
df -h ~ | tail -1
```

- **macOS 14 or later** is required. If it is older, stop and explain.
- `1` means Apple silicon, `0` means Intel. Do not use `uname -m`: it says `x86_64` in a Rosetta terminal, which would also build the wrong version. VoiceBubble has not been tested on Intel.
- Command line tools missing: run `xcode-select --install`. The user confirms the window. Wait for the end of the download, then check again. Full Xcode is not needed.
- `swiftc` asks for a license: the user runs `sudo xcodebuild -license` themselves.
- `.build` takes about 300 MB.

### 2. Check the engines

This uses the same lookup as VoiceBubble, so an app it does not find is missing for VoiceBubble too:

```bash
for id in com.openai.codex com.openai.chat com.anthropic.claudefordesktop com.google.GeminiMacOS; do
  osascript -l JavaScript -e "ObjC.import('AppKit'); const u = \$.NSWorkspace.sharedWorkspace.URLForApplicationWithBundleIdentifier('$id'); '$id: ' + (u.isNil() ? 'missing' : u.path.js)"
done
```

| Engine | Identifier | Official download | Homebrew cask | Needs |
|---|---|---|---|---|
| ChatGPT | `com.openai.codex` or `com.openai.chat` | https://chatgpt.com/download | `chatgpt` | See the download page |
| Claude | `com.anthropic.claudefordesktop` | https://claude.com/download | `claude` | See the download page |
| Gemini | `com.google.GeminiMacOS` | https://gemini.google/mac/ | `google-gemini` | macOS 15, Apple silicon |

**One engine is enough.** Tell the user which ones you found. A website, a browser tab or a web app added to the Dock does not count.

If none is installed, say so clearly before going on, for example:

> VoiceBubble needs ChatGPT, Claude or Gemini on this Mac, and none is installed. Which one do you use? I can install it, then you sign in.

Then, with their agreement:

- If Homebrew is already there, run `brew install --cask NAME` with a cask from the table. **The cask named `gemini` is an unrelated file cleaner by MacPaw.** Do not install Homebrew only for this.
- Otherwise open the official page and let the user download it. Use no other site.
- Run the check again. An app found inside a disk image or Downloads must be moved to Applications.

Next, the user opens the engine, signs in, allows its microphone and **tries its own dictation button once**. If that fails, VoiceBubble cannot work: fix it first. Dictation may depend on the account, plan, region or a work policy.

### 3. Build

Clone outside iCloud Drive. A synced Desktop or Documents folder can add file attributes that make signing fail.

```bash
mkdir -p ~/Developer && cd ~/Developer
git clone https://github.com/diebraga/VoiceBubble.git
cd VoiceBubble
./build.sh
```

If the folder exists, look at `git status` and use `git pull --ff-only`. Do not discard local changes.

Expect `checks passed` and exit code 0. The message `No unique Apple Development identity` is normal: the app is signed for this Mac only, and no paid Apple account is needed. Build on each Mac instead of copying the app from another one, which Gatekeeper may block.

### 4. Put it in Applications

Use `/Applications`: the app's own messages name that path. If a copy exists there or in `~/Applications`, ask, quit it, and move it aside. Keep only one installed copy, or macOS may give the permission to the wrong one.

```bash
osascript -e 'if application id "com.diebraga.VoiceBubble" is running then tell application id "com.diebraga.VoiceBubble" to quit'
ditto .build/VoiceBubble.app /Applications/VoiceBubble.app
codesign --verify --strict /Applications/VoiceBubble.app
open /Applications/VoiceBubble.app
```

If `/Applications` is not writable, use `~/Applications` and tell the user.

### 5. Permissions, by the user

1. Click the bubble once. macOS asks for Accessibility.
2. In **System Settings → Privacy & Security → Accessibility**, turn on VoiceBubble. This lets it control other apps, so say so.
3. Allow the microphone if asked. VoiceBubble only uses it to animate the bars. The engine needs its own microphone permission.

You can open the right page: `open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"`. Quit and reopen VoiceBubble if it does not notice the change. On a work or school Mac, an administrator may block this: do not work around it.

### 6. Choose the engine and test

Hover over the bubble, click the wrench and pick an installed engine. The bubble's menu shows `Accessibility: enabled` and lists only the engines it found. ChatGPT is the default. **If the chosen engine is missing, VoiceBubble silently uses another one**, so check which one is ticked.

Test with the user's voice and language in an empty TextEdit document:

1. Put the caret in the document and click the bubble.
2. Speak once the bars appear, then click again.
3. The text appears in the document and nothing was sent in the engine.
4. Start again and cancel with the small X. Check that the engine's microphone is off.

Finish with a short report: macOS version, chip, engine and its version, interface language, what worked and what was not tested.

## Problems

| Message or symptom | Likely cause | What to do |
|---|---|---|
| `Install ChatGPT, Claude or Gemini first` | No engine found | Step 2 |
| `Open … first` | The engine did not start | Open it by hand and finish its sign-in or update |
| `Allow VoiceBubble in Accessibility` | Permission not granted | Step 5 |
| `Accessibility still blocked` | Permission belongs to an older build, common after an update | Remove VoiceBubble from the list with the minus button, add it again, reopen it |
| `Restore the … window` | The engine has no usable window | Open its main window, not a mini chat |
| `Dictate unavailable` | Signed out, microphone off, or button not recognized | Try dictation in the engine, then see below |
| `Cannot find the … message box` | Unusual screen or changed interface | Open a new chat and close dialogs, keeping existing drafts |
| `… did not start recording` | Microphone or permission problem in the engine | Check its microphone permission and the input device |
| `No transcript received` | Network, silence or wrong microphone | Check the connection and the draft in the engine |
| `Check insertion` | The text field refused the text | The text is still in the engine. Try TextEdit |
| Bars do not move but dictation works | VoiceBubble's own microphone permission | Optional: allow it, or turn off Voice animation |
| Bubble not visible | Off screen after a display change | Use Settings → Reset position in the VoiceBubble menu |
| Build error in `.build/modules` after moving the folder | Old compiler cache | Move `.build` aside and build again |
| `resource fork, Finder information, or similar detritus not allowed` | Synced folder | Clone outside iCloud Drive |

If recording may still be running, check the microphone indicator and stop it in the engine first.

## A button is not recognized

ChatGPT and Claude buttons are found by their name. The names for the 65 ChatGPT interface languages and the languages Claude ships are included in `App/Policy.swift`, copied from the apps' own translations in December 2026. Only English was checked in the live apps. Gemini uses the identifiers `mic_button` and `recording_stop_button`, whatever the language.

1. Update the engine and try again. If it still fails, offer another engine or the English interface.
2. Otherwise read the exact name of the start, stop and cancel buttons, with Accessibility Inspector or from the user. Do not guess or translate them.
3. Changing the code needs the user's agreement. Add the exact names in `App/Policy.swift` with a check in `Tests/main.swift`. **Never match part of a name, click by position, or loosen the rules that refuse Send buttons or two possible matches.** Pressing the wrong button can send a private message.
4. Run `./build.sh`, repeat step 6, and suggest a pull request so other people get the fix. Never include conversation text, names or audio.

## Update and remove

- **Update:** `git pull --ff-only`, then steps 3 to 6. Without an Apple certificate, macOS usually asks for Accessibility again.
- **Remove:** turn off Launch at login, quit VoiceBubble, move the app to the Trash and remove it from the Accessibility list. Leave the engines installed.

## Working on the code

Read [README.md](README.md) and [PLAN.md](PLAN.md). `./build.sh` runs the checks and builds the app. Pure rules live in `App/Policy.swift` and each needs a check. Do not commit, push or publish unless the user asks.

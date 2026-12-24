import Cocoa

enum Phase { case idle, starting, listening, waiting, success, error }

// The app whose own dictation does the transcription.
enum Engine: String, CaseIterable {
    case chatgpt, claude, gemini
    static var current: Engine {
        // Use the other app when the chosen one is not installed.
        get {
            let chosen = Engine(rawValue: UserDefaults.standard.string(forKey: "engine") ?? "") ?? .chatgpt
            return chosen.installed ? chosen : allCases.first(where: \.installed) ?? chosen
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "engine") }
    }
    var name: String { switch self { case .chatgpt: "ChatGPT"; case .claude: "Claude"; case .gemini: "Gemini" } }
    var ids: [String] { switch self {
        case .chatgpt: ["com.openai.codex","com.openai.chat"]
        case .claude: ["com.anthropic.claudefordesktop"]
        case .gemini: [GeminiControls.bundle]
        } }
    var installed: Bool { ids.contains { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil } }
    // Claude and Gemini have no cancel button: stop, then discard the text.
    var cancelCommand: Command { self == .chatgpt ? .cancel : .finish }
    func press(_ button: AXUIElement, in app: NSRunningApplication) async -> Bool {
        if self == .chatgpt { return await Composer.pressSpace(button, in: app) }
        return AXUIElementPerformAction(button, "AXPress" as CFString) == .success
    }
}

@MainActor final class Session {
    private var engine = Engine.current
    var phase = Phase.idle
    var display: (Phase, String) -> Void = { _,_ in }
    let meter = Meter()
    private var lastApp: NSRunningApplication?
    func remember(_ app: NSRunningApplication?) {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        lastApp = app
    }
    func frontmost() -> NSRunningApplication? {
        let app = NSWorkspace.shared.frontmostApplication
        remember(app)
        if app?.processIdentifier == ProcessInfo.processInfo.processIdentifier { return lastApp }
        return app
    }
    private var destination: Destination?
    private var chat: NSRunningApplication?
    private var source: Composer?
    private var requestedAccess = false
    private var delivery = Delivery.retain
    private var generation = 0
    private var deadline: Task<Void, Never>?
    private var stopConfirmed = false
    // A transcript still in ChatGPT after a failed insertion. The next click retries it.
    private var retained: (full: String, source: Composer, client: NSRunningApplication)?

    func show(_ p: Phase, _ message: String) {
        phase = p
        display(p, message)
    }
    func end(_ message: String, success: Bool = false) {
        generation += 1
        deadline?.cancel()
        deadline = nil
        meter.stop()
        delivery = .retain
        destination = nil; source = nil; chat = nil
        show(success ? .success : .error, message)
        let token = generation
        Task {
            try? await Task.sleep(for: .seconds(success ? 1 : 7))
            if token == generation, phase == .error || phase == .success { show(.idle, "Start dictation") }
        }
    }
    func click() {
        switch phase {
        case .idle, .success, .error:
            generation += 1
            let token = generation
            if let r = retained {
                retained = nil
                let front = frontmost()
                if front?.processIdentifier != r.client.processIdentifier, r.source.active(r.client),
                   let editor = r.source.resultField(), editor.value == r.full {
                    show(.waiting, "Inserting")
                    Task {
                        var target: Destination?
                        if let front { target = await Destination.find(front) }
                        guard token == generation else { return }
                        await deliver(token, r.full, editor, r.source, r.client, target)
                    }
                    return
                }
            }
            show(.starting, "Preparing dictation")
            Task { await start(token) }
        case .listening:
            let token = generation
            let front = frontmost()
            stopConfirmed = false
            show(.waiting, "Waiting — click to cancel transfer")
            meter.stop()
            armDeadline(token, seconds: 10)
            Task { await finish(token, front: front) }
        case .waiting:
            cancel()
        default: break
        }
    }
    func cancel() {
        guard let chat, let source else { end("Cancelled"); return }
        generation += 1
        let token = generation
        // Claude writes while listening, and either app may still deliver once stopped.
        let expectsText = engine != .chatgpt || phase == .waiting
        deadline?.cancel()
        meter.stop()
        show(.starting, "Cancelling")
        Task {
            // Never leave the microphone open silently.
            var stopped = !source.recordingVisible()
            if !stopped { stopped = await operate(chat, { source.control(engine.cancelCommand) }, until: { !source.recordingVisible() }) }
            if stopped && expectsText { await discard(source) }
            guard token == generation else { return }
            end(stopped ? "Cancelled" : "Could not cancel. Check the \(engine.name) microphone.")
            // A cancellation the user asked for is not an error.
            if stopped { show(.idle, "Start dictation") }
        }
    }
    // Wait for the late text to settle, then take out only what was dictated.
    private func discard(_ source: Composer) async {
        var last = "", same = 0
        for _ in 0..<20 {
            try? await Task.sleep(for: .milliseconds(200))
            let text = source.resultField()?.value ?? ""
            same = text == last ? same + 1 : 0
            last = text
            if same >= 4, Dictated(before: source.draft, after: text) != nil { break }
        }
        if let editor = source.resultField(), let dictated = Dictated(before: source.draft, after: last) {
            _ = await source.remove(dictated, from: last, in: editor)
        }
    }
    func start(_ token: Int) async {
        guard token == generation else { return }
        engine = Engine.current
        guard AXIsProcessTrusted() else {
            if requestedAccess {
                end("Accessibility still blocked. Remove VoiceBubble and add /Applications/VoiceBubble.app again.")
                return
            }
            requestedAccess = true
            end("Allow VoiceBubble in Accessibility")
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            return
        }
        var found = engine.ids.compactMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first }.first
        // Gemini keeps running without a window (closed, or in its mini chat). Opening it again restores one.
        if found.flatMap(Composer.mainWindow) == nil, let url = found?.bundleURL ?? engine.ids.compactMap({NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)}).first {
            let previous = frontmost()
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            found = try? await NSWorkspace.shared.openApplication(at: url, configuration: config)
            if let app = found, await until(8, { Composer.mainWindow(app) != nil }),
               let previous, previous != app, await until(1, { app.isActive }) {
                // Gemini comes forward even when asked not to. Give the user's field back.
                _ = await bringForward(previous)
            }
        }
        guard token == generation else { return }
        guard let client = found else { end(engine.installed ? "Open \(engine.name) first" : "Install ChatGPT, Claude or Gemini first"); return }
        chat = client
        if let front = frontmost() { Destination.expose(front) }
        // Electron may expose its document only after accessibility is requested.
        Destination.expose(client)
        for _ in 0..<5 {
            try? await Task.sleep(for: .milliseconds(300))
            guard token == generation else { return }
            if let composer = Composer(client), composer.active(client) {
                let started = await operate(client, { composer.control(.start) }, until: { composer.recordingVisible() })
                guard token == generation else {
                    if started { _ = await operate(client, { composer.control(engine.cancelCommand) }, until: { !composer.recordingVisible() }) }
                    return
                }
                guard started else { end("\(engine.name) did not start recording. Check its window."); return }
                source = composer
                show(.listening, "Finish dictation")
                if UserDefaults.standard.bool(forKey: "meter") {
                    meter.start()
                    Task {
                        while token == generation && phase == .listening {
                            try? await Task.sleep(for: .milliseconds(250))
                            guard token == generation, phase == .listening else { return }
                            if meter.quiet(for: UserDefaults.standard.double(forKey: "silence")) {
                                click()
                                return
                            }
                        }
                    }
                }
                return
            }
        }
        guard let w = Composer.mainWindow(client) else { end("Restore the \(engine.name) window."); return }
        let tree = Composer.nodes(w,limit:1800)
        if (engine == .gemini ? Composer.geminiButton(.start, in: tree) : Composer.button(.start, in: tree)) == nil {
            end("Dictate unavailable. Check that you are signed in to \(engine.name) and its microphone is on.")
        } else {
            end("Cannot find the \(engine.name) message box.")
        }
    }
    private func until(_ seconds: Double, _ done: () -> Bool) async -> Bool {
        for _ in 0..<Int(seconds * 10) {
            if done() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return done()
    }
    // AXFrontmost works from a nonactivating panel, where NSRunningApplication.activate can be ignored.
    private func bringForward(_ app: NSRunningApplication) async -> Bool {
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(app.processIdentifier), "AXFrontmost" as CFString, kCFBooleanTrue)
        return await until(1.5) { app.isActive }
    }
    // Press one dictation button for real and confirm its effect. The app stays behind the
    // user's windows; it only comes forward briefly if it ignores the background press.
    private func operate(_ client: NSRunningApplication, _ find: () -> AXUIElement?, until done: () -> Bool) async -> Bool {
        if let button = find(), await engine.press(button, in: client), await until(2, done) { return true }
        if done() { return true }
        let previous = frontmost()
        var ok = false
        if await bringForward(client), let button = find(), await engine.press(button, in: client) {
            ok = await until(2.5, done)
        }
        if let previous, previous != client { _ = await bringForward(previous) }
        return ok
    }
    private func armDeadline(_ token: Int, seconds: Int) {
        deadline?.cancel()
        deadline = Task {
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard generation == token, phase == .waiting else { return }
            end(stopConfirmed ? "No transcript received. Check your connection and the \(engine.name) draft and microphone."
                              : "Could not confirm stop. Check the \(engine.name) microphone.")
        }
    }

    func finish(_ token: Int, front: NSRunningApplication?) async {
        guard generation == token, let source, let client = chat else { return }
        let inChat = front?.processIdentifier == client.processIdentifier
        // Keep potentially slow accessibility reads off the event loop. Discard
        // stale work before pressing any button or inserting text.
        let target = await Task.detached { () -> Destination? in
            guard !inChat, let front, front.isActive else { return nil }
            return await Destination.find(front)
        }.value
        guard generation == token else { return }
        destination = target
        delivery = Delivery.route(inChat: inChat, editable: target != nil)
        var pressed = false
        for _ in 0..<2 {
            pressed = await operate(client, { source.active(client) ? source.finishButton(client) : nil },
                                    until: { !source.recordingVisible() })
            guard generation == token else { return }
            if pressed { break }
            try? await Task.sleep(for: .milliseconds(200))
            guard generation == token else { return }
        }
        stopConfirmed = pressed
        if pressed { armDeadline(token, seconds: 30) }
        var stable = Stability()
        let didPress = pressed
        while token == generation {
            try? await Task.sleep(for: .milliseconds(250))
            guard token == generation else { return }
            let sample = await Task.detached { () -> (AXUIElement, String)? in
                guard source.active(client), let editor = source.resultField(),
                      let value = editor.value,
                      Dictated(before: source.draft, after: value) != nil else { return nil }
                // With text in the editor, Dictate may be replaced by Send.
                // Never require that the original microphone reappear.
                guard TranscriptGate.ready(pressed: didPress,
                    micReturned: !didPress && source.control(.start) != nil,
                    stillRecording: source.recordingVisible()) else { return nil }
                return (editor, value)
            }.value
            guard token == generation else { return }
            guard let text = stable.accept(sample?.1, finished: sample != nil),
                  let editor = sample?.0 else { continue }
            deadline?.cancel()
            if delivery == .composer { end("Dictated in \(engine.name)", success:true); return }
            await deliver(token, text, editor, source, client, delivery == .field ? destination : nil)
            return
        }
    }
    private func deliver(_ token: Int, _ full: String, _ editor: AXUIElement, _ source: Composer,
                         _ client: NSRunningApplication, _ target: Destination?) async {
        func keep(_ reason: String) {
            retained = (full, source, client)
            end(reason + " Put the cursor in a field, then click the bubble to insert the text.")
        }
        guard let target else { keep("No editable cursor."); return }
        AXUIElementSetMessagingTimeout(editor, 0.7)
        AXUIElementSetMessagingTimeout(target.field, 0.7)
        guard editor.value == full, let dictated = Dictated(before: source.draft, after: full),
              let expected = target.insert(target.original.spaced(dictated.text)) else {
            keep("Could not insert here."); return
        }
        let inserted = await until(1.5) { target.field.value.map { Snapshot.same($0, expected) } ?? false }
        guard generation == token else { return }
        // Something may already be in the field, so an automatic retry could duplicate it.
        guard inserted else { end("Check insertion. Text retained in \(engine.name)."); return }
        let cleared = await source.remove(dictated, from: full, in: editor)
        guard generation == token else { return }
        end(cleared ? "Inserted" : "Inserted. A copy stayed in \(engine.name).", success: true)
    }
}

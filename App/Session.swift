import Cocoa

enum Phase { case idle, starting, listening, waiting, success, error }

@MainActor final class Session {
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
    private var retained: (text: String, source: Composer, client: NSRunningApplication)?
    private let ids = ["com.openai.codex","com.openai.chat"]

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
                   let editor = r.source.resultField(), editor.value == r.text {
                    show(.waiting, "Inserting")
                    Task {
                        var target: Destination?
                        if let front { target = await Destination.find(front) }
                        guard token == generation else { return }
                        await deliver(token, r.text, editor, r.source, r.client, target)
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
        deadline?.cancel()
        meter.stop()
        show(.starting, "Cancelling")
        Task {
            // Never leave the microphone open silently.
            var stopped = !source.recordingVisible()
            if !stopped { stopped = await operate(chat, { source.control(.cancel) }, until: { !source.recordingVisible() }) }
            guard token == generation else { return }
            end(stopped ? "Cancelled" : "Could not cancel. Check the ChatGPT microphone.")
            // A cancellation the user asked for is not an error.
            if stopped { show(.idle, "Start dictation") }
        }
    }
    func start(_ token: Int) async {
        guard token == generation else { return }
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
        var found = ids.compactMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first }.first
        if found == nil, let url = ids.compactMap({NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)}).first {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            found = try? await NSWorkspace.shared.openApplication(at: url, configuration: config)
        }
        guard token == generation else { return }
        guard let client = found else { end("Open ChatGPT first"); return }
        chat = client
        if let front = frontmost() { Destination.expose(front) }
        let root = AXUIElementCreateApplication(client.processIdentifier)
        // Electron may expose its document only after accessibility is requested.
        if client.bundleIdentifier == "com.openai.codex" {
            AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        for _ in 0..<5 {
            try? await Task.sleep(for: .milliseconds(300))
            guard token == generation else { return }
            if let composer = Composer(client), composer.active(client) {
                let started = await operate(client, { composer.control(.start) }, until: { composer.recordingVisible() })
                guard token == generation else {
                    if started { _ = await operate(client, { composer.control(.cancel) }, until: { !composer.recordingVisible() }) }
                    return
                }
                guard started else { end("ChatGPT did not start recording. Check its window."); return }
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
        guard let w = Composer.mainWindow(client) else { end("Restore the ChatGPT window."); return }
        if Composer.button(.start, in: Composer.nodes(w,limit:1800)) == nil {
            end("Dictate unavailable. Check the ChatGPT microphone.")
        } else {
            end("Cannot verify an empty input. Your draft is safe.")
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
    // Press one ChatGPT button for real and confirm its effect. ChatGPT stays behind the
    // user's windows; it only comes forward briefly if it ignores the background press.
    private func operate(_ client: NSRunningApplication, _ find: () -> AXUIElement?, until done: () -> Bool) async -> Bool {
        if let button = find(), await Composer.pressSpace(button, in: client), await until(2, done) { return true }
        if done() { return true }
        let previous = frontmost()
        var ok = false
        if await bringForward(client), let button = find(), await Composer.pressSpace(button, in: client) {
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
            end(stopConfirmed ? "No transcript received. Check the ChatGPT draft and microphone."
                              : "Could not confirm stop. Check the ChatGPT microphone.")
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
                      let value = editor.value, !value.isEmpty else { return nil }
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
            if delivery == .composer { end("Dictated in ChatGPT", success:true); return }
            await deliver(token, text, editor, source, client, delivery == .field ? destination : nil)
            return
        }
    }
    private func deliver(_ token: Int, _ text: String, _ editor: AXUIElement, _ source: Composer,
                         _ client: NSRunningApplication, _ target: Destination?) async {
        func keep(_ reason: String) {
            retained = (text, source, client)
            end(reason + " Put the cursor in a field, then click the bubble to insert the text.")
        }
        guard let target else { keep("No editable cursor."); return }
        AXUIElementSetMessagingTimeout(editor, 0.7)
        AXUIElementSetMessagingTimeout(target.field, 0.7)
        guard editor.value == text, let expected = target.insert(target.original.spaced(text)) else {
            keep("Could not insert here."); return
        }
        let inserted = await until(1.5) { target.field.value.map { Snapshot.same($0, expected) } ?? false }
        guard generation == token else { return }
        // Something may already be in the field, so an automatic retry could duplicate it.
        guard inserted else { end("Check insertion. Text retained in ChatGPT."); return }
        source.clearIfUnchanged(text, in: editor)
        // The editor empties asynchronously and may report a lone line break.
        let cleared = await until(1) { editor.value?.trimmingCharacters(in: .whitespacesAndNewlines) == "" }
        guard generation == token else { return }
        end(cleared ? "Inserted" : "Inserted. Clear ChatGPT before reuse.", success: true)
    }
}

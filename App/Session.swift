import Cocoa

enum Phase { case idle, starting, listening, waiting, success, error }

@MainActor final class Session {
    var phase = Phase.idle
    var display: (Phase, String) -> Void = { _,_ in }
    let meter = Meter()
    private var destination: Destination?
    private var chat: NSRunningApplication?
    private var source: Composer?
    private var generation = 0
    private let ids = ["com.openai.codex","com.openai.chat"]

    func show(_ p: Phase, _ message: String) {
        phase = p
        display(p, message)
    }
    func end(_ message: String, success: Bool = false) {
        generation += 1
        meter.stop()
        destination = nil; source = nil; chat = nil
        show(success ? .success : .error, message)
        let token = generation
        Task {
            try? await Task.sleep(for: .seconds(success ? 1 : 7))
            if token == generation { show(.idle, "Start dictation") }
        }
    }
    func click() {
        switch phase {
        case .idle, .success, .error:
            generation += 1
            let token = generation
            show(.starting, "Preparing dictation")
            Task { await start(token) }
        case .listening:
            let token = generation
            show(.waiting, "Transcribing")
            Task { await finish(token) }
        default: break
        }
    }
    func cancel() {
        if phase == .listening, let chat, let source, source.active(chat), source.press(.cancel) {
            end("Cancelled")
        } else {
            end("Transfer stopped. Check ChatGPT for active dictation.")
        }
    }
    func start(_ token: Int) async {
        guard token == generation else { return }
        guard AXIsProcessTrusted() else {
            end("Allow VoiceBubble in Accessibility")
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            return
        }
        guard let app = NSWorkspace.shared.frontmostApplication,
              !ids.contains(app.bundleIdentifier ?? ""), let target = Destination(app)
        else { end("Place the cursor in a supported field outside ChatGPT"); return }
        destination = target
        var found = ids.compactMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first }.first
        if found == nil, let url = ids.compactMap({NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)}).first {
            found = try? await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
        guard token == generation else { return }
        guard let client = found else { end("Open ChatGPT first"); return }
        chat = client
        client.activate(options: [])
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(300))
            guard token == generation else { return }
            guard client.isActive else { continue }
            if let composer = Composer(client), composer.active(client) {
                guard composer.press(.start) else { break }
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
        end("Check ChatGPT. Open an empty chat with Dictate visible.")
    }
    func finish(_ token: Int) async {
        guard generation == token else { return }
        meter.stop()
        guard let source, let client = chat, let target = destination,
              source.active(client), source.press(.finish)
        else { end("Finish in ChatGPT manually. The microphone may still be on."); return }
        var stable = Stability()
        for _ in 0..<120 {
            try? await Task.sleep(for: .milliseconds(300))
            guard generation == token else { return }
            guard source.active(client) else { end("Transfer stopped. Check ChatGPT."); return }
            guard let text = stable.accept(source.field.value, finished: source.control(.start) != nil)
            else { continue }
            target.app.activate(options: [])
            for _ in 0..<15 {
                try? await Task.sleep(for: .milliseconds(100))
                guard generation == token else { return }
                if target.app.isActive { break }
            }
            guard source.field.value == text, let expected = target.insert(text) else {
                end("Destination changed. Text retained in ChatGPT."); return
            }
            try? await Task.sleep(for: .milliseconds(200))
            guard generation == token else { return }
            guard target.field.value == expected else {
                end("Check insertion. Text retained in ChatGPT."); return
            }
            source.clearIfUnchanged(text)
            end(source.field.value == "" ? "Inserted" : "Inserted. Clear ChatGPT before reuse.", success: true)
            return
        }
        end("Timed out. Check the ChatGPT draft.")
    }
}

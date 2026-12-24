import Cocoa
import ApplicationServices

extension AXUIElement {
    func read(_ key: String) -> CFTypeRef? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, key as CFString, &v) == .success else { return nil }
        return v
    }
    func element(_ key: String) -> AXUIElement? {
        guard let v = read(key), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }
    func writable(_ key: String) -> Bool {
        var ok = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(self, key as CFString, &ok) == .success && ok.boolValue
    }
    var field: Bool {
        guard let role = read("AXRole") as? String, ["AXTextArea","AXTextField","AXComboBox"].contains(role),
              read("AXSubrole") as? String != "AXSecureTextField",
              read("AXProtectedContent") as? Bool != true else { return false }
        return true
    }
    var value: String? { read("AXValue") as? String }
    var snapshot: Snapshot? {
        guard field, let v = read("AXSelectedTextRange"), CFGetTypeID(v) == AXValueGetTypeID(),
              let text = value else { return nil }
        var r = CFRange()
        guard AXValueGetValue(v as! AXValue, .cfRange, &r), r.location >= 0, r.length >= 0,
              r.location <= text.utf16.count, r.length <= text.utf16.count - r.location else { return nil }
        return Snapshot(text: text, range: NSRange(location: r.location, length: r.length))
    }
}

struct Destination {
    let app: NSRunningApplication
    let field: AXUIElement
    let original: Snapshot
    static func focus(_ app: NSRunningApplication) -> AXUIElement? {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.6)
        if let f = root.element("AXFocusedUIElement"), f.field { return f }
        if let f = AXUIElementCreateSystemWide().element("AXFocusedUIElement") {
            var pid: pid_t = 0
            if AXUIElementGetPid(f,&pid) == .success, pid == app.processIdentifier, f.field { return f }
        }
        return root.element("AXFocusedUIElement")
    }
    // Electron apps (Claude, VS Code, Slack...) hide their fields until asked. Others ignore this.
    static func expose(_ app: NSRunningApplication) {
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(app.processIdentifier),
                                     "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }
    // The field tree is built asynchronously, so allow it a moment.
    static func find(_ app: NSRunningApplication) async -> Destination? {
        expose(app)
        for _ in 0..<10 {
            if let found = Destination(app) { return found }
            try? await Task.sleep(for: .milliseconds(150))
        }
        return nil
    }
    init?(_ app: NSRunningApplication) {
        guard let field = Self.focus(app), let original = field.snapshot else { return nil }
        self.app = app
        self.field = field
        self.original = original
    }
    func insert(_ text: String) -> String? {
        guard !app.isTerminated, app.isActive, let current = Self.focus(app),
              CFEqual(current, field), field.snapshot == original,
              let expected = original.replacing(with:text) else { return nil }
        if field.writable("AXSelectedText"),
           AXUIElementSetAttributeValue(field,"AXSelectedText" as CFString,text as CFString) == .success {
            // Web fields can report success without inserting. Type only if nothing changed.
            for _ in 0..<6 {
                usleep(50_000)
                if field.snapshot != original { return expected }
            }
        }
        // Some web fields expose a selection but only support typing. Do not
        // submit a Return or touch the clipboard. Verify focus before typing.
        guard app.isActive, let focus = Self.focus(app), CFEqual(focus,field),
              field.snapshot == original, !text.contains("\n"), !text.contains("\r") else { return nil }
        var units = [UniChar]()
        func flush() -> Bool {
            guard !units.isEmpty, app.isActive, let focus = Self.focus(app), CFEqual(focus,field),
                  let down = CGEvent(keyboardEventSource:nil, virtualKey:0, keyDown:true),
                  let up = CGEvent(keyboardEventSource:nil, virtualKey:0, keyDown:false) else { return false }
            for event in [down,up] {
                event.flags = []
                event.keyboardSetUnicodeString(stringLength:units.count,unicodeString:units)
                event.postToPid(app.processIdentifier)
            }
            units.removeAll()
            return true
        }
        for ch in text {
            let next = String(ch).utf16
            if units.count + next.count > 16 && !flush() { return nil }
            units.append(contentsOf:next)
        }
        guard flush() else { return nil }
        return expected
    }
}

// Search near a unique dictation button, never click by coordinates or press Return.
struct Composer {
    let window: AXUIElement
    let field: AXUIElement
    let container: AXUIElement
    let anchors: [AXUIElement]
    let originalRole: String
    let draft: String
    let isGemini: Bool

    static func mainWindow(_ app: NSRunningApplication) -> AXUIElement? {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        return root.element("AXMainWindow") ?? root.element("AXFocusedWindow")
    }
    static func nodes(_ root: AXUIElement, limit: Int) -> [AXUIElement] {
        var stack = [root], result = [AXUIElement]()
        while let node = stack.popLast(), result.count < limit {
            result.append(node)
            let role = node.read("AXRole") as? String
            if role == "AXStaticText" || role == "AXButton" || role == "AXTextArea" { continue }
            if let children = node.read("AXChildren") as? [AXUIElement] {
                stack.append(contentsOf: children.suffix(limit))
            }
        }
        return result
    }
    static func button(_ command: Command, in nodes: [AXUIElement], local: Bool = false) -> AXUIElement? {
        if command == .finish {
            let buttons = nodes.filter { $0.read("AXRole") as? String == "AXButton" && $0.read("AXEnabled") as? Bool == true }
            let labels = buttons.map { button in
                ["AXTitle","AXDescription","AXHelp","AXValue","AXIdentifier","AXDOMIdentifier"].compactMap { button.read($0) as? String }
                    .map { $0.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ") }
            }
            guard let index = RecordingControls.finishIndex(labels, local: local) else { return nil }
            return buttons[index]
        }
        let matches = nodes.filter { n in
            let role = n.read("AXRole") as? String
            // Claude exposes Dictate as a toggle until recording starts.
            guard role == "AXButton" || (command == .start && role == "AXCheckBox"), n.read("AXEnabled") as? Bool == true else { return false }
            let labels = ["AXTitle","AXDescription","AXHelp"].compactMap { n.read($0) as? String }
            return labels.contains { Command($0) == command } &&
                !labels.contains { $0.lowercased().contains("send") }
        }
        return matches.count == 1 ? matches.first : nil
    }
    static func geminiButton(_ command: Command, in nodes: [AXUIElement]) -> AXUIElement? {
        let matches = nodes.filter { node in
            guard let id = node.read("AXIdentifier") as? String,
                  GeminiControls.matches(command, id: id),
                  node.read("AXRole") as? String == "AXButton" else { return false }
            return node.read("AXEnabled") as? Bool == true
        }
        return matches.count == 1 ? matches.first : nil
    }
    init?(_ app: NSRunningApplication) {
        isGemini = app.bundleIdentifier == GeminiControls.bundle
        guard let w = Self.mainWindow(app) else { return nil }
        let tree = Self.nodes(w, limit: 1800)
        guard let b = isGemini ? Self.geminiButton(.start, in: tree) : Self.button(.start, in: tree) else { return nil }
        var parent = b
        for _ in 0..<8 {
            guard let p = parent.element("AXParent") else { break }
            parent = p
            let nodes = Self.nodes(p, limit: 100)
            guard nodes.count < 100 else { break }
            let fields = nodes.filter { $0.field && $0.read("AXRole") as? String != "AXComboBox" }
            if fields.count == 1, let f = fields.first, let value = f.value {
                draft = value.trimmingCharacters(in: .newlines)
                window = w; field = f; container = p
                originalRole = f.read("AXRole") as? String ?? ""
                // Retain small ancestors before the recording bar replaces the editor.
                var path = [p]
                for _ in 0..<3 {
                    guard let next = path.last?.element("AXParent"),
                          let role = next.read("AXRole") as? String,
                          ["AXGroup","AXToolbar","AXSplitGroup"].contains(role),
                          Self.nodes(next, limit: 130).count < 130 else { break }
                    path.append(next)
                }
                anchors = path
                return
            }
        }
        return nil
    }
    // ChatGPT can replace its editor while showing the recording controls.
    // Only reacquire a single editor inside the same captured container.
    func resultField() -> AXUIElement? {
        if field.field, let text = field.value, !text.isEmpty { return field }
        for anchor in anchors {
            let nodes = Self.nodes(anchor, limit: 130)
            guard nodes.count < 130 else { continue }
            let editors = nodes.filter { $0.field && $0.read("AXRole") as? String != "AXComboBox" }
            guard editors.count == 1, let editor = editors.first,
                  let role = editor.read("AXRole") as? String,
                  let text = editor.value, !text.isEmpty else { continue }
            let send = nodes.contains { node in
                guard node.read("AXRole") as? String == "AXButton" else { return false }
                return ["AXTitle", "AXDescription", "AXHelp"].contains { attr in
                    guard let name = node.read(attr) as? String else { return false }
                    return ["send", "send message", "envoyer", "envoyer le message", "enviar", "enviar mensagem"]
                        .contains(RecordingControls.normalize(name))
                }
            }
            if ComposerRecovery.editorIndex(roles: [role], originalRole: originalRole,
                hasDictate: isGemini ? Self.geminiButton(.start, in: nodes) != nil : Self.button(.start, in: nodes) != nil, hasSend: send,
                recording: (isGemini ? Self.geminiButton(.finish, in: nodes) : Self.button(.finish, in: nodes, local: true)) != nil) != nil { return editor }
        }
        return nil
    }
    func recordingVisible() -> Bool {
        if isGemini { return control(.finish) != nil }
        for anchor in anchors {
            let nodes = Self.nodes(anchor, limit: 130)
            guard nodes.count < 130 else { continue }
            if Self.button(.finish, in: nodes, local: true) != nil { return true }
            if Self.button(.cancel, in: nodes) != nil { return true }
            // The recording bar can be a sibling of the original field.
        }
        return false
    }
    func finishButton(_ app: NSRunningApplication) -> AXUIElement? {
        if isGemini { return control(.finish) }
        if let b = control(.finish) { return b }
        // Some versions expose the recording action in the application menu.
        // Only accept explicit dictation actions, never a generic Stop or Send.
        let root = AXUIElementCreateApplication(app.processIdentifier)
        guard let menu = root.element("AXMenuBar") else { return nil }
        let matches = Self.nodes(menu, limit: 700).filter { n in
            guard n.read("AXRole") as? String == "AXMenuItem",
                  n.read("AXEnabled") as? Bool == true,
                  let label = n.read("AXTitle") as? String else { return false }
            return ["finish dictation","stop dictation","stop dictating","confirm dictation","terminer la dictée","arrêter la dictée"].contains(RecordingControls.normalize(label))
        }
        return matches.count == 1 ? matches.first : nil
    }

    func active(_ app: NSRunningApplication) -> Bool {
        guard !app.isTerminated, let w = Self.mainWindow(app)
        else { return false }
        return CFEqual(w, window)
    }
    func control(_ c: Command) -> AXUIElement? {
        if isGemini {
            return Self.geminiButton(c, in: Self.nodes(container, limit: 130))
        }
        for anchor in anchors {
            let elements = Self.nodes(anchor, limit: 130)
            guard elements.count < 130 else { continue }
            if let b = Self.button(c, in: elements, local: true) { return b }
        }
        guard c != .start else { return nil }
        return Self.button(c, in: Self.nodes(window, limit: 1800))
    }
    // ChatGPT acknowledges AXPress on its dictation buttons but ignores it.
    // Focus the labelled button, then send Space to ChatGPT only. This works while
    // it stays in the background. Never sent unless that exact button has the focus.
    static func pressSpace(_ button: AXUIElement, in app: NSRunningApplication) async -> Bool {
        AXUIElementSetAttributeValue(button, "AXFocused" as CFString, kCFBooleanTrue)
        try? await Task.sleep(for: .milliseconds(120))
        // A background app reports no focused element, so ask the button itself.
        guard button.read("AXEnabled") as? Bool == true, button.read("AXFocused") as? Bool == true,
              let down = CGEvent(keyboardEventSource: nil, virtualKey: 49, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 49, keyDown: false) else { return false }
        for event in [down, up] {
            event.flags = []
            event.postToPid(app.processIdentifier)
        }
        return true
    }
    // Take the dictation back out, leaving the user's own draft as it was.
    func remove(_ dictated: Dictated, from full: String, in field: AXUIElement) async -> Bool {
        func restored() async -> Bool {
            for _ in 0..<10 {
                if let v = field.value, Snapshot.same(v, draft) { return true }
                try? await Task.sleep(for: .milliseconds(100))
            }
            return false
        }
        guard field.value == full else { return false }
        // Deleting only the dictated range keeps mentions and formatting in a rich draft.
        if !draft.isEmpty {
            var range = CFRange(location: dictated.range.location, length: dictated.range.length)
            if let v = AXValueCreate(.cfRange, &range),
               AXUIElementSetAttributeValue(field, "AXSelectedTextRange" as CFString, v) == .success {
                try? await Task.sleep(for: .milliseconds(80))
                if field.read("AXSelectedText") as? String == (full as NSString).substring(with: dictated.range) {
                    AXUIElementSetAttributeValue(field, "AXSelectedText" as CFString, "" as CFString)
                    if await restored() { return true }
                }
            }
        }
        guard field.writable("AXValue"), field.value == full else { return false }
        AXUIElementSetAttributeValue(field, "AXValue" as CFString, draft as CFString)
        return await restored()
    }
}

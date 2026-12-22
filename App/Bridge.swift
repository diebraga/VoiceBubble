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
        AXUIElementCreateApplication(app.processIdentifier).element("AXFocusedUIElement")
    }
    init?(_ app: NSRunningApplication) {
        guard let field = Self.focus(app), let original = field.snapshot,
              field.writable("AXSelectedText") else { return nil }
        self.app = app
        self.field = field
        self.original = original
    }
    func insert(_ text: String) -> String? {
        guard app.isActive, !app.isTerminated, let current = Self.focus(app),
              CFEqual(current, field), current.snapshot == original,
              let expected = original.replacing(with: text),
              AXUIElementSetAttributeValue(current, "AXSelectedText" as CFString, text as CFString) == .success
        else { return nil }
        return expected
    }
}

// Search near a unique dictation button, never click by coordinates or press Return.
struct Composer {
    let window: AXUIElement
    let field: AXUIElement
    let container: AXUIElement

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
    static func button(_ command: Command, in nodes: [AXUIElement]) -> AXUIElement? {
        let matches = nodes.filter { n in
            guard n.read("AXRole") as? String == "AXButton", n.read("AXEnabled") as? Bool == true else { return false }
            let labels = ["AXTitle","AXDescription","AXHelp"].compactMap { n.read($0) as? String }
            return labels.contains { Command($0) == command } &&
                !labels.contains { $0.lowercased().contains("send") }
        }
        return matches.count == 1 ? matches.first : nil
    }
    init?(_ app: NSRunningApplication) {
        guard let w = AXUIElementCreateApplication(app.processIdentifier).element("AXFocusedWindow"),
              let b = Self.button(.start, in: Self.nodes(w, limit: 750)) else { return nil }
        var parent = b
        for _ in 0..<8 {
            guard let p = parent.element("AXParent") else { break }
            parent = p
            let nodes = Self.nodes(p, limit: 100)
            guard nodes.count < 100 else { break }
            let fields = nodes.filter { $0.field }
            if fields.count == 1, let f = fields.first, f.value == "" {
                window = w; field = f; container = p; return
            }
        }
        return nil
    }
    func active(_ app: NSRunningApplication) -> Bool {
        guard app.isActive, let w = AXUIElementCreateApplication(app.processIdentifier).element("AXFocusedWindow")
        else { return false }
        return CFEqual(w, window)
    }
    func control(_ c: Command) -> AXUIElement? {
        Self.button(c, in: Self.nodes(container, limit: 100))
    }
    func press(_ c: Command) -> Bool {
        guard let button = control(c), c != .start || field.value == "" else { return false }
        return AXUIElementPerformAction(button, "AXPress" as CFString) == .success
    }
    func clearIfUnchanged(_ text: String) {
        guard field.writable("AXValue"), field.value == text else { return }
        AXUIElementSetAttributeValue(field, "AXValue" as CFString, "" as CFString)
    }
}

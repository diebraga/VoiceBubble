import Cocoa
import ServiceManagement

// Grows and brightens slightly under the pointer. Reduce Motion keeps only the highlight.
class HoverButton: NSButton {
    private(set) var hovering = false
    var hoverScale: CGFloat { 1.08 }
    var onHover: (Bool) -> Void = { _ in }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited,.activeAlways,.inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hover(true) }
    override func mouseExited(with event: NSEvent) { hover(false) }
    func hover(_ on: Bool) {
        guard on != hovering else { return }
        hovering = on
        onHover(on)
        needsDisplay = true
        wantsLayer = true
        guard let layer else { return }
        let scale: CGFloat = on && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? hoverScale : 1
        // Scale around the center whatever anchor AppKit gave the layer.
        let a = CGPoint(x: bounds.width*(0.5-layer.anchorPoint.x), y: bounds.height*(0.5-layer.anchorPoint.y))
        let target = CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(a.x,a.y,0),scale,scale,1),-a.x,-a.y,0)
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = layer.presentation()?.transform ?? layer.transform
        animation.toValue = target
        animation.duration = 0.16
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.transform = target
        layer.add(animation, forKey: "hover")
    }
}

// Small round button beside the bubble.
final class SideButton: HoverButton {
    var symbol = ""
    var highlight = NSColor.systemRed
    override func draw(_ dirtyRect: NSRect) {
        let d = bounds.width
        let disk = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.5,dy: 1.5))
        (hovering ? highlight : NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.25, alpha: 1)).setFill()
        disk.fill()
        NSColor.white.withAlphaComponent(hovering ? 1 : 0.6).setStroke()
        disk.lineWidth = 1.2
        disk.stroke()
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: d*0.44,weight: .bold).applying(.init(paletteColors: [.white]))) else { return }
        image.draw(in: NSRect(x: (d-image.size.width)/2,y: (d-image.size.height)/2,width: image.size.width,height: image.size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

// One large, easy to hit choice in the engine panel.
final class EngineRow: HoverButton {
    let engine: Engine
    override var hoverScale: CGFloat { 1 }
    init(_ engine: Engine) {
        self.engine = engine
        super.init(frame: .zero)
        title = ""
        isBordered = false
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        let chosen = Engine.current == engine
        NSColor.white.withAlphaComponent(hovering && isEnabled ? 0.18 : chosen ? 0.1 : 0.03).setFill()
        NSBezierPath(roundedRect: bounds,xRadius: 9,yRadius: 9).fill()
        let text = NSAttributedString(string: isEnabled ? engine.name : engine.name + " (not installed)", attributes: [
            .font: NSFont.systemFont(ofSize: 15,weight: chosen ? .semibold : .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(isEnabled ? 1 : 0.4)])
        text.draw(at: NSPoint(x: 14,y: (bounds.height-text.size().height)/2))
        if chosen, let check = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 14,weight: .bold).applying(.init(paletteColors: [.systemMint]))) {
            check.draw(in: NSRect(x: bounds.width-14-check.size.width,y: (bounds.height-check.size.height)/2,width: check.size.width,height: check.size.height),
                       from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }
}

final class Bubble: HoverButton {
    var phase = Phase.idle
    var levels = Array(repeating: CGFloat(0), count: 5)
    var dragStart = NSPoint.zero
    var moved = false
    var locked: Bool { UserDefaults.standard.bool(forKey: "locked") }
    override func mouseDown(with event: NSEvent) {
        dragStart = event.locationInWindow
        moved = false
    }
    override func mouseDragged(with event: NSEvent) {
        guard !locked, let window else { return }
        let p = event.locationInWindow
        if !moved && hypot(p.x-dragStart.x,p.y-dragStart.y) < 10 { return }
        moved = true
        let mouse = NSEvent.mouseLocation
        let proposed = NSRect(origin: NSPoint(x: mouse.x-dragStart.x,y: mouse.y-dragStart.y),size: window.frame.size)
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) }
        window.setFrame(window.constrainFrameRect(proposed, to: screen), display: true)
    }
    override func mouseUp(with event: NSEvent) {
        if moved { window?.saveFrame(usingName: "Bubble"); return }
        if bounds.contains(convert(event.locationInWindow, from: nil)) { performClick(nil) }
    }
    override func draw(_ dirtyRect: NSRect) {
        let d = bounds.width
        let tint: NSColor
        let glyph: String
        switch phase {
        case .idle: tint = .white; glyph = "mic.fill"
        case .listening: tint = .systemMint; glyph = "stop.fill"
        case .starting: tint = .systemMint; glyph = "ellipsis"
        case .waiting: tint = .systemPurple; glyph = "hourglass"
        case .success: tint = .systemGreen; glyph = "checkmark"
        case .error: tint = .systemOrange; glyph = "exclamationmark"
        }
        let disk = NSBezierPath(ovalIn: bounds.insetBy(dx: 5,dy: 5))
        NSColor(calibratedRed: 0.025, green: 0.05, blue: 0.12, alpha: 0.96).setFill()
        disk.fill()
        tint.withAlphaComponent(phase == .idle && !hovering ? 0.35 : 1).setStroke()
        disk.lineWidth = 2
        disk.stroke()
        if phase == .listening && levels.contains(where: { $0 > 0 }) {
            tint.setFill()
            for i in 0..<5 {
                let h = d * (0.09 + 0.42 * levels[i])
                let r = NSRect(x: d * (0.47 + CGFloat(i-2) * 0.1), y: (d-h)/2, width: d*0.06, height: h)
                NSBezierPath(roundedRect: r,xRadius: d*0.03,yRadius: d*0.03).fill()
            }
        } else if let image = NSImage(systemSymbolName: glyph, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: d*0.34,weight: .semibold).applying(.init(paletteColors: [tint]))) {
            // NSButton uses flipped coordinates. Preserve the symbol's upright orientation.
            let rect = NSRect(x: (d-image.size.width)/2, y: (d-image.size.height)/2,
                              width: image.size.width, height: image.size.height)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                       respectFlipped: true, hints: nil)
        }
    }
}

@MainActor final class Controller: NSObject, NSApplicationDelegate {
    let session = Session()
    let button = Bubble()
    let panel = NSPanel(contentRect: NSRect(x: 60,y: 120,width: 80,height: 80),
                        styleMask: [.nonactivatingPanel,.borderless], backing: .buffered, defer: false)
    let settings = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
    let prefs = UserDefaults.standard
    var timer: Timer?
    var notice: NSPopover?
    private let badge = NSPanel(contentRect: NSRect(x:0,y:0,width:82,height:26),
                                styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
    // None of these take the keyboard focus from the app being dictated into.
    private static func floating(_ view: NSView) -> NSPanel {
        let p = NSPanel(contentRect: view.frame, styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        p.contentView = view
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hidesOnDeactivate = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        return p
    }
    private let cancelButton = SideButton()
    private let toolButton = SideButton()
    private lazy var cancelPanel = Self.floating(cancelButton)
    private lazy var toolPanel = Self.floating(toolButton)
    private lazy var enginePanel = Self.floating(engineView())
    private var toolHide: Task<Void, Never>?
    private var outsideClick: Any?

    private func setUp(_ b: SideButton, _ symbol: String, _ highlight: NSColor, _ label: String, _ action: Selector) {
        b.symbol = symbol
        b.highlight = highlight
        b.title = ""
        b.isBordered = false
        b.target = self
        b.action = action
        b.toolTip = label
        b.setAccessibilityLabel(label)
    }
    private func placeSides() {
        let size = max(20,panel.frame.width*0.3), f = panel.frame
        let area = (panel.screen ?? NSScreen.main)?.visibleFrame ?? f
        // X on the top right corner, tool on the right edge (left if there is no room).
        cancelPanel.setFrame(NSRect(x: min(area.maxX-size,f.maxX-size*0.72),
                                    y: min(area.maxY-size,f.maxY-size*0.72),width:size,height:size),display:true)
        let x = f.maxX-2+size > area.maxX ? f.minX+2-size : f.maxX-2
        toolPanel.setFrame(NSRect(x:x,y:f.midY-size/2,width:size,height:size),display:true)
    }
    private func attach(_ child: NSPanel, _ visible: Bool) {
        if visible {
            placeSides()
            if child.parent == nil { panel.addChildWindow(child, ordered:.above) }
            child.orderFrontRegardless()
        } else {
            if child.parent != nil { panel.removeChildWindow(child) }
            child.orderOut(nil)
            (child.contentView as? HoverButton)?.hover(false)
        }
    }
    @objc func cancelTap() { session.cancel() }

    private var busy: Bool { [.starting,.listening,.waiting].contains(session.phase) }
    private func hoverChanged() {
        toolHide?.cancel()
        if button.hovering || toolButton.hovering {
            if !busy && !toolPanel.isVisible { attach(toolPanel,true) }
            return
        }
        // Leave time to reach the tool without precise or fast movement.
        toolHide = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            guard let self, !self.enginePanel.isVisible else { return }
            self.attach(self.toolPanel,false)
        }
    }
    private func engineView() -> NSView {
        let rows = Engine.allCases.count
        let view = NSView(frame: NSRect(x:0,y:0,width:220,height:CGFloat(38 + rows*48)))
        view.wantsLayer = true
        view.layer?.cornerRadius = 14
        view.layer?.backgroundColor = NSColor(calibratedRed: 0.06, green: 0.08, blue: 0.15, alpha: 0.98).cgColor
        view.layer?.borderWidth = 1
        view.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
        let title = NSTextField(labelWithString: "Dictate with")
        title.font = .systemFont(ofSize: 12, weight: .medium)
        title.textColor = NSColor.white.withAlphaComponent(0.65)
        title.frame = NSRect(x:22,y:view.frame.height-26,width:180,height:16)
        view.addSubview(title)
        for (i,engine) in Engine.allCases.enumerated() {
            let row = EngineRow(engine)
            row.frame = NSRect(x:8,y:CGFloat(8+(rows-1-i)*48),width:204,height:44)
            row.target = self
            row.action = #selector(pickEngine(_:))
            view.addSubview(row)
        }
        return view
    }
    @objc func toolTap() {
        if enginePanel.isVisible { closeEngines(); return }
        let f = panel.frame, size = enginePanel.frame.size
        let area = (panel.screen ?? NSScreen.main)?.visibleFrame ?? f
        for case let row as EngineRow in enginePanel.contentView?.subviews ?? [] {
            row.isEnabled = row.engine.installed
            row.setAccessibilityLabel(row.engine.name + (Engine.current == row.engine ? ", selected" : ""))
            row.needsDisplay = true
        }
        enginePanel.setFrameOrigin(NSPoint(x: max(area.minX,min(area.maxX-size.width,f.midX-size.width/2)),
                                           y: f.minY-size.height-6 < area.minY ? f.maxY+6 : f.minY-size.height-6))
        panel.addChildWindow(enginePanel, ordered:.above)
        enginePanel.orderFrontRegardless()
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown,.rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closeEngines() }
        }
    }
    private func closeEngines() {
        if let outsideClick { NSEvent.removeMonitor(outsideClick) }
        outsideClick = nil
        attach(enginePanel,false)
        for case let row as EngineRow in enginePanel.contentView?.subviews ?? [] { row.hover(false) }
        hoverChanged()
    }
    @objc func pickEngine(_ row: EngineRow) {
        Engine.current = row.engine
        closeEngines()
        menu()
    }
    private func waitingBadge(_ visible: Bool) {
        guard visible else {
            if badge.parent != nil { panel.removeChildWindow(badge) }
            badge.orderOut(nil)
            return
        }
        let label = NSTextField(labelWithString:"Waiting")
        label.font = .systemFont(ofSize:13, weight:.semibold)
        label.textColor = .white
        label.alignment = .center
        label.frame = NSRect(x:0,y:5,width:82,height:17)
        let base = NSView(frame:badge.frame)
        base.wantsLayer = true
        base.layer?.cornerRadius = 13
        base.layer?.backgroundColor = NSColor(calibratedRed:0.22,green:0.11,blue:0.39,alpha:0.96).cgColor
        base.addSubview(label)
        badge.contentView = base
        badge.isOpaque = false
        badge.backgroundColor = .clear
        badge.ignoresMouseEvents = true
        badge.hidesOnDeactivate = false
        badge.level = panel.level
        let screen = panel.screen?.visibleFrame ?? panel.frame
        let x = max(screen.minX,min(screen.maxX-82,panel.frame.midX-41))
        // Below the bubble, or above it (clear of the X) at the bottom of the screen.
        let y = panel.frame.minY-30 < screen.minY ? panel.frame.maxY+12 : panel.frame.minY-30
        badge.setFrameOrigin(NSPoint(x:x,y:y))
        panel.addChildWindow(badge, ordered:.above)
        badge.orderFrontRegardless()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        resize()
        panel.orderFrontRegardless()
        return true
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        session.remember(NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector:#selector(activated(_:)), name:NSWorkspace.didActivateApplicationNotification, object:nil)
        let mainMenu = NSMenu()
        let appMenu = NSMenu(title: "VoiceBubble")
        let root = NSMenuItem()
        mainMenu.addItem(root)
        root.submenu = appMenu
        appMenu.addItem(withTitle: "Quit VoiceBubble", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        mainMenu.addItem(settings)
        NSApp.mainMenu = mainMenu
        prefs.register(defaults: ["size":56,"meter":true])
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        button.title = ""
        button.isBordered = false
        button.target = self
        button.action = #selector(tap)
        panel.contentView = button
        setUp(cancelButton,"xmark",.systemRed,"Cancel dictation",#selector(cancelTap))
        setUp(toolButton,"wrench.adjustable.fill",.systemBlue,"Choose the dictation app",#selector(toolTap))
        button.onHover = { [weak self] _ in self?.hoverChanged() }
        toolButton.onHover = { [weak self] _ in self?.hoverChanged() }
        _ = panel.setFrameUsingName("Bubble")
        resize()
        panel.orderFrontRegardless()
        session.display = { [weak self] phase, message in self?.render(phase,message) }
        render(.idle,"Start dictation")
    }
    @objc func activated(_ note:Notification) {
        session.remember(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
    }
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? { button.menu }
    func resize() {
        let size = CGFloat(max(48,min(120,prefs.integer(forKey:"size"))))
        panel.setContentSize(NSSize(width:size,height:size))
        var frame = panel.frame
        if let s = panel.screen ?? NSScreen.main {
            let area = s.visibleFrame
            frame.origin.x = max(area.minX,min(frame.minX,area.maxX-size))
            frame.origin.y = max(area.minY,min(frame.minY,area.maxY-size))
            panel.setFrame(frame,display:true)
        }
        placeSides()
    }
    @objc func tap() { session.click() }
    func render(_ phase: Phase, _ message: String) {
        notice?.close()
        waitingBadge(phase == .waiting)
        attach(cancelPanel,phase == .listening || phase == .waiting)
        if busy {
            if enginePanel.isVisible { closeEngines() }
            attach(toolPanel,false)
        }
        timer?.invalidate()
        button.phase = phase
        button.setAccessibilityLabel(message)
        button.toolTip = message
        button.levels = Array(repeating:0,count:5)
        button.needsDisplay = true
        if phase == .listening && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && prefs.bool(forKey:"meter") {
            timer = Timer.scheduledTimer(timeInterval:0.055,target:self,selector:#selector(tick),userInfo:nil,repeats:true)
        }
        if phase == .error || message.contains("A copy stayed") {
            let pop = NSPopover()
            let vc = NSViewController()
            let label = NSTextField(wrappingLabelWithString:message)
            label.frame = NSRect(x:12,y:8,width:225,height:60)
            vc.view = NSView(frame:NSRect(x:0,y:0,width:249,height:76))
            vc.view.addSubview(label)
            pop.contentViewController = vc
            pop.behavior = .transient
            pop.show(relativeTo:button.bounds,of:button,preferredEdge:.maxY)
            notice = pop
        }
        if prefs.bool(forKey:"sounds") && [.listening,.success,.error].contains(phase) { NSSound.beep() }
        menu()
    }
    @objc func tick() {
        button.levels.removeFirst()
        button.levels.append(max(0.001,CGFloat(session.meter.volume)))
        button.needsDisplay = true
    }
    func menu() {
        let m = NSMenu()
        let permission = AXIsProcessTrusted() ? "Accessibility: enabled" : "Accessibility: required"
        m.addItem(withTitle: permission, action: nil, keyEquivalent: "")
        m.addItem(.separator())
        func add(_ title:String,_ key:String,_ checked:Bool = false) {
            let item = m.addItem(withTitle:title,action:#selector(option(_:)),keyEquivalent:"")
            item.target = self; item.representedObject = key
            item.state = checked ? .on : .off
        }
        if [.listening,.starting,.waiting].contains(session.phase) { add("Cancel transfer","cancel") }
        for engine in Engine.allCases where engine.installed && !busy {
            add("Dictate with \(engine.name)","engine-\(engine.rawValue)",Engine.current == engine)
        }
        m.addItem(.separator())
        for size in [48,56,64,80,96,120] { add("\(size) pt",String(size),size == prefs.integer(forKey:"size")) }
        m.addItem(.separator())
        for (title,key) in [("Lock position","locked"),("Voice animation","meter"),("Sound cues","sounds")] {
            add(title,key,prefs.bool(forKey:key))
        }
        if prefs.bool(forKey:"meter") {
            for n in [0,5,10,20] {
                add(n == 0 ? "Manual stop" : "Stop after \(n)s of silence", "quiet-\(n)",prefs.integer(forKey:"silence") == n)
            }
        }
        add("Launch at login","login",SMAppService.mainApp.status == .enabled)
        add("Reset position","reset")
        add("Quit VoiceBubble","quit")
        settings.submenu = m.copy() as? NSMenu
        button.menu = m
    }
    @objc func option(_ item:NSMenuItem) {
        guard let key = item.representedObject as? String else { return }
        if key.hasPrefix("quiet-"), let n = Int(key.dropFirst(6)) {
            prefs.set(n,forKey:"silence")
            menu()
            return
        }
        if key.hasPrefix("engine-"), let engine = Engine(rawValue: String(key.dropFirst(7))) {
            Engine.current = engine
            menu()
            return
        }
        switch key {
        case "cancel": session.cancel()
        case "quit": NSApp.terminate(nil)
        case "reset": panel.center(); panel.saveFrame(usingName:"Bubble")
        case "login":
            do {
                if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
                else { try SMAppService.mainApp.register() }
            } catch { SMAppService.openSystemSettingsLoginItems() }
        default:
            if let size = Int(key) { prefs.set(size,forKey:"size"); resize() }
            else {
                prefs.set(!prefs.bool(forKey:key),forKey:key)
                if key == "meter" && !prefs.bool(forKey:key) { session.meter.stop(); timer?.invalidate(); button.levels = Array(repeating:0,count:5); button.needsDisplay = true }
            }
        }
        menu()
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let controller = Controller()
    app.delegate = controller
    withExtendedLifetime(controller) { app.run() }
}

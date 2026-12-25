import AppKit

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }

}

private final class Surface: NSView {
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            NSColor.windowBackgroundColor.setFill()
            NSBezierPath(roundedRect:bounds,xRadius:29,yRadius:29).fill()
        }
        for y in [92,201] {
            NSColor.labelColor.withAlphaComponent(0.055).setFill()
            NSBezierPath(roundedRect:NSRect(x:18,y:y,width:318,height:95),xRadius:18,yRadius:18).fill()
            NSColor.separatorColor.setFill()
            NSRect(x:66,y:CGFloat(y)+47,width:256,height:0.5).fill()
        }
    }
}

final class Controls: NSGlassEffectView {
    private weak var model: Controller?
    private let surface = Surface()
    private var switches = [NSSwitch]()
    private var status = NSTextField()
    private var pauseSymbol = NSImageView()
    private var dot = NSTextField()
    private var hint = NSTextField()
    private var version = NSTextField()
    private let quit = NSButton(title:"Quit LockMute",target:NSApp,action:#selector(NSApplication.terminate(_:)))

    private func label(_ title:String,_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ size:CGFloat,
                       _ weight:NSFont.Weight = .medium,_ height:CGFloat = 22) -> NSTextField {
        let text = NSTextField(labelWithString:title)
        text.font = .systemFont(ofSize:size,weight:weight)
        text.frame = NSRect(x:x,y:y,width:width,height:height)
        surface.addSubview(text)
        return text
    }

    init(_ owner:Controller) {
        super.init(frame:NSRect(x:0,y:0,width:354,height:396))
        model = owner
        style = .regular
        cornerRadius = 29
        surface.frame = bounds
        surface.autoresizingMask = [.width,.height]
        contentView = surface
        let icon = NSImageView(image:NSApp.applicationIconImage)
        icon.frame = NSRect(x:18,y:18,width:60,height:60)
        icon.imageScaling = .scaleProportionallyUpOrDown
        surface.addSubview(icon)
        _ = label("LockMute",88,24,180,22,.semibold,30)
        dot = label("●",88,55,12,9)
        status = label("",101,53,185,12)
        status.textColor = .secondaryLabelColor
        let close = NSButton(image:NSImage(systemSymbolName:"xmark",accessibilityDescription:"Close panel")!,target:self,action:#selector(dismiss))
        close.bezelStyle = .circular
        close.frame = NSRect(x:303,y:32,width:32,height:32)
        close.toolTip = "Close panel (Esc)"
        surface.addSubview(close)
        let options = [
            ("Pause protection","pause.circle","Skip automatic muting until resumed."),
            ("Launch at login","power","Start automatically when you sign in."),
            ("Show in Dock","dock.rectangle","Show the app in the Dock and app switcher."),
            ("Show in menu bar","menubar.rectangle","Open this panel from the menu bar.")
        ]
        for (i,option) in options.enumerated() {
            let y = CGFloat(118 + (i/2)*109 + (i%2)*43)
            let symbol = NSImageView()
            symbol.image = NSImage(systemSymbolName:option.1,accessibilityDescription:nil)
            symbol.symbolConfiguration = .init(pointSize:16,weight:.medium)
            symbol.frame = NSRect(x:32,y:y-11,width:22,height:22)
            surface.addSubview(symbol)
            if i == 0 { pauseSymbol = symbol }
            _ = label(option.0,66,y-9,190,14)
            let toggle = NSSwitch()
            toggle.tag = i
            toggle.target = self
            toggle.action = #selector(change(_:))
            toggle.setAccessibilityLabel(option.0)
            toggle.toolTip = option.2
            toggle.sizeToFit()
            toggle.setFrameOrigin(NSPoint(x:322-toggle.frame.width,y:y-toggle.frame.height/2))
            surface.addSubview(toggle)
            switches.append(toggle)
        }
        hint = label("",24,310,306,12,.regular,0)
        hint.maximumNumberOfLines = 0
        hint.cell?.wraps = true
        hint.lineBreakMode = .byWordWrapping
        hint.textColor = .secondaryLabelColor
        version = label(owner.version,24,0,162,11)
        version.textColor = .secondaryLabelColor
        quit.bezelStyle = .push
        quit.keyEquivalent = "q"
        quit.keyEquivalentModifierMask = .command
        surface.addSubview(quit)
        refresh()
    }

    required init?(coder:NSCoder) { nil }

    func refresh() {
        guard let m = model else { return }
        for (toggle,value) in zip(switches,[m.paused,m.login,m.dock,m.bar]) {
            toggle.state = value ? .on : .off
        }
        status.stringValue = m.statusText
        dot.textColor = m.paused ? .systemOrange : .systemGreen
        pauseSymbol.image = NSImage(systemSymbolName:m.paused ? "play.circle":"pause.circle",accessibilityDescription:nil)
        pauseSymbol.contentTintColor = m.paused ? .systemOrange : .labelColor
        var lines = [String]()
        if !m.dock && !m.bar { lines.append("Reopen from Spotlight or Finder to show this panel.") }
        if !m.notice.isEmpty { lines.append(m.notice) }
        hint.stringValue = lines.joined(separator:"\n")
        let h = lines.isEmpty ? 0 : ceil(hint.cell!.cellSize(forBounds:NSRect(x:0,y:0,width:306,height:300)).height)
        hint.frame.size.height = h
        let y = 309 + h + (h > 0 ? 12 : 0)
        version.frame.origin.y = y+9
        quit.frame = NSRect(x:213,y:y-1,width:125,height:34)
        frame.size.height = y+48
    }
    @objc private func dismiss() { window?.orderOut(nil) }
    @objc private func change(_ sender:NSSwitch) {
        let value = sender.state == .on
        switch sender.tag {
        case 0: model?.setPause(value)
        case 1: model?.setLogin(value)
        case 2: model?.setDock(value)
        default: model?.setBar(value)
        }
        refresh()
    }
}

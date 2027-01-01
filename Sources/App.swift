import SwiftUI

@main
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = Monitor()
    private let cleaner = Cleaner()
    private var status: NSStatusItem!
    private var window: NSWindow?
    private var panel: NSPanel?
    private var pending: DispatchWorkItem?
    private var dwell: CALayer?
    private var tracking: Timer?
    private var outsideSince: Date?
    private var atLogin = false
    private var mode = DashboardMode.closed
    private var localDismissal: Any?
    private var globalDismissal: Any?

    static func main() {
        let app = NSApplication.shared
        migratePreferences()
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationWillFinishLaunching(_ notification: Notification) {
        atLogin = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = model.look.appearance
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle:"Settings…",action:#selector(settings),keyEquivalent:",").target = self
        appMenu.addItem(withTitle:"Close Window",action:#selector(closeWindow),keyEquivalent:"w").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"Quit SysEye",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = appMenu
        let edit = NSMenu(title:"Edit")
        for (name,action,key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle:name,action:NSSelectorFromString(action),keyEquivalent:key)
        }
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = edit
        NSApp.mainMenu = menu
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        if let button = status.button {
            button.target = self
            button.action = #selector(click)
            button.sendAction(on:[.leftMouseUp,.rightMouseUp])
            button.addTrackingArea(NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect],owner:self,userInfo:nil))
            button.setAccessibilityLabel("SysEye")
            button.setAccessibilityHelp("Click for the dashboard. Double-click for Performance. Right-click for more options.")
        }
        model.open = { [weak self] page in self?.show(page) }
        model.refreshMenu = { [weak self] in self?.updateMenu() }
        model.preview = { [weak self] in self?.showPreview(.clicked) }
        model.resizePreview = { [weak self] in
            DispatchQueue.main.async { self?.position(animated:true) }
        }
        updateMenu()
        model.start()
        if !atLogin { show(.performance) }
        model.checkLogin()
        if !UserDefaults.standard.bool(forKey:"loginConfigured") {
            if !model.login { model.setLogin(true) }
            UserDefaults.standard.set(true,forKey:"loginConfigured")
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show(.performance)
        return true
    }
    private func updateMenu() {
        guard let button = status.button else { return }
        let sample = model.background.last ?? Sample()
        let metrics = Metric.primary.prefix(3).filter { model.menu.contains($0.rawValue) }
        if metrics.isEmpty {
            button.attributedTitle = NSAttributedString()
            button.image = NSImage(systemSymbolName:"eye",accessibilityDescription:"SysEye")
        } else {
            button.image = nil
            let title = NSMutableAttributedString()
            for metric in metrics {
                if title.length > 0 { title.append(NSAttributedString(string:"  ")) }
                title.append(NSAttributedString(string:metric.short + " ",attributes:[.font:NSFont.systemFont(ofSize:10,weight:.medium)]))
                let v = sample.value(metric)
                let info = percent(v)
                let pad = (v ?? 0).rounded() < 10 && v != nil ? "\u{2007}" : ""
                title.append(NSAttributedString(string:pad + info,attributes:[.font:NSFont.monospacedDigitSystemFont(ofSize:12,weight:.semibold)]))
            }
            if !button.attributedTitle.isEqual(to:title) { button.attributedTitle = title }
        }
    }
    @objc private func settings() { show(.settings) }
    @objc private func closeWindow() { window?.close() }
    @objc private func click() {
        if NSApp.currentEvent?.type == .rightMouseUp, let button = status.button {
            hidePreview()
            let menu = NSMenu()
            menu.addItem(withTitle:"Open Task Manager",action:#selector(manager),keyEquivalent:"").target = self
            menu.addItem(withTitle:"Processes",action:#selector(processList),keyEquivalent:"").target = self
            menu.addItem(withTitle:"Settings…",action:#selector(settings),keyEquivalent:",").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle:"Quit SysEye",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
            menu.popUp(positioning:nil,at:NSPoint(x:0,y:button.bounds.height),in:button)
            return
        }
        let clicks = NSApp.currentEvent?.type == .leftMouseUp ? NSApp.currentEvent?.clickCount ?? 1 : 1
        switch statusAction(clicks:clicks,mode:mode) {
        case .openWindow: show(.performance)
        case .closeDashboard: hidePreview()
        case .openDashboard: showPreview(.clicked)
        }
    }
    @objc private func processList() { show(.processes) }
    @objc private func manager() { show(.performance) }
    @objc func mouseEntered(with event: NSEvent) {
        guard model.hoverEnabled, panel == nil else { return }
        cancelHover()
        if let button = status.button, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            button.wantsLayer = true
            let line = CAGradientLayer()
            line.colors = [NSColor.systemTeal.cgColor, NSColor.systemBlue.cgColor, NSColor.systemIndigo.cgColor]
            line.frame = CGRect(x:5,y:button.isFlipped ? button.bounds.height-3 : 1,
                                width:max(1,button.bounds.width-10),height:2)
            line.cornerRadius = 1
            button.layer?.addSublayer(line)
            let progress = CABasicAnimation(keyPath:"transform.scale.x")
            progress.fromValue = 0
            progress.toValue = 1
            progress.duration = 1
            line.add(progress,forKey:"dwell")
            dwell = line
        }
        model.sampleApps()
        let request = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.dwell?.removeFromSuperlayer()
            self.dwell = nil
            if self.model.hoverEnabled, self.mode == .closed,
               self.buttonRect.contains(NSEvent.mouseLocation) { self.showPreview(.hover) }
        }
        pending = request
        DispatchQueue.main.asyncAfter(deadline:.now()+1,execute:request)
    }
    private func cancelHover() {
        pending?.cancel()
        pending = nil
        dwell?.removeFromSuperlayer()
        dwell = nil
    }
    @objc func mouseExited(with event: NSEvent) { cancelHover() }
    private var buttonRect: NSRect {
        guard let button = status.button, let win = button.window else { return .zero }
        return win.convertToScreen(button.convert(button.bounds,to:nil))
    }
    private func position(animated: Bool) {
        guard let panel, let view = panel.contentView, let screen = status.button?.window?.screen else { return }
        view.layoutSubtreeIfNeeded()
        let size = view.intrinsicContentSize
        guard size.width > 0 && size.height > 0 else { return }
        let x = max(screen.frame.minX+8,min(buttonRect.midX-size.width/2,screen.frame.maxX-size.width-8))
        let frame = CGRect(x:x,y:buttonRect.minY-size.height-6,width:size.width,height:size.height)
        panel.setFrame(frame,display:true,animate:animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
    private func showPreview(_ requested:DashboardMode) {
        cancelHover()
        guard mode != requested else { return }
        mode = requested
        tracking?.invalidate()
        tracking = nil
        if !model.showingPreview { model.showingPreview = true }
        if panel == nil {
            let p = NSPanel(contentRect:NSRect(x:0,y:0,width:428,height:400),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .popUpMenu
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient,.ignoresCycle]
            let height = (status.button?.window?.screen?.visibleFrame.height ?? 750) - 16
            let hosting = NSHostingView(rootView:Preview(model:model,availableHeight:height).fixedSize())
            hosting.sizingOptions = [.intrinsicContentSize]
            p.contentView = hosting
            panel = p
        }
        position(animated:false)
        let fade = panel?.isVisible == false && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if fade { panel?.alphaValue = 0.3 }
        panel?.orderFrontRegardless()
        if fade {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                panel?.animator().alphaValue = 1
            }
        }
        DispatchQueue.main.async { [weak self] in self?.position(animated:false) }
        // A clicked dashboard stays open while the pointer moves elsewhere.
        if requested == .clicked {
            installDismissal()
            return
        }
        outsideSince = nil
        tracking = Timer.scheduledTimer(withTimeInterval:0.09,repeats:true) { [weak self] _ in
            guard let self, let panel = self.panel else { return }
            let mouse = NSEvent.mouseLocation
            if self.buttonRect.contains(mouse) || panel.frame.insetBy(dx:-3,dy:-8).contains(mouse) {
                self.outsideSince = nil
            } else if let date = self.outsideSince {
                if -date.timeIntervalSinceNow > 0.18 { self.hidePreview() }
            } else { self.outsideSince = Date() }
        }
    }
    private func installDismissal() {
        let buttons:NSEvent.EventTypeMask = [.leftMouseDown,.rightMouseDown,.otherMouseDown]
        globalDismissal = NSEvent.addGlobalMonitorForEvents(matching:buttons) { [weak self] _ in
            self?.hidePreview()
        }
        localDismissal = NSEvent.addLocalMonitorForEvents(matching:buttons.union(.keyDown)) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 { self.hidePreview(); return nil }
            } else if event.window !== self.panel && event.window !== self.status.button?.window &&
                        !self.buttonRect.contains(NSEvent.mouseLocation) {
                self.hidePreview()
            }
            return event
        }
    }
    private func hidePreview() {
        cancelHover()
        tracking?.invalidate()
        tracking = nil
        if let token = localDismissal { NSEvent.removeMonitor(token); localDismissal = nil }
        if let token = globalDismissal { NSEvent.removeMonitor(token); globalDismissal = nil }
        mode = .closed
        panel?.orderOut(nil)
        panel = nil
        model.showingPreview = false
    }
    private func show(_ page: Page) {
        hidePreview()
        model.page = page
        model.visible = true
        if window == nil {
            let win = NSWindow(contentRect:NSRect(x:0,y:0,width:1110,height:720),
                               styleMask:[.titled,.closable,.resizable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
            win.isReleasedWhenClosed = false
            win.title = "SysEye"
            win.titlebarAppearsTransparent = true
            win.titleVisibility = .hidden
            win.isOpaque = false
            win.backgroundColor = .clear
            win.isMovableByWindowBackground = true
            win.contentView = NSHostingView(rootView:Manager(model:model,cleaner:cleaner))
            win.setContentSize(NSSize(width:1110,height:720))
            win.center()
            win.setFrameAutosaveName("SysEyeManager")
            win.delegate = self
            window = win
        }
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func windowWillClose(_ notification: Notification) {
        model.visible = false
        // Release the table and app icons when only the menu bar is needed.
        DispatchQueue.main.async { [weak self] in
            guard let self, let win = self.window, !win.isVisible else { return }
            // Keep the graph window warm for instant reopen without retaining a table.
            self.model.page = .performance
            Applications.shared.clear()
        }
    }
    func windowDidMiniaturize(_ notification: Notification) { model.visible = false }
    func windowDidDeminiaturize(_ notification: Notification) { model.visible = true }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

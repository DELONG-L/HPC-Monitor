import AppKit
import ServiceManagement
import SwiftUI

enum Look: String, CaseIterable {
    case system, dark, light
    func title(_ lang:AppLanguage) -> String {
        switch self {
        case .system: return lang("跟随系统", "Follow System")
        case .dark: return lang("深色", "Dark")
        case .light: return lang("浅色", "Light")
        }
    }
    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .dark: return NSAppearance(named: .darkAqua)
        case .light: return NSAppearance(named: .aqua)
        }
    }
}

struct Face: View {
    @ObservedObject var state: LiveState
    let menu: () -> Void
    let details: (GPUNode) -> Void
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        NeonView(snapshot: state.snapshot, onMenu: menu, onNode: details)
            .environment(\.colorScheme, state.look == .system ? scheme : (state.look == .dark ? .dark : .light))
    }
}

final class MonitorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var showOptions: (() -> Void)?
    override func sendEvent(_ event: NSEvent) {
        if event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) {
            showOptions?()
            return
        }
        if event.type == .keyDown && event.modifierFlags.contains(.command) {
            switch event.charactersIgnoringModifiers {
            case "q": NSApp.terminate(nil); return
            case "w": orderOut(nil); return
            default: break
            }
        }
        super.sendEvent(event)
    }
}

final class HostingFace: NSHostingView<Face> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }
}

@MainActor final class MonitorApp: NSObject, NSApplicationDelegate {
    let state: LiveState
    var lang: AppLanguage { state.language }
    init(defaults: UserDefaults = .standard) {
        state = LiveState(defaults: defaults)
        super.init()
    }
    var panel: MonitorPanel!
    var status: NSStatusItem!
    static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    private let positionName = "HPCMonitorDesktop"
    private var loginFailure: String?
    private let login = SMAppService.mainApp

    func applicationDidFinishLaunching(_ notification: Notification) {
        let frame = NSRect(origin:.zero, size:NeonView.canvas)
        panel = MonitorPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "HPC Monitor"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovableByWindowBackground = true
        // Even an explicit orderFront stays below normal app windows.
        panel.level = Self.desktopLevel
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.isRestorable = false
        panel.showOptions = { [weak self] in self?.wakeOptions() }

        // Mask only the backdrop, leaving the SwiftUI foreground to draw
        // the actual window silhouette once. Keep blur inside the rim.
        let root = NSView(frame:frame)
        let glass = NSVisualEffectView(frame:frame)
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        let mask = NSImage(size:frame.size)
        for scale: CGFloat in [1,2] {
            let shape = NeonView.outline.inset(by: 0.5).fill(.white)
                .frame(width:frame.width, height:frame.height)
            let renderer = ImageRenderer(content:shape)
            renderer.scale = scale
            if let image = renderer.cgImage {
                let rep = NSBitmapImageRep(cgImage:image)
                rep.size = frame.size
                mask.addRepresentation(rep)
            }
        }
        if !mask.representations.isEmpty {
            glass.maskImage = mask
            root.addSubview(glass)
        }

        let face = HostingFace(rootView:Face(state:state, menu: { [weak self] in self?.popMenu() },
                                       details: { [weak self] node in self?.details(node) }))
        face.sizingOptions = []
        face.frame = frame
        face.autoresizingMask = [.width,.height]
        root.addSubview(face)
        panel.contentView = root
        if !panel.setFrameUsingName(positionName) || !onScreen { moveHome() }
        panel.setFrameAutosaveName(positionName)
        NotificationCenter.default.addObserver(self,selector:#selector(displayChanged),
            name:NSApplication.didChangeScreenParametersNotification, object:nil)
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = ClusterMark.menuIcon()
        status.button?.toolTip = "HPC Monitor"
        status.button?.target = self
        status.button?.action = #selector(statusClick)
        status.button?.sendAction(on:[.leftMouseUp, .rightMouseUp])
        showPanel()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self,selector:#selector(sleepNow),name:NSWorkspace.willSleepNotification,object:nil)
        center.addObserver(self,selector:#selector(wakeNow),name:NSWorkspace.didWakeNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(systemLanguageChanged),
            name:NSLocale.currentLocaleDidChangeNotification,object:nil)
        state.start()
    }
    @objc func systemLanguageChanged() { state.updateLanguage() }
    @objc func chooseLanguage(_ item:NSMenuItem) {
        guard let choice = item.representedObject as? LanguageChoice else {return}
        state.selectLanguage(choice)
    }
    @objc func sleepNow() { state.suspend() }
    @objc func wakeNow() { state.wake() }
    @objc func accessGuide() {
        if let url = URL(string:"https://github.com/DELONG-L/HPC-Access/blob/main/hpc-access/references/connection.md") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc func readNow() { state.refresh(manual:true) }
    @objc func selectLoginNode(_ item:NSMenuItem) {
        guard !state.cetus.polling, (0...2).contains(item.tag), item.tag != state.loginNode else {return}
        state.loginNode = item.tag
        state.refresh(manual:true, only:.cetus)
    }
    @objc func interval(_ item: NSMenuItem) {
        state.period = Double(item.tag)
        if item.tag != 0 { state.refresh() } else {state.next = .distantFuture}
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }
    private var onScreen: Bool {
        NSScreen.screens.contains { $0.visibleFrame.contains(panel.frame) }
    }
    @objc func displayChanged() {
        if !NSScreen.screens.isEmpty && !onScreen { moveHome() }
    }
    private func moveHome() {
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let rect = screen.visibleFrame
            panel.setFrameTopLeftPoint(NSPoint(x:rect.maxX - NeonView.canvas.width - 28,y:rect.maxY - 26))
        } else { panel.center() }
    }
    @objc func home() {
        moveHome()
        showPanel()
    }
    @objc func showPanel() {
        displayChanged()
        panel.orderFrontRegardless()
    }
    @objc func hidePanel() { panel.orderOut(nil) }
    private func setLogin(_ enabled:Bool) {
        loginFailure = nil
        do {
            if enabled { try login.register() }
            else { try login.unregister() }
        } catch {
            if login.status != (enabled ? .enabled : .notRegistered) {
                loginFailure = error.localizedDescription
            }
        }
    }
    @objc func toggleLogin() {
        if login.status == .requiresApproval { loginSettings(); return }
        setLogin(login.status != .enabled)
        if login.status == .requiresApproval { loginSettings(); return }
        if let error = loginFailure {
            let alert = NSAlert()
            alert.messageText = lang("无法更改登录启动设置", "Could not change launch at login")
            alert.informativeText = error
            alert.addButton(withTitle:lang("查看登录项", "View Login Items"))
            alert.addButton(withTitle:lang("关闭", "Close"))
            if alert.runModal() == .alertFirstButtonReturn { loginSettings() }
        }
    }
    @objc func loginSettings() { SMAppService.openSystemSettingsLoginItems() }
    @objc func choose(_ item:NSMenuItem) {
        guard let mode = item.representedObject as? Look else {return}
        state.look = mode
        panel.appearance = state.look.appearance
        showPanel()
    }
    @objc func quitApp() { NSApp.terminate(nil) }
    @objc func statusClick() {
        guard let button = status.button else {return}
        let choices = options(fromStatus:true)
        choices.popUp(positioning:nil, at:NSPoint(x:0,y:button.bounds.maxY + 3),in:button)
    }
    func popMenu() {
        let origin = panel.convertPoint(toScreen: NSPoint(x:panel.frame.width-60, y:8))
        presentOptions(at:origin)
    }
    @objc func wakeOptions() {
        presentOptions(at: NSEvent.mouseLocation)
    }
    func presentOptions(at location:NSPoint) {
        DispatchQueue.main.async { [weak self] in
            guard let self else {return}
            self.options().popUp(positioning:nil,at:location,in:nil)
        }
    }
    func add(_ title:String, to menu:NSMenu, _ selector:Selector, checked:Bool = false, key:String = "") {
        let item = menu.addItem(withTitle:title, action:selector, keyEquivalent:key)
        item.target = self
        item.representedObject = title
        item.state = checked ? .on : .off
    }
    func options(fromStatus:Bool=false) -> NSMenu {
        state.updateLanguage()
        let menu = NSMenu(title:"HPC Monitor")
        if fromStatus && !panel.isVisible {
            add(lang("显示桌面面板", "Show Desktop Panel"),to:menu,#selector(showPanel))
            menu.addItem(.separator())
        }
        let needsSetup = state.hpc.needsSetup || state.cetus.needsSetup
        if state.hpc.error == state.cetus.error, state.hpc.needsSetup, let reason = state.hpc.reason(lang) {
            menu.addItem(.sectionHeader(title:reason))
        } else {
            for feed in [state.hpc,state.cetus] {
                menu.addItem(.sectionHeader(title:feed.description(lang)))
            }
        }
        if needsSetup {
            add(lang("查看配置指南…", "Open Setup Guide…"),to:menu,#selector(accessGuide))
        }
        if !state.hpc.polling || !state.cetus.polling {
            add(needsSetup ? lang("重新检测", "Check Again") : lang("立即刷新", "Refresh Now"),to:menu,#selector(readNow),key:"r")
        }
        let schedule = NSMenu()
        for seconds in [60,120,300,0] {
            let label = seconds == 0 ? lang("暂停自动刷新", "Pause Auto-Refresh") : lang.interval(seconds)
            add(label,to:schedule,#selector(interval(_:)),checked:state.period == Double(seconds))
            schedule.items.last!.tag = seconds
        }
        let cadence = state.period == 0 ? lang("已暂停", "Paused") : lang.interval(Int(state.period))
        let timing = menu.addItem(withTitle:lang("自动刷新 · \(cadence)", "Auto-Refresh · \(cadence)"),action:nil,keyEquivalent:"")
        timing.submenu = schedule
        let nodes = NSMenu()
        nodes.autoenablesItems = false
        let labels = [lang("自动", "Automatic"), "Login01", "Login02"]
        for (index,label) in labels.enumerated() {
            add(label,to:nodes,#selector(selectLoginNode(_:)),checked:state.loginNode == index)
            nodes.items.last!.tag = index
            nodes.items.last!.isEnabled = !state.cetus.polling
        }
        menu.addItem(withTitle:lang("CETUS 登录节点", "CETUS Login Node"),action:nil,keyEquivalent:"").submenu = nodes
        menu.addItem(.separator())
        let languages = NSMenu()
        for choice in LanguageChoice.allCases {
            add(choice.title(lang),to:languages,#selector(chooseLanguage(_:)),checked:state.choice == choice)
            languages.items.last?.representedObject = choice
        }
        menu.addItem(withTitle:lang("语言 / Language", "Language / 语言"),action:nil,keyEquivalent:"").submenu = languages
        menu.addItem(.sectionHeader(title:lang("外观", "Appearance")))
        for mode in Look.allCases {
            add(mode.title(lang),to:menu,#selector(choose(_:)),checked:mode == state.look)
            menu.items.last?.representedObject = mode
        }
        menu.addItem(.separator())
        let needsApproval = login.status == .requiresApproval
        add(needsApproval ? lang("登录时启动（需系统允许）…", "Launch at Login (Approval Required)…") : lang("登录时启动", "Launch at Login"),
            to:menu,#selector(toggleLogin),checked:login.status == .enabled)
        if !needsApproval && loginFailure != nil {
            add(lang("查看系统登录项…", "Open Login Items…"),to:menu,#selector(loginSettings))
        }
        add(lang("移回右上角", "Move to Top Right"),to:menu,#selector(home))
        if panel.isVisible {add(lang("隐藏面板", "Hide Panel"),to:menu,#selector(hidePanel),key:"w")}
        add(lang("退出 HPC Monitor", "Quit HPC Monitor"),to:menu,#selector(quitApp),key:"q")
        return menu
    }

    func nodeMenu(_ node:GPUNode) -> NSMenu {
        let snap = state.snapshot
        let node = ([snap.hpc]+snap.cetus).first(where: {$0.id == node.id}) ?? node
        let palette = Palette(isDark: panel.effectiveAppearance.bestMatch(from:[.darkAqua, .aqua]) == .darkAqua)
        let menu = NSMenu(title:node.name)
        menu.autoenablesItems = false
        let age = snap.age(of:node)
        menu.addItem(.sectionHeader(title:node.name))
        func info(_ title:String, _ symbol:String, _ tint:NSColor) {
            let item = NSMenuItem(title:title, action:nil, keyEquivalent:"")
            item.image = NSImage(systemSymbolName:symbol, accessibilityDescription:nil)?.withSymbolConfiguration(.init(paletteColors:[tint]))
            menu.addItem(item)
        }
        if age < 0 {
            let feed = node.isHPC ? state.hpc : state.cetus
            info(age == -3 ? lang("节点不可用", "Node unavailable") : feed.reason(lang) ?? lang("正在查询调度器", "Checking scheduler"), "info.circle", NSColor(palette.stale))
        } else if age > 5 {
            info(lang("数据已过期，空闲数未知", "Data stale. Availability unknown."), "clock.badge.exclamationmark", NSColor(palette.stale))
        } else {
            info(lang("未分配　\(node.free) 张", "Free    \(node.free)"), "circle.fill", NSColor(palette.free))
            info(lang("我在用　\(node.mine) 张", "Mine    \(node.mine)"), "person.fill", NSColor(palette.mine))
            info(lang("其他人　\(node.others) 张", "Others    \(node.others)"), "circle.fill", NSColor(palette.otherBase))
        }
        menu.addItem(.separator())
        if age >= 0 {
            menu.addItem(.sectionHeader(title:(node.isHPC ? "Slurm" : "PBS") + " · " + lang.age(age)))
        }
        add(lang("立即刷新", "Refresh Now"),to:menu,#selector(readNow))
        return menu
    }
    func details(_ node:GPUNode) {
        let menu = nodeMenu(node)
        let whereClick = NSEvent.mouseLocation
        DispatchQueue.main.async {menu.popUp(positioning:nil,at:whereClick,in:nil)}
    }
}

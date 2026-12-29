import AppKit
import ServiceManagement
import SwiftUI

enum Look: String, CaseIterable {
    case system = "跟随系统", dark = "深色", light = "浅色"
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
    let state = LiveState()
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
        state.start()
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
            alert.messageText = "无法更改登录启动设置"
            alert.informativeText = error
            alert.addButton(withTitle:"查看登录项")
            alert.addButton(withTitle:"关闭")
            if alert.runModal() == .alertFirstButtonReturn { loginSettings() }
        }
    }
    @objc func loginSettings() { SMAppService.openSystemSettingsLoginItems() }
    @objc func choose(_ item:NSMenuItem) {
        guard let name = item.representedObject as? String else {return}
        guard let mode = Look(rawValue:name) else {return}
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
        let menu = NSMenu(title:"HPC Monitor")
        if fromStatus && !panel.isVisible {
            add("显示桌面面板",to:menu,#selector(showPanel))
            menu.addItem(.separator())
        }
        let needsSetup = state.hpc.needsSetup || state.cetus.needsSetup
        if state.hpc.error == state.cetus.error, state.hpc.needsSetup, let reason = state.hpc.reason {
            menu.addItem(.sectionHeader(title:reason))
        } else {
            for feed in [state.hpc,state.cetus] {
                menu.addItem(.sectionHeader(title:feed.description))
            }
        }
        if needsSetup {
            add("查看配置指南…",to:menu,#selector(accessGuide))
        }
        if !state.hpc.polling || !state.cetus.polling {
            add(needsSetup ? "重新检测" : "立即刷新",to:menu,#selector(readNow),key:"r")
        }
        let schedule = NSMenu()
        for seconds in [60,120,300,0] {
            let label = seconds == 0 ? "暂停自动刷新" : "每 \(seconds/60) 分钟"
            add(label,to:schedule,#selector(interval(_:)),checked:state.period == Double(seconds))
            schedule.items.last!.tag = seconds
        }
        let cadence = state.period == 0 ? "已暂停" : "每 \(Int(state.period)/60) 分钟"
        let timing = menu.addItem(withTitle:"自动刷新 · \(cadence)",action:nil,keyEquivalent:"")
        timing.submenu = schedule
        let nodes = NSMenu()
        nodes.autoenablesItems = false
        let labels = ["自动", "Login01", "Login02"]
        for (index,label) in labels.enumerated() {
            add(label,to:nodes,#selector(selectLoginNode(_:)),checked:state.loginNode == index)
            nodes.items.last!.tag = index
            nodes.items.last!.isEnabled = !state.cetus.polling
        }
        menu.addItem(withTitle:"CETUS 登录节点",action:nil,keyEquivalent:"").submenu = nodes
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title:"外观"))
        for mode in Look.allCases {
            add(mode.rawValue,to:menu,#selector(choose(_:)),checked:mode == state.look)
        }
        menu.addItem(.separator())
        let needsApproval = login.status == .requiresApproval
        add(needsApproval ? "登录时启动（需系统允许）…" : "登录时启动",
            to:menu,#selector(toggleLogin),checked:login.status == .enabled)
        if !needsApproval && loginFailure != nil {
            add("查看系统登录项…",to:menu,#selector(loginSettings))
        }
        add("移回右上角",to:menu,#selector(home))
        if panel.isVisible {add("隐藏面板",to:menu,#selector(hidePanel),key:"w")}
        add("退出 HPC Monitor",to:menu,#selector(quitApp),key:"q")
        return menu
    }

    func details(_ node:GPUNode) {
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
            info(age == -3 ? "节点不可用" : feed.reason ?? "正在查询调度器", "info.circle", NSColor(palette.stale))
        } else if age > 5 {
            info("数据已过期，空闲数未知", "clock.badge.exclamationmark", NSColor(palette.stale))
        } else {
            info("未分配　\(node.free) 张", "circle.fill", NSColor(palette.free))
            info("我在用　\(node.mine) 张", "person.fill", NSColor(palette.mine))
            info("其他人　\(node.others) 张", "circle.fill", NSColor(palette.otherBase))
        }
        menu.addItem(.separator())
        if age >= 0 {
            menu.addItem(.sectionHeader(title:(node.isHPC ? "Slurm" : "PBS") + " · " + (age == 0 ? "刚刚更新" : "\(age) 分钟前更新")))
        }
        add("立即刷新",to:menu,#selector(readNow))
        let whereClick = NSEvent.mouseLocation
        DispatchQueue.main.async {menu.popUp(positioning:nil,at:whereClick,in:nil)}
    }
}

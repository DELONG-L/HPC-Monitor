import AppKit
import SwiftUI
@main struct Tests {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        var a = Feed(id:.hpc)
        var b = Feed(id:.cetus)
        var examples = [Snapshot]()
        examples.append(Snapshot(a,b))
        let now = Date()
        func data(_ free:[Int],_ mine:[Int],_ pending:Int=0) -> Reading {
            Reading(route:"test", observed:now.timeIntervalSince1970, free:free,mine:mine,running:mine.contains(where: { $0 > 0 }) ? 1 : 0,queued:min(1,pending),pending:pending)
        }
        for id in ["L40", "02"] {
            func slots(_ free:Int, _ mine:Int, _ index:Int? = nil, stale:Bool = false) -> [SlotState] {
                slotStates(for: GPUNode(id:id,free:free,mine:mine,singleGPUIndex:index), isStale:stale)
            }
            for index in [nil,0,2] as [Int?] {
                precondition(slots(1,0,index) == [.other,.free])
                precondition(slots(1,1,index) == [.mine,.free])
            }
            precondition(slots(1,0,1) == [.free,.other])
            precondition(slots(1,1,1) == [.free,.mine])
            precondition(slots(2,0) == [.free,.free])
            precondition(slots(0,0) == [.other,.other])
            precondition(slots(0,1) == [.mine,.other])
            precondition(slots(0,2) == [.mine,.mine])
            precondition(slots(1,1,1,stale:true) == [.stale,.stale])
            precondition(slots(-1,0) == [.stale,.stale])
        }
        var indexed = data([1,1,1,0],[0,1,0,0])
        indexed.singleGPUIndices = [nil,1,0,1]
        b.receive(.ready(try JSONDecoder().decode(Reading.self,from:JSONEncoder().encode(indexed))))
        let ordered = b.nodes(now).map { slotStates(for:$0,isStale:false) }
        precondition(ordered == [[.other,.free],[.free,.mine],[.other,.free],[.other,.other]])
        a.receive(.ready(data([0],[1],10)))
        b.receive(.ready(data([2,1,0,0],[0,0,2,0],2)))
        let healthy = Snapshot(a,b)
        let english = Snapshot(a,b,language:.english)
        precondition(healthy.running == 2 && healthy.queued == 2 && healthy.cetus[2].mine == 2 && healthy.hpc.mine == 1)
        examples.append(healthy)
        let stale = Snapshot(a,b,now:now.addingTimeInterval(381))
        precondition(stale.cetusAge > 5 && stale.hpcPending == 0 && stale.hpc.unavailable)
        examples.append(stale)
        b.receive(.failed("network"))
        precondition(Snapshot(a,b).cetusAge == -2 && Snapshot(a,b).hpcAge == 0)
        precondition(Snapshot(a,b).cetusPending == 0 && Snapshot(a,b).cetus.allSatisfy(\.unavailable))
        examples.append(Snapshot(a,b))
        b.receive(.failed("access"))
        precondition(b.blocked)
        b.receive(.ready(data([-1,0,0,0],[0,0,0,1])))
        precondition(!b.blocked && b.error == nil)
        examples.append(Snapshot(a,b))
        b.receive(.ready(data([2,2],[0,0])))
        precondition(b.error=="data")
        a.receive(.ready(data([2],[0])))
        b.receive(.ready(data([2,2,2,2],[0,0,0,0])))
        let idle = Snapshot(a,b)
        precondition(idle.running == 0 && idle.queued == 0 && idle.cetusPending == 0 && idle.hpcPending == 0)
        examples.append(idle)
        for code in ["config","account","trust","setup"] {
            a.receive(.failed(code))
            precondition(a.blocked && a.needsSetup && Snapshot(a,b).setupNotice != nil)
        }
        b.receive(.failed("setup"))
        examples.append(Snapshot(a,b))
        precondition(Snapshot(a,b).setupNotice == "HPC Access 未配置")
        let suite = "HPCMonitorTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let delegate = MonitorApp(defaults:defaults)
        precondition(delegate.state.choice == .system)
        precondition(LanguageChoice.system.resolve(["zh-Hans-AU","en-AU"]) == .chinese)
        precondition(LanguageChoice.system.resolve(["en-GB","zh-Hant"]) == .english)
        precondition(LanguageChoice.system.resolve(["ja-JP","zh-Hant-TW"]) == .chinese)
        precondition(LanguageChoice.system.resolve(["de-DE"]) == .english)
        precondition(LanguageChoice.system.resolve([]) == .english)
        delegate.panel = MonitorPanel()
        delegate.state.hpc = a
        delegate.state.cetus = b
        func choose(_ choice: LanguageChoice, status: Bool) {
            let menu = delegate.options(fromStatus:status)
            let submenu = menu.items.first(where:{ $0.title.contains("Language") })!.submenu!
            precondition(submenu.items.count == 3)
            let selected = submenu.items.filter { $0.state == .on }
            precondition(selected.count == 1 && selected[0].representedObject as? LanguageChoice == delegate.state.choice)
            let index = submenu.items.firstIndex { $0.representedObject as? LanguageChoice == choice }!
            submenu.performActionForItem(at:index)
            precondition(delegate.state.choice == choice)
            precondition(LiveState(defaults:defaults).choice == choice)
        }
        choose(.english,status:false)
        delegate.state.updateLanguage(["zh-Hans-CN"])
        precondition(delegate.state.language == .english)
        precondition(delegate.state.snapshot.setupNotice == "HPC Access is not configured")
        let enMenu = delegate.options(fromStatus:true)
        precondition(enMenu.item(withTitle:"Open Setup Guide…") != nil && enMenu.item(withTitle:"Check Again") != nil)
        precondition(delegate.nodeMenu(delegate.state.snapshot.hpc).item(withTitle:"HPC Access is not configured") != nil)
        choose(.chinese,status:true)
        delegate.state.updateLanguage(["en-US"])
        precondition(delegate.state.language == .chinese)
        let menu = delegate.options()
        precondition(menu.item(withTitle:"查看配置指南…") != nil && menu.item(withTitle:"重新检测") != nil)
        a.receive(.ready(data([1],[1])))
        b.receive(.ready(data([2,1,0,0],[0,0,1,0])))
        precondition(!a.blocked && !b.blocked && Snapshot(a,b).setupNotice == nil)
        delegate.state.hpc = a
        delegate.state.cetus = b
        choose(.system,status:false)
        delegate.state.updateLanguage(["en-AU"])
        precondition(delegate.state.language == .english)
        precondition(delegate.nodeMenu(delegate.state.snapshot.hpc).item(withTitle:"Refresh Now") != nil)
        delegate.state.updateLanguage(["zh-Hans"])
        precondition(delegate.state.language == .chinese && delegate.state.snapshot.running == 2)
        precondition(delegate.nodeMenu(delegate.state.snapshot.hpc).item(withTitle:"立即刷新") != nil)
        precondition(delegate.state.timer == nil && !delegate.state.snapshot.refreshing)
        print("Language selection, persistence, menus and system matching passed")
        for (file, healthy) in [("preview-zh.png",healthy),("preview-en.png",english)] {
            let preview = HStack(spacing:16) {
                NeonView(snapshot:healthy,onMenu:{},onNode:{_ in}).environment(\.colorScheme,.light)
                NeonView(snapshot:healthy,onMenu:{},onNode:{_ in}).environment(\.colorScheme,.dark)
            }.padding(20).background(Color(red:0.87,green:0.90,blue:0.94))
            let cover = ImageRenderer(content:preview)
            cover.scale = 2
            try NSBitmapImageRep(cgImage:cover.cgImage!).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file))
        }
        examples.append(english)
        examples.append(Snapshot(a,b,now:now.addingTimeInterval(381),language:.english))
        examples.append(Snapshot(Feed(id:.hpc),Feed(id:.cetus),language:.english))
        a.receive(.failed("setup"))
        b.receive(.failed("setup"))
        examples.append(Snapshot(a,b,language:.english))
        let grid = VStack(spacing:12) {
            ForEach(examples.indices,id:\.self) { i in
                HStack(spacing:12) {
                    NeonView(snapshot:examples[i],onMenu:{},onNode:{_ in}).environment(\.colorScheme,.dark)
                    NeonView(snapshot:examples[i],onMenu:{},onNode:{_ in}).environment(\.colorScheme,.light)
                }
            }
        }.padding(16).background(Color.gray)
        let renderer = ImageRenderer(content:grid)
        renderer.scale = 1.5
        try NSBitmapImageRep(cgImage:renderer.cgImage!).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"states.png"))
        print("Offline state tests passed")
    }
}

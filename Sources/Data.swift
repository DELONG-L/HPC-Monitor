import Foundation
import Combine

enum Backend: String, CaseIterable {
    case hpc, cetus
    var count: Int { self == .hpc ? 1 : 4 }
    var title: String { rawValue.uppercased() }
}

struct GPUNode: Identifiable, Hashable {
    let id: String
    let free: Int
    let mine: Int
    var singleGPUIndex: Int? = nil
    var unavailable: Bool { free < 0 }
    var others: Int { 2 - free - mine }
    var isHPC: Bool { id == "L40" }
    var name: String { isHPC ? "HPC · L40" : "CETUS · cyber" + id }
}

struct Reading: Codable {
    let route: String
    let observed: Double
    let free: [Int]
    let mine: [Int]
    let running: Int
    let queued: Int
    let pending: Int
    // Optional, per node. Only meaningful when one of two cards is allocated.
    var singleGPUIndices: [Int?]? = nil
    func singleGPUIndex(at i:Int) -> Int? {
        guard free[i] == 1, let indices = singleGPUIndices, indices.count == free.count,
              let index = indices[i], (0...1).contains(index) else { return nil }
        return index
    }
    func valid(_ id: Backend) -> Bool {
        free.count == id.count && mine.count == id.count && running >= 0 && queued >= 0 && pending >= 0 &&
        zip(free, mine).allSatisfy { f,m in (-1...2).contains(f) && (0...2).contains(m) && (f < 0 ? m == 0 : f+m <= 2) }
    }
    var date:Date {Date(timeIntervalSince1970:observed)}
}

enum PollResult {
    case ready(Reading)
    case failed(String)
}

struct Feed {
    let id: Backend
    var last: Reading?
    var error: String?
    var polling = false
    var needsSetup:Bool { ["setup","account","config","trust"].contains(error ?? "") }
    var blocked:Bool { needsSetup || ["access","ssh"].contains(error ?? "") }
    var reason:String? {
        guard let e = error else { return nil }
        switch e {
        case "access": return "身份或主机校验失败，已暂停重试"
        case "setup": return "HPC Access 未配置"
        case "account": return "未配置此集群的账号"
        case "trust": return "主机信任记录不匹配，请联系管理员"
        case "config": return "HPC Access 配置不完整或不匹配"
        case "ssh": return "SSH 连接异常，已暂停重试"
        case "network": return "网络不可达"
        case "offline": return "节点或队列暂停服务"
        case "timeout": return "查询超时"
        case "inventory": return "节点或 GPU 配置已变动"
        case "scheduler": return "调度器未返回完整结果"
        case "local": return "本机采集程序启动失败"
        default: return "分配数据不完整"
        }
    }
    mutating func receive(_ response: PollResult) {
        polling = false
        switch response {
        case let .ready(r) where r.valid(id): last = r; error = nil
        case let .failed(code): error = code
        default: error = "data"
        }
    }
    func age(_ now:Date) -> Int {
        if error != nil {return -2}
        guard let last else {return -1}
        let seconds = now.timeIntervalSince(last.date)
        if seconds < -5 {return -2}
        return max(0,Int(seconds/60))
    }
    func nodes(_ now:Date) -> [GPUNode] {
        let ok = (0...5).contains(age(now))
        return (0..<id.count).map { i in
            let name = id == .hpc ? "L40" : String(format:"%02d", i+1)
            if ok, let last {
                return GPUNode(id:name,free:last.free[i],mine:last.mine[i],
                               singleGPUIndex:last.singleGPUIndex(at:i))
            }
            return GPUNode(id:name,free:-1,mine:0)
        }
    }
    var description: String {
        var parts = [id.title]
        if polling { parts.append("查询中") }
        else if let reason { parts.append(reason) }
        if let last {
            let t = DateFormatter()
            t.dateFormat = "HH:mm:ss"
            parts.append((error == nil ? "" : "上次成功 ") + t.string(from:last.date))
            parts.append(last.route)
        }
        return parts.joined(separator:" · ")
    }
}

struct Snapshot {
    let hpc: GPUNode
    let cetus: [GPUNode]
    let hpcAge: Int
    let cetusAge: Int
    let running: Int
    let queued: Int
    let hpcPending: Int
    let cetusPending: Int
    let refreshing: Bool
    let setupNotice: String?
    func age(of node: GPUNode) -> Int {
        let age = node.isHPC ? hpcAge : cetusAge
        return node.unavailable && (0...5).contains(age) ? -3 : age
    }
    init(_ a:Feed,_ b:Feed, now:Date = Date()) {
        hpc = a.nodes(now)[0]
        cetus = b.nodes(now)
        hpcAge = a.age(now)
        cetusAge = b.age(now)
        running = (a.last?.running ?? 0) + (b.last?.running ?? 0)
        queued = (a.last?.queued ?? 0) + (b.last?.queued ?? 0)
        hpcPending = (0...5).contains(hpcAge) ? (a.last?.pending ?? 0) : 0
        cetusPending = (0...5).contains(cetusAge) ? (b.last?.pending ?? 0) : 0
        refreshing = a.polling || b.polling
        if a.needsSetup || b.needsSetup {
            if a.error == "setup" || b.error == "setup" {
                setupNotice = "HPC Access 未配置"
            } else if a.error == "trust" || b.error == "trust" {
                setupNotice = "请核对主机信任记录"
            } else if a.error == "account" || b.error == "account" {
                setupNotice = (a.error == "account" ? "HPC" : "CETUS") + " 账号未配置"
            } else {
                setupNotice = "请检查 HPC Access 配置"
            }
        } else { setupNotice = nil }
    }
}

enum Poller {
    struct Failure: Decodable { let error:String }
    static func read(_ id:Backend, last:String, node:Int) -> PollResult {
        guard let file = Bundle.main.url(forResource:"collect",withExtension:"py") else {return .failed("local")}
        let p = Process()
        p.executableURL = URL(fileURLWithPath:"/usr/bin/python3")
        p.arguments = ["-I","-B",file.path,id.rawValue,last,String(node)]
        p.currentDirectoryURL = file.deletingLastPathComponent()
        p.standardInput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        let out = Pipe()
        p.standardOutput = out
        do {try p.run()} catch {return .failed("local")}
        let bytes = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {return .failed("local")}
        if let reading = try? JSONDecoder().decode(Reading.self,from:bytes) {return .ready(reading)}
        let e = try? JSONDecoder().decode(Failure.self,from:bytes)
        return .failed(e?.error ?? "data")
    }
}

@MainActor final class LiveState: ObservableObject {
    @Published var look: Look = .system
    @Published var hpc = Feed(id:.hpc)
    @Published var cetus = Feed(id:.cetus)
    @Published var now = Date()
    var snapshot:Snapshot { Snapshot(hpc,cetus,now:now) }
    var period:TimeInterval = 120
    var next = Date.distantPast
    var timer:Timer?
    var sleeping = false
    private var generation = 0
    var loginNode: Int {
        get { UserDefaults.standard.integer(forKey:"CETUSLoginNode") }
        set { UserDefaults.standard.set(newValue,forKey:"CETUSLoginNode") }
    }
    func start() {
        refresh()
        let t = Timer(timeInterval:10,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode:.common)
        timer = t
    }
    func tick() {
        guard !sleeping else {return}
        now = Date()
        if now >= next && period>0 {refresh()}
    }
    func suspend() { sleeping = true; generation += 1 }
    func wake() {
        sleeping = false
        now = Date()
        if period>0 { refresh(reselect:true) }
    }
    func refresh(manual:Bool=false,reselect:Bool=false,only:Backend?=nil) {
        now = Date()
        if only == nil { next = period>0 ? now.addingTimeInterval(period) : .distantFuture }
        for id in Backend.allCases where only == nil || only == id {
            let f = id == .hpc ? hpc : cetus
            if f.polling || (f.blocked && !manual) { continue }
            if id == .hpc {hpc.polling = true} else {cetus.polling = true}
            let preferred = (reselect || manual) ? "" : f.last?.route ?? ""
            let cycle = generation
            let node = id == .cetus ? loginNode : 0
            let task = Task.detached(priority:.utility) { Poller.read(id,last:preferred,node:node) }
            Task { [weak self] in
                let response = await task.value
                guard let self else {return}
                if cycle != self.generation {
                    if id == .hpc {self.hpc.polling = false} else {self.cetus.polling = false}
                    if !self.sleeping && self.period>0 {self.next = .distantPast}
                    return
                }
                self.now = Date()
                if id == .hpc {self.hpc.receive(response)} else {self.cetus.receive(response)}
            }
        }
    }
}

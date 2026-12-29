import SwiftUI

struct NeonView: View {
    static let canvas = CGSize(width: 368, height: 148)
    static let radius: CGFloat = 18
    static var outline: RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }

    let snapshot: Snapshot
    private var lang: AppLanguage { snapshot.language }
    let onMenu: () -> Void
    let onNode: (GPUNode) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        snapshot: Snapshot,
        onMenu: @escaping () -> Void,
        onNode: @escaping (GPUNode) -> Void
    ) {
        self.snapshot = snapshot
        self.onMenu = onMenu
        self.onNode = onNode
    }

    private let labelColWidth: CGFloat = 48
    private let colGap: CGFloat = 12
    private let freeColWidth: CGFloat = 34
    private var pendingColWidth: CGFloat { lang == .english ? 33 : 30 }
    private let metricGap: CGFloat = 10
    private let compactMetricsWidth: CGFloat = 48
    private let rowHeight: CGFloat = 25
    private let groupSpacing: CGFloat = 6

    private var palette: Palette { Palette(isDark: colorScheme == .dark) }
    private var hpcStale: Bool { !(0...5).contains(snapshot.hpcAge) }
    private var cetusStale: Bool { !(0...5).contains(snapshot.cetusAge) }
    private var anyStale: Bool { hpcStale || cetusStale }
    private var hpcFree: Int { clampedFree(snapshot.hpc) }
    private var cetusTotal: Int { snapshot.cetus.count * 2 }
    private var cetusFree: Int { snapshot.cetus.reduce(0) { $0 + clampedFree($1) } }
    private var hpcPending: Int { max(0, snapshot.hpcPending) }
    private var cetusPending: Int { max(0, snapshot.cetusPending) }
    private var showPendingCol: Bool {
        (!hpcStale && hpcPending > 0) || (!cetusStale && cetusPending > 0)
    }
    private var metricsWidth: CGFloat {
        showPendingCol ? (freeColWidth + metricGap + pendingColWidth) : compactMetricsWidth
    }

    private var renderKey: RenderKey {
        RenderKey(
            hpc: snapshot.hpc,
            cetus: snapshot.cetus,
            hpcAge: snapshot.hpcAge,
            cetusAge: snapshot.cetusAge,
            hpcPending: snapshot.hpcPending,
            cetusPending: snapshot.cetusPending,
            running: snapshot.running,
            queued: snapshot.queued
        )
    }

    var body: some View {
        ZStack {
            surfaceBackground

            VStack(spacing: 0) {
                headerRow
                    .frame(height: 14)

                Spacer().frame(height: 9)

                clusterRow(
                    title: "HPC",
                    nodes: [snapshot.hpc],
                    free: hpcFree,
                    total: 2,
                    pending: hpcPending,
                    age: snapshot.hpcAge,
                    stale: hpcStale
                )
                .frame(height: rowHeight)

                Spacer().frame(height: 8)

                clusterRow(
                    title: "CETUS",
                    nodes: snapshot.cetus,
                    free: cetusFree,
                    total: cetusTotal,
                    pending: cetusPending,
                    age: snapshot.cetusAge,
                    stale: cetusStale
                )
                .frame(height: rowHeight)

                Spacer().frame(height: 11)

                Rectangle()
                    .fill(palette.divider)
                    .frame(height: 0.5)

                Spacer().frame(height: 9.5)

                footerRow
                    .frame(height: 22)
            }
            .padding(.horizontal, 16)
            .padding(.top, 13)
            .padding(.bottom, 11)
        }
        .environment(\.locale, Locale(identifier: lang.rawValue))
        .environment(\.layoutDirection, .leftToRight)
        .frame(width: Self.canvas.width, height: Self.canvas.height)
        .overlay(surfaceBorder)
        .clipShape(Self.outline, style: FillStyle(antialiased: true))
        .animation(
            reduceMotion ? .easeInOut(duration: 0.14) : .spring(response: 0.30, dampingFraction: 0.86),
            value: renderKey
        )
    }

    private var surfaceBackground: some View {
        ZStack {
            palette.surfaceFill
            LinearGradient(
                colors: [palette.surfaceTopSheen, palette.surfaceBottomSheen],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    // The outer clip trims the centred stroke to a single 0.5 pt rim.
    private var surfaceBorder: some View {
        Self.outline.stroke(
            LinearGradient(colors: [palette.outerBorderTop, palette.outerBorderBottom],
                           startPoint: .top, endPoint: .bottom), lineWidth: 1
        ).allowsHitTesting(false)
    }

    private var headerRow: some View {
        HStack(spacing: colGap) {
            Text(lang("集群", "Cluster"))
                .frame(width: labelColWidth, alignment: .leading)

            Text(lang("节点", "Nodes"))
                .frame(maxWidth: .infinity, alignment: .leading)

            if showPendingCol {
                HStack(spacing: metricGap) {
                    Text(lang("空闲", "Free"))
                        .frame(width: freeColWidth, alignment: .trailing)
                    Text(lang("排队", "Queue"))
                        .frame(width: pendingColWidth, alignment: .trailing)
                        .help(lang("全体用户的等待作业数，包括等待前置任务完成的作业。", "Waiting jobs for all users, including jobs with dependencies."))
                }
                .frame(width: metricsWidth, alignment: .trailing)
                .transition(.opacity)
            } else {
                Text(lang("空闲", "Free"))
                    .frame(width: metricsWidth, alignment: .trailing)
                    .transition(.opacity)
            }
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(palette.textTertiary)
    }

    private func clusterRow(
        title: String,
        nodes: [GPUNode],
        free: Int,
        total: Int,
        pending: Int,
        age: Int,
        stale: Bool
    ) -> some View {
        let tip = clusterTooltip(
            lang: lang, title: title,
            nodes: nodes,
            free: free,
            total: total,
            pending: pending,
            age: age,
            stale: stale
        )
        return HStack(spacing: colGap) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .tracking(0.25)
                .foregroundStyle(stale ? palette.textSecondary : palette.textPrimary)
                .frame(width: labelColWidth, alignment: .leading)
                .help(tip)

            HStack(spacing: groupSpacing) {
                ForEach(nodes) { node in
                    NodeGroup(
                        lang: lang, cluster: title,
                        node: node,
                        isStale: stale || node.unavailable,
                        age: snapshot.age(of: node),
                        slotSpacing: nodes.count == 1 ? 4 : 3,
                        isWide: nodes.count == 1,
                        palette: palette,
                        action: { onNode(node) }
                    )
                }
            }
            .frame(maxWidth: .infinity)

            metricsCell(free: free, total: total, pending: pending, age: age, stale: stale)
                .frame(width: metricsWidth, height: rowHeight, alignment: .trailing)
                .help(tip)
        }
    }

    @ViewBuilder
    private func metricsCell(free: Int, total: Int, pending: Int, age: Int, stale: Bool) -> some View {
        if stale {
            VStack(alignment: .trailing, spacing: 1) {
                Text(lang.status(age))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.stale)
                if age >= 0 {
                    Text(age > 99 ? lang("超过 1 小时", ">1 hr ago") : lang("\(age) 分钟前", "\(age) min ago"))
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(palette.stale.opacity(0.85))
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .transition(.opacity)
        } else if showPendingCol {
            HStack(spacing: metricGap) {
                freeReadout(free: free, total: total)
                    .frame(width: freeColWidth, alignment: .trailing)

                Group {
                    if pending > 0 {
                        Text("\(pending)")
                            .font(.system(size: 12.5, weight: .medium))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(palette.textSecondary)
                            .transition(.opacity)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: pendingColWidth, height: 16, alignment: .trailing)
            }
            .transition(.opacity)
        } else {
            freeReadout(free: free, total: total)
                .transition(.opacity)
        }
    }

    private func freeReadout(free: Int, total: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text("\(free)")
                .font(.system(size: 13.5, weight: free > 0 ? .semibold : .medium))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(free > 0 ? palette.textPrimary : palette.textTertiary)
            Text("/\(total)")
                .font(.system(size: 11, weight: .regular))
                .monospacedDigit()
                .foregroundStyle(palette.textTertiary)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var footerRow: some View {
        HStack(spacing: colGap) {
            if let notice = snapshot.setupNotice {
                Text(notice)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(lang("我的任务", "My jobs"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: labelColWidth, alignment: .leading)

                personalJobsView
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(anyStale ? lang("部分数据不可用，暂不显示个人任务总数", "Job totals are hidden until both clusters have fresh data.") : lang("个人当前运行与排队作业数", "Your running and queued jobs"))
            }
            OptionsButton(lang: lang, palette: palette, action: onMenu, busy: snapshot.refreshing)
        }
    }

    @ViewBuilder
    private var personalJobsView: some View {
        if anyStale {
            Text("—")
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(palette.textTertiary)
                .transition(.opacity)
        } else if snapshot.running <= 0 && snapshot.queued <= 0 {
            Text(lang("暂无", "None"))
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(palette.textTertiary)
                .transition(.opacity)
        } else {
            HStack(spacing: 5) {
                if snapshot.running > 0 {
                    Text(lang("运行中 \(snapshot.running)", "Running \(snapshot.running)"))
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(palette.mine)
                        .transition(.opacity)
                }
                if snapshot.running > 0 && snapshot.queued > 0 {
                    Text("·")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.textTertiary)
                        .transition(.opacity)
                }
                if snapshot.queued > 0 {
                    Text(lang("排队中 \(snapshot.queued)", "Queued \(snapshot.queued)"))
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(palette.textPrimary)
                        .transition(.opacity)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .transition(.opacity)
        }
    }
}

private final class HoverState: ObservableObject {
    @Published var active = false
}

private struct RenderKey: Equatable {
    let hpc: GPUNode
    let cetus: [GPUNode]
    let hpcAge: Int
    let cetusAge: Int
    let hpcPending: Int
    let cetusPending: Int
    let running: Int
    let queued: Int
}

enum SlotState: Equatable {
    case mine
    case free
    case other
    case stale
}

private func clampedFree(_ node: GPUNode) -> Int {
    min(max(node.free, 0), 2)
}

private func clampedMine(_ node: GPUNode) -> Int {
    min(max(node.mine, 0), 2 - clampedFree(node))
}

func slotStates(for node: GPUNode, isStale: Bool) -> [SlotState] {
    guard !isStale, !node.unavailable else { return [.stale, .stale] }
    let mine = clampedMine(node)
    switch clampedFree(node) {
    case 2: return [.free, .free]
    case 1:
        let occupied: SlotState = mine == 1 ? .mine : .other
        // A count of one says nothing about the device index.
        return node.singleGPUIndex == 1 ? [.free, occupied] : [occupied, .free]
    default:
        return [mine >= 1 ? .mine : .other, mine == 2 ? .mine : .other]
    }
}

private func clusterTooltip(
    lang: AppLanguage,
    title: String,
    nodes: [GPUNode],
    free: Int,
    total: Int,
    pending: Int,
    age: Int,
    stale: Bool
) -> String {
    if stale {
        if age < 0 {return "\(title) · \(lang.status(age))"}
        return lang("\(title) · 数据已过期（\(age) 分钟前）", "\(title) · Stale data (\(age) min ago)")
    }
    let dual = nodes.filter { clampedFree($0) == 2 }.count
    let unavailable = nodes.filter { $0.unavailable }.count
    let unavailablePart = unavailable == 0 ? "" : lang("，\(unavailable) 个节点不可用", " · Nodes unavailable: \(unavailable)")
    let dualPart = nodes.count > 1 ? lang("，\(dual) 个节点双卡空闲", " · Free pairs: \(dual)") : ""
    let pendingPart = pending > 0 ? lang("，全体用户排队 \(pending) 个作业", " · Queued (all users): \(pending)") : ""
    return lang("\(title) · 空闲 \(free)/\(total)", "\(title) · \(free)/\(total) free") + "\(unavailablePart)\(dualPart)\(pendingPart) · \(lang.age(age))"
}

private func nodeTooltip(lang: AppLanguage, cluster: String, node: GPUNode, isStale: Bool, age: Int) -> String {
    if isStale {
        if age < 0 {return "\(cluster) \(node.id) · \(lang.status(age))"}
        return lang("\(cluster) \(node.id) · 数据已过期（\(age) 分钟前）", "\(cluster) \(node.id) · Stale data (\(age) min ago)")
    }
    let free = clampedFree(node)
    let mine = clampedMine(node)
    let other = max(0, 2 - free - mine)
    let device = free == 1 ? (node.singleGPUIndex.map { lang(" · GPU \($0) 已分配", " · GPU \($0) allocated") } ?? lang(" · 卡号未知", " · GPU index unknown")) : ""
    return lang("\(cluster) \(node.id) · 未分配 \(free)/2（自用 \(mine)，他人 \(other)）", "\(cluster) \(node.id) · \(free)/2 free (mine: \(mine), others: \(other))") + "\(device) · \(lang.age(age))"
}

struct Palette {
    let isDark: Bool

    var surfaceFill: Color {
        isDark
            ? Color(red: 0.105, green: 0.112, blue: 0.128).opacity(0.86)
            : Color(red: 0.968, green: 0.972, blue: 0.980).opacity(0.90)
    }

    var surfaceTopSheen: Color {
        isDark ? Color.white.opacity(0.05) : Color.white.opacity(0.42)
    }

    var surfaceBottomSheen: Color {
        isDark ? Color.black.opacity(0.08) : Color.black.opacity(0.015)
    }

    var outerBorderTop: Color {
        isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.11)
    }

    var outerBorderBottom: Color {
        isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.15)
    }

    var divider: Color {
        isDark ? Color.white.opacity(0.085) : Color.black.opacity(0.085)
    }

    var textPrimary: Color {
        isDark
            ? Color.white.opacity(0.94)
            : Color(red: 0.10, green: 0.11, blue: 0.14).opacity(0.94)
    }

    var textSecondary: Color {
        isDark
            ? Color.white.opacity(0.66)
            : Color(red: 0.16, green: 0.18, blue: 0.24).opacity(0.74)
    }

    var textTertiary: Color {
        isDark
            ? Color.white.opacity(0.56)
            : Color(red: 0.18, green: 0.20, blue: 0.26).opacity(0.72)
    }

    var free: Color {
        Color(white: isDark ? 0.48 : 0.69)
    }

    var otherBase: Color {
        isDark
            ? Color(red: 0.14, green: 0.82, blue: 0.53)
            : Color(red: 0.04, green: 0.62, blue: 0.39)
    }

    var mine: Color {
        isDark
            ? Color(red: 0.27, green: 0.63, blue: 1.00)
            : Color(red: 0.09, green: 0.45, blue: 0.92)
    }

    var stale: Color {
        isDark
            ? Color(red: 0.98, green: 0.70, blue: 0.24)
            : Color(red: 0.63, green: 0.34, blue: 0.00)
    }

    var tileFill: Color {
        isDark ? Color.white.opacity(0.048) : Color.black.opacity(0.036)
    }

    var tileHoverFill: Color {
        isDark ? Color.white.opacity(0.095) : Color.black.opacity(0.070)
    }

    var tileBorder: Color {
        isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.11)
    }

    var tileHoverBorder: Color {
        isDark ? Color.white.opacity(0.26) : Color.black.opacity(0.24)
    }

    var staleStroke: Color {
        isDark ? Color.white.opacity(0.28) : Color.black.opacity(0.28)
    }
}

private enum SlotGeometry {
    static let inset: CGFloat = 4
    static let height: CGFloat = 12
    static let radius: CGFloat = 4
    static var group: RoundedRectangle {
        RoundedRectangle(cornerRadius: radius + inset, style: .continuous)
    }
    static var slot: RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}

private struct TactileButtonStyle: ButtonStyle {
    let isHovered: Bool
    let isDark: Bool
    let hoverScale: CGFloat
    let pressScale: CGFloat
    let hoverLift: CGFloat
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let scale: CGFloat = reduceMotion ? 1.0 : (pressed ? pressScale : (isHovered ? hoverScale : 1.0))
        let yOffset: CGFloat = reduceMotion ? 0 : (pressed ? 0.5 : (isHovered ? -hoverLift : 0))
        let lifted = !reduceMotion && isHovered && !pressed

        configuration.label
            .scaleEffect(scale)
            .offset(y: yOffset)
            .opacity(pressed ? (reduceMotion ? 0.80 : 0.96) : 1.0)
            .shadow(
                color: Color.black.opacity(lifted ? (isDark ? 0.34 : 0.12) : 0),
                radius: lifted ? 3.5 : 0,
                x: 0,
                y: lifted ? 2.0 : 0
            )
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.12)
                    : (pressed
                        ? .spring(response: 0.13, dampingFraction: 0.88)
                        : .spring(response: 0.28, dampingFraction: 0.72)),
                value: pressed
            )
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.14)
                    : (isHovered
                        ? .spring(response: 0.24, dampingFraction: 0.76)
                        : .spring(response: 0.28, dampingFraction: 0.86)),
                value: isHovered
            )
    }
}

private struct NodeGroup: View {
    let lang: AppLanguage
    let cluster: String
    let node: GPUNode
    let isStale: Bool
    let age: Int
    let slotSpacing: CGFloat
    let isWide: Bool
    let palette: Palette
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var hover = HoverState()

    private var free: Int { clampedFree(node) }
    private var mine: Int { clampedMine(node) }
    private var isDualReady: Bool { !isStale && free == 2 }
    private var isSelfActive: Bool { !isStale && !isDualReady && mine > 0 }
    private var slots: [SlotState] { slotStates(for: node, isStale: isStale) }
    private var tip: String { nodeTooltip(lang: lang, cluster: cluster, node: node, isStale: isStale, age: age) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: slotSpacing) {
                GPUSlotBar(state: slots[0], palette: palette)
                GPUSlotBar(state: slots[1], palette: palette)
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(SlotGeometry.inset)
            .frame(maxWidth: .infinity)
            .background(groupBackground)
            .overlay(groupBorder)
            .contentShape(SlotGeometry.group)
        }
        .buttonStyle(
            TactileButtonStyle(
                isHovered: hover.active,
                isDark: palette.isDark,
                hoverScale: isWide ? 1.018 : 1.045,
                pressScale: isWide ? 0.988 : 0.96,
                hoverLift: 1.2,
                reduceMotion: reduceMotion
            )
        )
        .onHover { hover.active = $0 }
        .animation(.easeOut(duration: 0.16), value: hover.active)
        .help(tip)
        .accessibilityLabel(tip)
    }

    private var groupBackground: some View {
        let fill: Color
        if isStale {
            fill = hover.active ? palette.tileFill : Color.clear
        } else if isDualReady {
            fill = palette.free.opacity(palette.isDark ? (hover.active ? 0.20 : 0.13) : (hover.active ? 0.16 : 0.11))
        } else if isSelfActive {
            fill = palette.mine.opacity(palette.isDark ? (hover.active ? 0.17 : 0.105) : (hover.active ? 0.13 : 0.085))
        } else {
            fill = hover.active ? palette.tileHoverFill : palette.tileFill
        }
        return SlotGeometry.group.fill(fill)
    }

    private var solidBorderColor: Color {
        if isDualReady {
            return palette.free.opacity(hover.active ? 0.88 : 0.62)
        }
        if isSelfActive {
            return palette.mine.opacity(hover.active ? 0.72 : 0.42)
        }
        return hover.active ? palette.tileHoverBorder : palette.tileBorder
    }

    private var groupBorder: some View {
        ZStack {
            SlotGeometry.group
                .strokeBorder(solidBorderColor, lineWidth: 1)
                .opacity(isStale ? 0 : 1)

            SlotGeometry.group
                .strokeBorder(
                    hover.active ? palette.stale.opacity(0.65) : palette.staleStroke,
                    style: StrokeStyle(lineWidth: 1, dash: [3, 2.5])
                )
                .opacity(isStale ? 1 : 0)
        }
    }
}

private struct GPUSlotBar: View {
    let state: SlotState
    let palette: Palette

    private var fillColor: Color {
        switch state {
        case .free:
            return palette.free
        case .mine:
            return palette.mine
        case .other:
            return palette.otherBase
        case .stale:
            return .clear
        }
    }

    var body: some View {
        ZStack {
            SlotGeometry.slot
                .fill(fillColor)

            SlotGeometry.slot
                .strokeBorder(
                    palette.staleStroke,
                    style: StrokeStyle(lineWidth: 1, dash: [2.4, 2.0])
                )
                .opacity(state == .stale ? 1 : 0)

            Circle()
                .fill(Color.white.opacity(0.95))
                .frame(width: 3.4, height: 3.4)
                .scaleEffect(state == .mine ? 1 : 0.35)
                .opacity(state == .mine ? 1 : 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: SlotGeometry.height)
    }
}

private struct OptionsButton: View {
    let lang: AppLanguage
    let palette: Palette
    let action: () -> Void
    let busy: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(busy ? lang("更新中", "Updating") : lang("菜单", "Menu"))
                    .font(.system(size: 10.5, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .semibold))
                    .offset(y: !reduceMotion && hover.active ? 0.6 : 0)
            }
            .foregroundStyle(hover.active ? palette.textPrimary : palette.textTertiary)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hover.active ? palette.tileHoverFill : palette.tileFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(hover.active ? palette.tileHoverBorder : palette.tileBorder, lineWidth: 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(
            TactileButtonStyle(
                isHovered: hover.active,
                isDark: palette.isDark,
                hoverScale: 1.03,
                pressScale: 0.955,
                hoverLift: 0.6,
                reduceMotion: reduceMotion
            )
        )
        .onHover { hover.active = $0 }
        .animation(.easeOut(duration: 0.16), value: hover.active)
        .accessibilityLabel(lang("刷新、连接状态与外观", "Menu, connection status, language and appearance"))
    }
}

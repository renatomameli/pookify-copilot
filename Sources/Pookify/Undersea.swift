import SwiftUI
import IslandCore

/// Undersea presentation of one session: a wooden plank sign holding a bobbing sea creature for
/// the state, the session name in chunky sunny lettering, the activity, and the elapsed time in a
/// bubble.
///
/// The row is exactly `Theme.sessionRowHeight` tall, like the classic row, because the AppKit
/// click router maps clicks to sessions from that fixed geometry.
struct UnderseaRow: View {
    let session: SessionInfo
    let isSelected: Bool
    let isHovered: Bool
    let index: Int
    /// Changes whenever the island opens; the planks then float up from below, staggered.
    let spinToken: Int

    @StateObject private var surfacedState = ViewState(true)

    private var surfaced: Bool {
        get { surfacedState.value }
        nonmutating set { surfacedState.value = newValue }
    }

    var body: some View {
        HStack(spacing: 6) {
            SeaCreature(state: session.state, phase: Double(index) * 0.7)
                .frame(width: 20, height: 20)
                .scaleEffect(isHovered ? 1.2 : 1)
            Text(projectDisplay)
                .seaText(size: 11.5, color: Theme.seaSun)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(activity)
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                .foregroundStyle(activityColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 78, alignment: .trailing)
            bubble
                .frame(width: 38, alignment: .trailing)
        }
        .padding(.horizontal, 7)
        .frame(height: Theme.sessionRowHeight)
        .background(PlankSign(selected: isSelected, hovered: isHovered))
        .padding(.horizontal, 5)
        .rotationEffect(.degrees(isHovered ? -1.2 : 0))
        .offset(y: surfaced ? 0 : 30)
        .opacity(surfaced ? 1 : 0)
        .contentShape(Rectangle())
        .help(helpText)
        .accessibilityLabel("Open \(projectDisplay) terminal, \(activity)")
        .animation(.spring(response: 0.25, dampingFraction: 0.45), value: isHovered)
        .onChange(of: spinToken) { _, _ in
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) { surfaced = false }
            DispatchQueue.main.async {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.5)
                    .delay(0.06 * Double(min(index, 10)))) {
                    surfaced = true
                }
            }
        }
    }

    @ViewBuilder private var bubble: some View {
        if session.startedAt > 0 {
            TimerText(startedAt: session.startedAt)
                .font(.system(size: 10, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.seaInk)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(Theme.seaFoam))
                .overlay(Capsule().strokeBorder(.white.opacity(0.9), lineWidth: 1))
        } else {
            Text(session.state == .idle ? "z z" : "")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.seaFoam.opacity(0.7))
        }
    }

    private var projectDisplay: String {
        let p = session.project.isEmpty ? "session" : session.project
        return p.count > 20 ? p.prefix(19) + "…" : p
    }

    private var activity: String {
        switch session.state {
        case .done:       return "Pearl found!"
        case .completed:  return session.label == "Done" || session.label.isEmpty ? "Pearl" : session.label
        case .error:      return "Shipwrecked"
        case .idle:       return "Snoozing"
        case .permission:
            return session.label.localizedCaseInsensitiveContains("permission") ? "Ahoy! Allow?" : "Ahoy! Answer?"
        case .thinking:   return "Pondering"
        case .tool:
            let label = session.label.lowercased()
            if label.contains("edit") || label.contains("writ") { return "Building" }
            if label.contains("read") || label.contains("search") { return "Diving" }
            if label.contains("run") { return "Cooking" }
            if label.contains("web") || label.contains("fetch") { return "Surfing" }
            if label.contains("deleg") || label.contains("agent") { return "Calling crew" }
            return "Swimming"
        }
    }

    private var activityColor: Color {
        switch session.state {
        case .done, .completed:   return Theme.seaKelp
        case .error, .permission: return Theme.seaCoral
        case .idle:               return .white.opacity(0.55)
        default:                  return .white
        }
    }

    private var helpText: String {
        session.detail.isEmpty
            ? "Open \(projectDisplay) terminal"
            : "Open \(projectDisplay) terminal · \(session.detail)"
    }
}

extension View {
    /// Chunky rounded cartoon lettering with a dark outline-like drop shadow.
    func seaText(size: CGFloat, color: Color) -> some View {
        font(.system(size: size, weight: .black, design: .rounded))
            .foregroundStyle(color)
            .shadow(color: Theme.seaInk, radius: 0, x: 1, y: 1)
            .shadow(color: Theme.seaInk.opacity(0.6), radius: 0.5)
    }
}

/// A wooden plank sign: warm boards with grain lines and two nail heads. The session shown in the
/// closed bar gets a sunny rim; hovering brightens the wood.
private struct PlankSign: View {
    let selected: Bool
    let hovered: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        shape
            .fill(LinearGradient(
                colors: [Theme.seaWood.opacity(hovered ? 1 : 0.92), Theme.seaWoodDark],
                startPoint: .top, endPoint: .bottom))
            .overlay {
                Canvas { ctx, size in
                    var grain = Path()
                    for fraction in [0.3, 0.62, 0.84] {
                        let y = size.height * fraction
                        grain.move(to: CGPoint(x: 6, y: y))
                        grain.addCurve(to: CGPoint(x: size.width - 6, y: y + 1),
                                       control1: CGPoint(x: size.width * 0.3, y: y - 2),
                                       control2: CGPoint(x: size.width * 0.7, y: y + 3))
                    }
                    ctx.stroke(grain, with: .color(.black.opacity(0.13)), lineWidth: 0.8)
                    for x in [4.0, size.width - 4] {
                        ctx.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: size.height / 2 - 1.5, width: 3, height: 3)),
                                 with: .color(Color(.sRGB, white: 0.75, opacity: 0.9)))
                    }
                }
                .allowsHitTesting(false)
            }
            .overlay(shape.strokeBorder(selected ? Theme.seaSun : Theme.seaInk.opacity(0.7),
                                        lineWidth: selected ? 1.8 : 1))
            .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1.5)
    }
}

/// The sea creature for a state, bobbing gently: a pulsing jellyfish while working, a clanging
/// ship bell for permission, an oyster with its pearl when finished, a sunken anchor on error, and
/// a sleeping seashell when idle.
struct SeaCreature: View {
    let state: AgentState
    var phase: Double = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate + phase
            Text(symbol)
                .font(.system(size: 14))
                .offset(y: bob(t))
                .rotationEffect(.degrees(swing(t)))
                .scaleEffect(x: 1, y: pulse(t), anchor: .bottom)
        }
    }

    private var symbol: String {
        switch state {
        case .thinking, .tool: return "🪼"
        case .permission:      return "🔔"
        case .done, .completed: return "🦪"
        case .error:           return "⚓️"
        case .idle:            return "🐚"
        }
    }

    private func bob(_ t: Double) -> CGFloat {
        switch state {
        case .thinking, .tool: return CGFloat(sin(t * 3) * 2)
        case .idle:            return CGFloat(sin(t * 1.2) * 0.8)
        default:               return CGFloat(sin(t * 2) * 1)
        }
    }

    private func swing(_ t: Double) -> Double {
        state == .permission ? sin(t * 14) * 18 : 0
    }

    private func pulse(_ t: Double) -> CGFloat {
        state.isWorking ? CGFloat(1 + 0.08 * sin(t * 6)) : 1
    }
}

/// Bubbles drifting up through the island, wobbling as they rise.
struct RisingBubbles: View {
    var count = 14

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
            Canvas { ctx, size in
                let t = context.date.timeIntervalSinceReferenceDate
                for i in 0..<count {
                    let seed = Double(Theme.pixelNoise(i, 1, 17) % 1000) / 1000
                    let speed = 14 + seed * 18
                    let radius = 1.5 + seed * 2.5
                    let travel = size.height + 2 * radius
                    let y = size.height + radius - (t * speed + seed * travel).truncatingRemainder(dividingBy: travel)
                    let x = size.width * (Double(i) + 0.5) / Double(count) + sin(t * 2 + seed * 6) * 3
                    let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.45)), lineWidth: 0.8)
                    ctx.fill(Path(ellipseIn: rect.insetBy(dx: radius * 0.9, dy: radius * 0.9)
                                    .offsetBy(dx: -radius * 0.35, dy: -radius * 0.35)),
                             with: .color(.white.opacity(0.7)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Retro cartoon "flower clouds": soft pastel five-petal blossoms scattered over the water.
struct FlowerClouds: View {
    var body: some View {
        Canvas { ctx, size in
            let colors = [Theme.seaPetalPink, Theme.seaPetalLilac, Theme.seaPetalMint, Theme.seaFoam]
            let count = Int(size.width * size.height / 2600) + 4
            for i in 0..<count {
                let x = Double(Theme.pixelNoise(i, 3, 5) % 10_000) / 10_000 * size.width
                let y = Double(Theme.pixelNoise(i, 7, 5) % 10_000) / 10_000 * size.height
                let r = 4 + Double(Theme.pixelNoise(i, 11, 5) % 5)
                let color = colors[Theme.pixelNoise(i, 13, 5) % colors.count].opacity(0.22)
                for petal in 0..<5 {
                    let angle = Double(petal) / 5 * 2 * .pi + Double(i)
                    let cx = x + cos(angle) * r * 0.75
                    let cy = y + sin(angle) * r * 0.75
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - r * 0.55, y: cy - r * 0.55,
                                                    width: r * 1.1, height: r * 1.1)),
                             with: .color(color))
                }
                ctx.fill(Path(ellipseIn: CGRect(x: x - r * 0.3, y: y - r * 0.3, width: r * 0.6, height: r * 0.6)),
                         with: .color(.white.opacity(0.25)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// Swaying seaweed along the bottom edge of the expanded island.
struct Seaweed: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
            Canvas { ctx, size in
                let t = context.date.timeIntervalSinceReferenceDate
                let blades = 9
                for i in 0..<blades {
                    let baseX = size.width * (Double(i) + 0.5) / Double(blades)
                    let height = size.height * (0.6 + Double(Theme.pixelNoise(i, 2, 9) % 40) / 100)
                    let sway = sin(t * 1.6 + Double(i)) * 4
                    var blade = Path()
                    blade.move(to: CGPoint(x: baseX - 2, y: size.height))
                    blade.addQuadCurve(to: CGPoint(x: baseX + sway, y: size.height - height),
                                       control: CGPoint(x: baseX - 4 + sway / 2, y: size.height - height / 2))
                    blade.addQuadCurve(to: CGPoint(x: baseX + 2, y: size.height),
                                       control: CGPoint(x: baseX + 4 + sway / 2, y: size.height - height / 2))
                    ctx.fill(blade, with: .color(Theme.seaKelp.opacity(0.75)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Collapsed-bar badge in Undersea style: a foam bubble with dark lettering.
struct UnderseaBadge: View {
    let text: String
    var showsPearl = false

    var body: some View {
        HStack(spacing: 2) {
            if showsPearl { Text("🦪").font(.system(size: 8)) }
            Text(text)
                .font(.system(size: 10, weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.seaInk)
        }
        .lineLimit(1)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(showsPearl ? Theme.seaSun : Theme.seaFoam))
        .overlay(Capsule().strokeBorder(.white.opacity(0.9), lineWidth: 1))
    }
}

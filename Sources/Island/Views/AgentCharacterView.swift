import IslandCore
import SwiftUI

/// Petit personnage dessiné en formes SwiftUI : il cligne des yeux, se balance et change d'expression
/// selon l'humeur (voir AgentMood). Dessin maison, sans illustration tierce.
struct AgentCharacterView: View {
    let mood: AgentMood

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let blinking = t.truncatingRemainder(dividingBy: 3.8) < 0.14
            let bob = mood == .focused ? sin(t * 6) * 0.8 : sin(t * 2.5) * 1.2

            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(tint(for: mood).gradient)
                    .frame(width: 22, height: 18)
                HStack(spacing: 5) {
                    Capsule().frame(width: 3.5, height: blinking ? 1 : 5)
                    Capsule().frame(width: 3.5, height: blinking ? 1 : 5)
                }
                .foregroundStyle(.black.opacity(0.85))
                .offset(y: -1.5)
                mouth
                    .offset(y: 4)
            }
            .offset(y: bob)
            .animation(.spring(duration: 0.35), value: mood)
        }
        .frame(width: 24, height: 22)
    }

    @ViewBuilder
    private var mouth: some View {
        switch mood {
        case .happy:
            Smile(curvature: 3).stroke(.black.opacity(0.85), lineWidth: 1.3).frame(width: 9, height: 4)
        case .curious:
            Circle().stroke(.black.opacity(0.85), lineWidth: 1.2).frame(width: 4, height: 4)
        case .focused:
            Capsule().fill(.black.opacity(0.7)).frame(width: 6, height: 1.4)
        case .idle:
            Smile(curvature: 1.5).stroke(.black.opacity(0.6), lineWidth: 1.1).frame(width: 6, height: 2.5)
        }
    }

    private func tint(for mood: AgentMood) -> Color {
        switch mood {
        case .idle: .gray
        case .focused: .cyan
        case .curious: .orange
        case .happy: .green
        }
    }
}

private struct Smile: Shape {
    let curvature: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                       control: CGPoint(x: rect.midX, y: rect.maxY + curvature))
        return p
    }
}

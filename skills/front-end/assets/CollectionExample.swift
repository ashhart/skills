import SwiftUI

// Sample data belongs in previews or an isolated test target.
private struct FieldJournal: Identifiable {
    let id: String
    let title: String
    let notes: Int
    let hues: [Color]
    let ridge: CGFloat

    static let samples = [
        FieldJournal(id: "sound", title: "The Sound", notes: 18, hues: [.cyan, .blue, .indigo], ridge: 0.3),
        FieldJournal(id: "sierra", title: "Sierra", notes: 6, hues: [.orange, .pink, .purple], ridge: 1.9),
        FieldJournal(id: "grove", title: "Pine Grove", notes: 24, hues: [.mint, .teal, .indigo], ridge: 3.7),
        FieldJournal(id: "dusk", title: "Afterglow", notes: 12, hues: [.pink, .purple, .indigo], ridge: 5.8)
    ]
}

private struct JournalArt: View {
    let journal: FieldJournal
    var body: some View {
        ZStack {
            let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
            shape.fill(.white).offset(x: 3, y: 3)
                .overlay { shape.stroke(.black.opacity(0.18), lineWidth: 0.6).offset(x: 3, y: 3) }
            LinearGradient(colors: journal.hues, startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay {
                    Canvas { context, size in
                        let w = size.width, h = size.height
                        let sun = CGRect(x: w * 0.57, y: h * 0.19, width: w * 0.23, height: w * 0.23)
                        context.fill(Path(ellipseIn: sun), with: .color(.white.opacity(0.90)))
                        for i in 0..<4 {
                            let level = 0.44 + CGFloat(i) * 0.135
                            var path = Path()
                            path.move(to: .init(x: 0, y: h))
                            for x in 0...80 {
                                let t = CGFloat(x) / 80
                                let phase = journal.ridge + CGFloat(i) * 1.8
                                let y = level + 0.09 * sin(t * 5 + phase) + 0.024 * cos(t * 18 + phase)
                                path.addLine(to: .init(x: w * t, y: h * y))
                            }
                            path.addLine(to: .init(x: w, y: h))
                            path.closeSubpath()
                            context.fill(path, with: .color(.black.opacity(0.18 + Double(i) * 0.07)))
                        }
                        context.fill(Path(CGRect(x: w * 0.08, y: 0, width: 2, height: h)),
                                     with: .color(.black.opacity(0.18)))
                    }
                }.clipShape(shape)
                .overlay { shape.strokeBorder(.white.opacity(0.26), lineWidth: 0.9) }
        }
        .aspectRatio(0.78, contentMode: .fit)
        .padding(.vertical, 7).rotationEffect(.degrees(-5))
    }
}

private struct JournalBackground: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduced
    var body: some View {
        let dark = scheme == .dark
        ZStack {
            Color(uiColor: .systemGroupedBackground)
            if !reduced && contrast == .standard {
                LinearGradient(colors: dark ? [Color(red: 0.05, green: 0.10, blue: 0.19),
                                              Color(red: 0.14, green: 0.16, blue: 0.34), .indigo] :
                                            [Color(red: 0.78, green: 0.91, blue: 1), .white, .cyan.opacity(0.42)],
                               startPoint: .top, endPoint: .bottomTrailing)
                Canvas { context, size in
                    let w = size.width, h = size.height
                    for i in 0..<3 {
                        let y = h * (0.48 + 0.12 * CGFloat(i))
                        var wave = Path()
                        wave.move(to: .init(x: 0, y: y))
                        wave.addCurve(to: .init(x: w, y: y - 0.32 * h),
                                      control1: .init(x: w * 0.32, y: y + 0.18 * h),
                                      control2: .init(x: w * 0.84, y: y - 0.23 * h))
                        wave.addLine(to: .init(x: w, y: h))
                        wave.addLine(to: .init(x: 0, y: h))
                        wave.closeSubpath()
                        context.fill(wave, with: .linearGradient(
                            Gradient(colors: [.cyan.opacity(0.32), .blue.opacity(0.05), .indigo.opacity(0.25)]),
                            startPoint: .init(x: w * 0.75, y: y - 0.19 * h), endPoint: .init(x: w * 0.88, y: h)))
                    }
                }
            }
        }.ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct OrbitCollectionExample: View {
    @State private var selected: FieldJournal?
    @State private var favorites = Set<String>()
    @State private var wide = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.dynamicTypeSize) private var type
    @Namespace private var transition

    private var tileWidth: CGFloat {
        if width == .regular { return wide ? 335 : 225 }
        return wide ? 255 : 152
    }

    var body: some View {
        NavigationStack {
            OrbitCollection(title: "Journals", items: FieldJournal.samples, minimumWidth: tileWidth) { item in
                let star = favorites.contains(item.id)
                OrbitObjectTile(title: item.title, detail: "\(item.notes) entries", open: { selected = item }) {
                    JournalArt(journal: item)
                } actions: {
                    Button(star ? "Remove favorite" : "Favorite", systemImage: star ? "star.slash" : "star") {
                        if star { favorites.remove(item.id) } else { favorites.insert(item.id) }
                    }
                }
                .overlay(alignment: .topLeading) {
                    if star {
                        Image(systemName: "star.fill").foregroundStyle(.orange).padding(14)
                            .allowsHitTesting(false).accessibilityLabel("Favorite")
                    }
                }
                .matchedTransitionSource(id: item.id, in: transition)
            }
            .background { JournalBackground() }
            .toolbar {
                if !type.isAccessibilitySize {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(wide ? "Compact tiles" : "Larger tiles", systemImage: wide ? "square.grid.2x2" : "rectangle.grid.1x2") {
                            withAnimation(reduced ? nil : .smooth(duration: 0.3)) { wide.toggle() }
                        }
                    }
                }
            }
            .sheet(item: $selected) { item in
                if reduced { detail(item) }
                else { detail(item).navigationTransition(.zoom(sourceID: item.id, in: transition)) }
            }
        }
    }

    private func detail(_ item: FieldJournal) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                JournalArt(journal: item).frame(height: 146)
                Text(item.title).font(.title2.bold())
                LabeledContent("Entries", value: "\(item.notes)").padding(16)
                    .orbitSurface(.reading, in: RoundedRectangle(cornerRadius: 18))
                Button { selected = nil } label: {
                    Text("Done").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                        .orbitSurface(.control, in: Capsule())
                }.buttonStyle(OrbitFeedback())
            }.padding(24)
        }.presentationDetents([.medium, .large])
    }
}

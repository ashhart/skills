import SwiftUI

// Use these selectively with OrbitSurfaces.swift. Keep unrelated state outside the animation.
enum OrbitMotion {
    case choose, disclose, reflow, swap

    func animation(reduced: Bool) -> Animation? {
        if reduced { return nil }
        switch self {
        case .choose: return .spring(duration: 0.39, bounce: 0.14)
        case .disclose: return .spring(duration: 0.31, bounce: 0.10)
        case .reflow: return .smooth(duration: 0.36)
        case .swap: return .smooth(duration: 0.23)
        }
    }
}

private struct OrbitDestination<ID: Hashable>: ViewModifier {
    let source: ID?
    let space: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduced

    @ViewBuilder func body(content: Content) -> some View {
        if let source, !reduced {
            content.navigationTransition(.zoom(sourceID: source, in: space))
        } else {
            content
        }
    }
}

extension View {
    // Pair with matchedTransitionSource on the visible source, and pass nil for a deep link.
    func orbitDestination<ID: Hashable>(from source: ID?, in space: Namespace.ID) -> some View {
        modifier(OrbitDestination(source: source, space: space))
    }
}

struct OrbitChoiceStrip<Value: Hashable>: View {
    let title: String
    let values: [Value]
    @Binding var selection: Value
    let name: (Value) -> String
    @Namespace private var indicator
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ViewThatFits(in: .horizontal) {
            choices.fixedSize(horizontal: true, vertical: false)
            Menu {
                Picker(title, selection: $selection) {
                    ForEach(values, id: \.self) { value in Text(name(value)).tag(value) }
                }
            } label: {
                Label(name(selection), systemImage: "chevron.up.chevron.down")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 15).frame(minHeight: 44)
                    .orbitSurface(.control, in: Capsule())
            }.accessibilityLabel(title).accessibilityValue(name(selection))
        }
    }

    private var choices: some View {
        HStack(spacing: 0) {
            ForEach(values, id: \.self) { value in
                let selected = selection == value
                Button {
                    guard !selected else { return }
                    selection = value
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark").opacity(selected ? 1 : 0)
                            .transaction { $0.animation = nil }.accessibilityHidden(true)
                        Text(name(value)).lineLimit(1)
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 11).frame(minWidth: 44, minHeight: 44)
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                    .contentShape(Capsule())
                    .background {
                        if selected {
                            Capsule().fill(Color.primary.opacity(contrast == .increased ? 0.18 : 0.11))
                                .matchedGeometryEffect(id: "selection", in: indicator)
                                .allowsHitTesting(false)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(OrbitMotion.choose.animation(reduced: reduced), value: selection)
        .padding(4)
        .orbitSurface(.control, in: Capsule(), interactive: false)
        .accessibilityElement(children: .contain).accessibilityLabel(title)
    }
}

struct OrbitToolAction: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let run: () -> Void
}

struct OrbitActionCluster: View {
    @Binding var expanded: Bool
    let actions: [OrbitToolAction]
    @Namespace private var group
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder var body: some View {
        if !actions.isEmpty {
            ViewThatFits(in: .horizontal) {
                cluster.frame(minWidth: 46 + 56 * CGFloat(actions.count), alignment: .trailing)
                    .fixedSize(horizontal: true, vertical: false)
                Menu {
                    ForEach(actions) { action in
                        Button(action.name, systemImage: action.symbol) {
                            expanded = false
                            action.run()
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 46, height: 46)
                        .orbitSurface(.control, in: Circle())
                }
                .accessibilityLabel("Actions")
            }
        }
    }

    @ViewBuilder private var cluster: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *), !reduced && !opaque && contrast == .standard {
            GlassEffectContainer(spacing: 10) { tools }
        } else {
            tools
        }
        #else
        tools
        #endif
    }

    private var tools: some View {
        HStack(spacing: 10) {
            if expanded {
                ForEach(actions) { action in
                    Button {
                        setExpanded(false)
                        action.run()
                    } label: { glyph(action.symbol, id: "tool." + action.id) }
                    .accessibilityLabel(action.name)
                }
            }
            Button { setExpanded(!expanded) } label: {
                glyph(expanded ? "xmark" : "ellipsis", id: "toggle")
            }
            .accessibilityLabel(expanded ? "Close actions" : "Show actions")
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func glyph(_ symbol: String, id: String) -> some View {
        let label = Image(systemName: symbol)
            .font(.body.weight(.medium)).frame(width: 46, height: 46)
            .orbitSurface(.control, in: Circle())
        #if compiler(>=6.2)
        if #available(iOS 26, *), !reduced && !opaque && contrast == .standard {
            label.glassEffectID(id, in: group).glassEffectTransition(.matchedGeometry)
        } else { label }
        #else
        label
        #endif
    }

    private func setExpanded(_ newValue: Bool) {
        withAnimation(OrbitMotion.disclose.animation(reduced: reduced)) { expanded = newValue }
    }
}

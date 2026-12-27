import SwiftUI

// iOS and iPadOS 18+. Adopt individual pieces alongside the host's design tokens.
enum OrbitSurfaceRole {
    case object
    case control
    case reading
}

enum OrbitGlassWeight {
    case regular
    case clear
}

private struct OrbitSurfaceStyle<S: InsettableShape>: ViewModifier {
    let shape: S
    let role: OrbitSurfaceRole
    let tint: Color?
    let weight: OrbitGlassWeight
    let interactive: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.isEnabled) private var enabled

    private var solid: Bool { reduceTransparency || contrast == .increased }
    private var surface: Color { Color(uiColor: .secondarySystemGroupedBackground) }

    func body(content: Content) -> some View {
        Group {
            if solid {
                content.background(tint ?? surface, in: shape)
                    .overlay { edge(.primary.opacity(0.24)) }
            } else if role == .reading {
                content.background(surface.opacity(scheme == .dark ? 0.84 : 0.74), in: shape)
                    .overlay { edge(.white.opacity(scheme == .dark ? 0.08 : 0.46)) }
            } else if role == .object {
                transparent(content)
                    .overlay {
                        shape.strokeBorder(
                            LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.23 : 0.76),
                                                    .white.opacity(0.02), .white.opacity(0.24)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8
                        ).allowsHitTesting(false)
                    }
            } else {
                transparent(content)
            }
        }
        .contentShape(shape)
    }

    private func edge(_ color: Color) -> some View {
        shape.strokeBorder(color, lineWidth: 0.8).allowsHitTesting(false)
    }

    @ViewBuilder private func transparent(_ content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            let glass: Glass = weight == .clear ? .clear : .regular
            content.glassEffect(glass.tint(tint).interactive(interactive && enabled), in: shape)
                .background {
                    if weight == .clear && role == .object {
                        let scrim = scheme == .dark ? Color.black : Color.white
                        LinearGradient(colors: [scrim.opacity(0.14), scrim.opacity(0.24), scrim.opacity(0.53)],
                                       startPoint: .top, endPoint: .bottom)
                            .clipShape(shape).allowsHitTesting(false)
                    }
                }
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content.background(.thinMaterial, in: shape)
            .background((tint ?? .clear).opacity(0.7), in: shape)
            .overlay { if role == .control { edge(.white.opacity(scheme == .dark ? 0.20 : 0.39)) } }
    }
}

extension View {
    func orbitSurface<S: InsettableShape>(_ role: OrbitSurfaceRole, in shape: S, tint: Color? = nil,
                                           weight: OrbitGlassWeight = .regular, interactive: Bool? = nil) -> some View {
        modifier(OrbitSurfaceStyle(shape: shape, role: role, tint: tint, weight: weight,
                                   interactive: interactive ?? (role == .control)))
    }
}

// Place this once behind the collection. Supply original artwork sized for the actual viewport.
struct OrbitArtworkBackdrop<Artwork: View>: View {
    var quiet = false
    @ViewBuilder let artwork: () -> Artwork
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
            if !opaque && contrast == .standard {
                GeometryReader { proxy in
                    artwork()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .overlay {
                            LinearGradient(colors: [(scheme == .dark ? Color.black : Color.white).opacity(0.60),
                                                    .clear, .clear], startPoint: .top, endPoint: .bottom)
                        }
                }.opacity(quiet ? 0.23 : 0.88)
            }
        }.ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct OrbitFeedback: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduced && configuration.isPressed ? 0.966 : 1)
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.45)
            .animation(reduced ? nil : .spring(duration: 0.27, bounce: 0.22), value: configuration.isPressed)
    }
}

struct OrbitCollection<Item: Identifiable, Cell: View>: View {
    let title: String
    let items: [Item]
    var minimumWidth: CGFloat = 156
    @ViewBuilder let cell: (Item) -> Cell
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.horizontalSizeClass) private var width

    private var compact: Bool { width != .regular }

    var body: some View {
        VStack(spacing: 0) {
            if compact {
                Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 5)
            }
            ScrollView {
                if type.isAccessibilitySize {
                    LazyVStack(spacing: 10) { ForEach(items, content: cell) }
                        .frame(maxWidth: 680).frame(maxWidth: .infinity)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: 12)], spacing: 12) {
                        ForEach(items, content: cell)
                    }
                    .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 36)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navigationTitle(compact ? "" : title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}

struct OrbitObjectTile<Artwork: View, Actions: View>: View {
    let title: String
    let detail: String
    let open: () -> Void
    var weight: OrbitGlassWeight = .regular
    @ViewBuilder let artwork: () -> Artwork
    @ViewBuilder let actions: () -> Actions
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorScheme) private var scheme

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 23, style: .continuous) }

    private var label: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.callout.weight(.semibold)).lineLimit(type.isAccessibilitySize ? nil : 2)
            Text(detail).font(.caption).foregroundStyle(.primary.opacity(0.76))
                .lineLimit(type.isAccessibilitySize ? nil : 2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
    }

    private var object: some View {
        artwork().shadow(color: .black.opacity(scheme == .dark ? 0.24 : 0.12), radius: 4, y: 4)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var contents: some View {
        if type.isAccessibilitySize {
            HStack(spacing: 12) {
                object.frame(width: 58, height: 72)
                label
            }.padding(.leading, 14).padding(.trailing, 52).padding(.vertical, 14)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Color.clear.aspectRatio(1.62, contentMode: .fit)
                    .overlay { object.padding(.horizontal, 12) }
                    .padding(.top, 9)
                label.padding(.leading, 14).padding(.trailing, 46).padding(.bottom, 13)
            }
        }
    }

    var body: some View {
        ZStack(alignment: type.isAccessibilitySize ? .trailing : .bottomTrailing) {
            Button(action: open) {
                contents
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(shape)
                    .orbitSurface(.object, in: shape, weight: weight, interactive: true)
                    .contentShape(.contextMenuPreview, shape)
            }
            .buttonStyle(OrbitFeedback())
            .accessibilityLabel(title).accessibilityValue(detail)
            Menu(content: actions) {
                Image(systemName: "ellipsis").font(.body.weight(.semibold)).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(.trailing, 3).padding(.bottom, type.isAccessibilitySize ? 0 : 9)
            .accessibilityLabel("Actions for \(title)")
        }
    }
}

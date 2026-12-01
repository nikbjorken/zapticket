import SwiftUI
import ZapTicketCore

/// Drives the appear/disappear animation from the panel controller.
@MainActor
final class PresentationState: ObservableObject {
    @Published var visible = false
}

struct LauncherView: View {
    @ObservedObject var model: LauncherModel
    @ObservedObject var presentation: PresentationState
    @Namespace private var selectionNS
    @Environment(\.colorScheme) private var colorScheme

    static let width: CGFloat = 680
    /// Transparent space around the card so its soft shadow isn't cut off by the
    /// panel's edges (visible on bright backgrounds). Covers the shadow's blur plus offset.
    static let shadowMargin: CGFloat = 72
    static let shadowRadius: CGFloat = 28
    static let shadowOffset: CGFloat = 14
    private let cornerRadius: CGFloat = 22

    var body: some View {
        VStack(spacing: 0) {
            card
                .scaleEffect(presentation.visible ? 1 : 0.96, anchor: .top)
                .opacity(presentation.visible ? 1 : 0)
                .offset(y: presentation.visible ? 0 : -6)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, Self.shadowMargin)
        .contentShape(Rectangle())
        .onTapGesture { model.dismiss() }
    }

    // MARK: Card

    private var card: some View {
        VStack(spacing: 0) {
            inputRow
            if model.isCreating && !model.images.isEmpty {
                imageStrip
            }
            if showsBody {
                Divider().opacity(0.6)
                if !model.rows.isEmpty { results }
                footer
            }
        }
        .frame(width: Self.width)
        .modifier(GlassCard(cornerRadius: cornerRadius))
        .shadow(color: .black.opacity(0.28), radius: Self.shadowRadius, y: Self.shadowOffset)
        // Shake when a command can't run: 0 → -6 → +5 → 0 pt over 0.22 s, linear,
        // matching bump() on the landing page.
        .keyframeAnimator(initialValue: CGFloat(0), trigger: model.shakeCount) { content, x in
            content.offset(x: x)
        } keyframes: { _ in
            LinearKeyframe(CGFloat(-6), duration: 0.22 / 3)
            LinearKeyframe(CGFloat(5), duration: 0.22 / 3)
            LinearKeyframe(CGFloat(0), duration: 0.22 / 3)
        }
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
        .onTapGesture {} // swallow taps so they don't dismiss
        .animation(.snappy(duration: 0.18), value: model.rows.map(\.id))
        .animation(.snappy(duration: 0.18), value: showsBody)
    }

    private var showsBody: Bool {
        !model.rows.isEmpty || model.hint != nil || model.error != nil
    }

    private var inputRow: some View {
        HStack(alignment: model.usesEditor ? .top : .center, spacing: 12) {
            Image(systemName: modeSymbol)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(modeTint)
                .frame(width: 26, height: model.usesEditor ? 52 : nil)
                .contentTransition(.symbolEffect(.replace.downUp))
                .animation(.snappy(duration: 0.2), value: modeSymbol)

            CommandField(model: model)
                .frame(height: model.editorHeight)

            if model.isLoading {
                ProgressView().controlSize(.small).transition(.opacity)
                    .frame(height: model.usesEditor ? 52 : nil)
            } else if !model.ghost.isEmpty && !model.usesEditor {
                KeyCap("⇥").transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .frame(height: model.editorHeight)
        .animation(.snappy(duration: 0.16), value: model.editorHeight)
        .animation(.easeOut(duration: 0.12), value: model.isLoading)
    }

    /// Thumbnails of images pasted into a new issue.
    private var imageStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(model.images) { image in
                    ZStack(alignment: .topTrailing) {
                        Image(nsImage: image.thumbnail)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 72, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                            .help(image.filename)
                        Button { model.removeImage(image.id) } label: {
                            Image(systemName: "xmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .black.opacity(0.6))
                                .font(.system(size: 15))
                        }
                        .buttonStyle(.plain)
                        .offset(x: 5, y: -5)
                    }
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 58)
            .padding(.top, 6)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.never)
        .animation(.snappy(duration: 0.18), value: model.images.map(\.id))
    }

    private var modeSymbol: String {
        switch model.command {
        case .empty, .completingProject, .unknownProject: return "bolt.fill"
        case .openIssue: return "number"
        case .globalSearch, .projectSearch: return "magnifyingglass"
        case .project: return "folder.fill"
        case .createIssue: return "plus.circle.fill"
        case .custom: return "link"
        }
    }

    /// The landing page's highlight gradient (yellow → amber → orange), with the
    /// slightly deeper yellow start it uses in light mode so the bolt holds up on white.
    private var boltGradient: LinearGradient {
        let start = colorScheme == .dark ? Color(red: 1.0, green: 0.894, blue: 0.361)    // #FFE45C
                                         : Color(red: 0.961, green: 0.812, blue: 0.239)  // #F5CF3D
        return LinearGradient(
            stops: [
                .init(color: start, location: 0),
                .init(color: Color(red: 1.0, green: 0.698, blue: 0.118), location: 0.4),   // #FFB21E
                .init(color: Color(red: 1.0, green: 0.478, blue: 0.0), location: 0.8),     // #FF7A00
            ],
            // The 26 pt slot is wider than the bolt, so span just the glyph, top-left → bottom-right
            // (like the bolt in the app icon), so the yellow start actually shows.
            startPoint: UnitPoint(x: 0.3, y: 0.12), endPoint: UnitPoint(x: 0.7, y: 0.95))
    }

    private var modeTint: some ShapeStyle {
        switch model.command {
        case .createIssue: return AnyShapeStyle(Color.green)
        case .custom: return AnyShapeStyle(Color.accentColor)
        case .empty, .completingProject, .unknownProject: return AnyShapeStyle(boltGradient)
        default: return AnyShapeStyle(.secondary)
        }
    }

    // MARK: Results

    private var results: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                        RowView(row: row, selected: index == model.selection)
                            .background {
                                if index == model.selection {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.22))
                                        .matchedGeometryEffect(id: "selection", in: selectionNS)
                                }
                            }
                            .contentShape(Rectangle())
                            .onContinuousHover { phase in
                                if case .active = phase { model.hover(index) }   // only after real pointer movement
                            }
                            .onTapGesture { model.activate(index) }
                            .id(row.id)
                            .transition(.opacity)
                    }
                }
                .padding(8)
            }
            .scrollIndicators(.never)
            .frame(maxHeight: min(CGFloat(model.rows.count) * 46 + 16, 400))
            .animation(.snappy(duration: 0.14), value: model.selection)
            .onChange(of: model.selection) { _, new in
                if let id = model.rows[safe: new]?.id { proxy.scrollTo(id) }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if let error = model.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            } else if let hint = model.hint {
                Text(hint).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if !model.rows.isEmpty {
                HStack(spacing: 4) { KeyCap("↑"); KeyCap("↓") }
                HStack(spacing: 4) { KeyCap("↩"); Text(enterLabel).foregroundStyle(.secondary) }
            }
        }
        .font(.system(size: 11.5))
        .lineLimit(1)
        .padding(.horizontal, 16)
        .frame(height: 32)
        .background(.primary.opacity(0.03))
    }

    private var enterLabel: String {
        switch model.rows[safe: model.selection]?.kind {
        case .project: return "Complete"
        case .custom(let c): return c.takesQuery ? "Complete" : "Open"
        case .action: return model.command.isCreate ? "Create" : "Open"
        default: return "Open"
        }
    }
}

private extension Command {
    var isCreate: Bool { if case .createIssue = self { return true }; return false }
}

// MARK: Rows

private struct RowView: View {
    let row: LauncherRow
    let selected: Bool

    var body: some View {
        HStack(spacing: 12) {
            switch row.kind {
            case .project(let p):
                ProjectBadge(project: p)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.shortName).font(.system(size: 14, weight: .semibold))
                    Text(p.name).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                if selected { KeyCap("⇥") }

            case .custom(let c):
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.accentColor.gradient)
                    .frame(width: 28, height: 28)
                    .overlay {
                        Image(systemName: "link").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                    }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(c.displayTitle).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        if c.displayTitle != c.keyword {
                            Text(c.keyword).font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                        }
                    }
                    Text(c.displayURL(base: AppSettings.shared.baseURL))
                        .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if selected { KeyCap(c.takesQuery ? "⇥" : "↩") }

            case .action(let a):
                Image(systemName: a.symbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(a.enabled ? Color.accentColor : .secondary)
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(a.title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                    if let s = a.subtitle {
                        Text(s).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .opacity(a.enabled ? 1 : 0.55)
                Spacer()
                if selected && a.enabled { KeyCap("↩") }

            case .issue(let i):
                Image(systemName: i.isResolved ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.system(size: 14))
                    .foregroundStyle(i.isResolved ? Color.green : Color.secondary)
                    .frame(width: 28, height: 28)
                Text(i.idReadable)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 84, alignment: .leading)
                Text(i.summary ?? "")
                    .font(.system(size: 14))
                    .foregroundStyle(i.isResolved ? .secondary : .primary)
                    .strikethrough(i.isResolved, color: .secondary)
                    .lineLimit(1)
                Spacer()
                if selected { KeyCap("↩") }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
    }
}

private struct ProjectBadge: View {
    let project: ProjectRef

    var body: some View {
        let hue = Double(abs(project.shortName.hashValueStable) % 360) / 360
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(LinearGradient(
                colors: [Color(hue: hue, saturation: 0.55, brightness: 0.95),
                         Color(hue: hue, saturation: 0.7, brightness: 0.75)],
                startPoint: .top, endPoint: .bottom))
            .frame(width: 28, height: 28)
            .overlay {
                Text(String(project.shortName.prefix(2)))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
    }
}

private extension String {
    /// Swift's hashValue is randomised per launch; we want stable badge colours.
    var hashValueStable: Int {
        unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) }
    }
}

struct KeyCap: View {
    let label: String
    init(_ label: String) { self.label = label }

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
            .frame(minWidth: 18, minHeight: 18)
            .padding(.horizontal, 3)
            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

// MARK: Background

private struct GlassCard: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            content
                .clipShape(shape)
                .glassEffect(.regular, in: shape)
        } else {
            content
                .background(VisualEffectBackground().clipShape(shape))
                .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 1))
                .clipShape(shape)
        }
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

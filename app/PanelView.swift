import SwiftUI
import UniformTypeIdentifiers

/// Where each row is, so the preview can grow out of the hovered one.
private struct RowBounds: PreferenceKey {
    static let defaultValue: [UUID: Anchor<CGRect>] = [:]
    static func reduce(value: inout [UUID: Anchor<CGRect>], nextValue: () -> [UUID: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

@MainActor
final class Selection: ObservableObject {
    @Published var index = 0
    /// Bumped when the keyboard moves the selection, so the list follows it.
    @Published var scrollRequest = 0
}

struct PanelView: View {
    static let width: CGFloat = 360
    /// Clear space to the left of the glass, where image previews open.
    static let previewSpace: CGFloat = 350
    @ObservedObject var history: History
    @ObservedObject var selection: Selection
    let pick: (Clip) -> Void
    let quit: () -> Void

    @State private var mouse = NSPoint.zero
    @State private var preview: UUID?
    @State private var previewTimer: Task<Void, Never>?
    @State private var dismissTimer: Task<Void, Never>?
    @State private var pending: UUID?
    private let rowHeight: CGFloat = 48

    var body: some View {
        VStack(spacing: 6) {
            if history.clips.isEmpty {
                Text("Copy something and it shows up here.")
                    .foregroundStyle(.secondary)
                    .frame(height: 80)
            } else {
                list
            }
            Divider()
            footer
        }
        .padding(8)
        .frame(width: Self.width)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18))
        // The window is a fixed size; the glass only covers what's needed.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .overlayPreferenceValue(RowBounds.self) { bounds in
            GeometryReader { window in
                if let id = preview, let anchor = bounds[id],
                   let clip = history.clips.first(where: { $0.id == id }) {
                    if let image = picture(clip) {
                        imageCard(image, row: window[anchor], window: window.size)
                    } else if let text = longText(clip) {
                        textCard(text, row: window[anchor], window: window.size)
                    }
                }
            }
        }
        // Moving by keyboard, reopening or changing the list dismisses it.
        .onChange(of: selection.scrollRequest) { endPreview() }
        .onChange(of: history.clips) { endPreview() }
    }

    // MARK: Hover preview

    /// The full image for a copied picture or image file; nil for anything else.
    private func picture(_ clip: Clip) -> NSImage? {
        if let file = clip.files.first {
            let isImage = UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) == true
            return isImage ? NSImage(contentsOf: file) : nil
        }
        return clip.text == nil ? clip.imageData.flatMap { NSImage(data: $0) } : nil
    }

    /// The whole text, but only when the row can't show all of it.
    private func longText(_ clip: Clip) -> String? {
        guard clip.files.isEmpty, let raw = clip.text else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let cut = text.contains(where: \.isNewline) || text.count > 300
            || (text as NSString).size(withAttributes: [.font: font]).width > 270
        guard cut else { return nil }
        // Laying out megabytes of text would freeze the panel.
        return text.count > 20_000 ? String(text.prefix(20_000)) + "\n\n… (preview cut off here)" : text
    }

    private func imageCard(_ image: NSImage, row: CGRect, window: CGSize) -> some View {
        let scale = min((Self.previewSpace - 22) / max(image.size.width, 1), 400 / max(image.size.height, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return card(size: size, row: row, window: window) {
            Image(nsImage: image)
                .resizable()
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func textCard(_ text: String, row: CGRect, window: CGSize) -> some View {
        let width = Self.previewSpace - 22
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let needed = (text as NSString).boundingRect(
            with: CGSize(width: width - 8, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin], attributes: [.font: font]).height
        return card(size: CGSize(width: width, height: min(ceil(needed) + 8, 400)), row: row, window: window) {
            ScrollView {
                Text(text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
            }
        }
    }

    /// A preview box to the left of the panel, level with its row.
    private func card(size: CGSize, row: CGRect, window: CGSize,
                      @ViewBuilder content: () -> some View) -> some View {
        let width = size.width + 16
        let height = size.height + 16
        let edge = window.width - Self.width
        let x = edge - 6 - width / 2
        let y = min(max(row.midY - height / 2, 0), window.height - height)
        return content()
            .frame(width: size.width, height: size.height)
            .padding(8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
            // Moving onto the box keeps it open, so long text can be scrolled.
            .onHover { inside in
                if inside { dismissTimer?.cancel() } else { dismissSoon() }
            }
            .position(x: x, y: y + height / 2)
            .transition(.scale(scale: 0.6, anchor: UnitPoint(x: edge / window.width, y: row.midY / window.height))
                .combined(with: .opacity))
    }

    private func hover(_ id: UUID, _ inside: Bool) {
        if inside {
            dismissTimer?.cancel()
            guard preview != id else { return }
            endPreview()
            pending = id
            previewTimer = Task {
                try? await Task.sleep(for: .seconds(0.9))
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.3)) { preview = id }
            }
        } else {
            // The next row's "enter" can arrive before this row's "exit".
            if pending == id { previewTimer?.cancel() }
            if preview == id { dismissSoon() }
        }
    }

    /// A short grace period to cross the gap between a row and its preview.
    private func dismissSoon() {
        dismissTimer?.cancel()
        dismissTimer = Task {
            try? await Task.sleep(for: .seconds(0.25))
            guard !Task.isCancelled else { return }
            endPreview()
        }
    }

    private func endPreview() {
        previewTimer?.cancel()
        dismissTimer?.cancel()
        pending = nil
        withAnimation(.smooth(duration: 0.2)) { preview = nil }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(Array(history.clips.enumerated()), id: \.element.id) { index, clip in
                        row(index, clip)
                    }
                }
            }
            .frame(height: min(CGFloat(history.clips.count) * (rowHeight + 2) - 2, 498))
            .onChange(of: selection.scrollRequest) {
                if history.clips.indices.contains(selection.index) {
                    proxy.scrollTo(history.clips[selection.index].id)
                }
            }
        }
    }

    private func row(_ index: Int, _ clip: Clip) -> some View {
        Button { endPreview(); pick(clip) } label: {
            HStack(spacing: 10) {
                thumbnail(clip)
                Text(clip.title).lineLimit(1)
                Spacer(minLength: 0)
                Text(index < 9 ? "\(index + 1)" : "")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .frame(height: rowHeight)
            .background(Color.primary.opacity(index == selection.index ? 0.12 : 0),
                        in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(clip.id)
        .anchorPreference(key: RowBounds.self, value: .bounds) { [clip.id: $0] }
        .onHover { hover(clip.id, $0) }
        // Only a real mouse move selects, not rows scrolling under the pointer.
        .onContinuousHover { phase in
            guard case .active = phase, NSEvent.mouseLocation != mouse else { return }
            mouse = NSEvent.mouseLocation
            selection.index = index
        }
    }

    @ViewBuilder private func thumbnail(_ clip: Clip) -> some View {
        if let file = clip.files.first {
            Image(nsImage: NSWorkspace.shared.icon(forFile: file.path))
                .resizable().frame(width: 32, height: 32)
        } else if clip.text == nil, let data = clip.imageData ?? clip.data(.pdf),
                  let image = NSImage(data: data) {
            Image(nsImage: image)
                .resizable().scaledToFill()
                .frame(width: 56, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    private var footer: some View {
        HStack {
            Text("\(min(selection.index + 1, history.clips.count)) of \(history.clips.count)")
                .monospacedDigit()
            Spacer()
            Menu {
                Toggle("Open at login",
                       isOn: Binding(get: { LoginItem.isOn }, set: { LoginItem.set($0) }))
                Button("Clear history") { history.clear() }
                Button("Quit CopyTrain", action: quit)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
    }
}

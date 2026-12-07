import SwiftUI

@MainActor
final class Selection: ObservableObject {
    @Published var index = 0
    /// Bumped when the keyboard moves the selection, so the list follows it.
    @Published var scrollRequest = 0
}

struct PanelView: View {
    @ObservedObject var history: History
    @ObservedObject var selection: Selection
    let pick: (Clip) -> Void
    let quit: () -> Void

    @State private var mouse = NSPoint.zero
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
        .frame(width: 360)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18))
        // The window is a fixed size; the glass only covers what's needed.
        .frame(maxHeight: .infinity, alignment: .top)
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
        Button { pick(clip) } label: {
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

import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A borderless panel that takes typing without taking over from the app in use.
final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@main
@MainActor
final class CopyTrain: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let history = History(
        pasteboard: .general,
        file: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CopyTrain/history.plist"))
    private let selection = Selection()
    private var statusItem: NSStatusItem!
    private var panel: KeyPanel!
    private var keyMonitor: Any?
    private var hotKey: EventHotKeyRef?

    static func main() {
        let app = NSApplication.shared
        let delegate = CopyTrain()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)  // menu bar only, no Dock icon
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = menuBarIcon()
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)

        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: PanelView.previewSpace + PanelView.width, height: 560),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // The window is taller than the glass and its content changes size, which
        // leaves the system's cached shadow outline hanging below the panel.
        panel.hasShadow = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: PanelView(
            history: history, selection: selection,
            pick: { [weak self] in self?.pick($0) },
            quit: { NSApp.terminate(nil) }))

        Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [history] _ in
            MainActor.assumeIsolated { history.check() }
        }
        registerHotKey()
        LoginItem.applyAtLaunch()
        // Make the saved thumbnails now, so the first open isn't the slow one.
        DispatchQueue.main.async { [history] in
            history.clips.forEach { _ = RowCache.shared.row($0) }
        }
    }

    // MARK: Opening and closing

    @objc func toggle() {
        panel.isVisible ? close() : open()
    }

    private func open() {
        history.check()
        selection.index = 0
        selection.scrollRequest += 1

        // The glass sits under the menu bar icon, kept on screen with room on
        // its left for previews. The window starts that much further left.
        if let button = statusItem.button, let window = button.window, let screen = window.screen {
            let icon = window.frame
            let x = min(max(icon.midX - PanelView.width / 2,
                            screen.visibleFrame.minX + PanelView.previewSpace + 8),
                        screen.visibleFrame.maxX - PanelView.width - 8)
            panel.setFrameTopLeftPoint(NSPoint(x: x - PanelView.previewSpace, y: icon.minY - 4))
        }
        panel.makeKeyAndOrderFront(nil)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let handled = MainActor.assumeIsolated { self?.handle(event) == true }
            return handled ? nil : event
        }
    }

    private func close() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        panel.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        // Clicking the menu bar icon is handled by toggle().
        if NSApp.currentEvent?.window !== statusItem.button?.window { close() }
    }

    private func pick(_ clip: Clip) {
        history.copy(clip)
        close()
    }

    // MARK: Keyboard

    private func handle(_ event: NSEvent) -> Bool {
        let clips = history.clips
        let selected = clips.indices.contains(selection.index) ? clips[selection.index] : nil
        switch Int(event.keyCode) {
        case kVK_Escape:
            close()
        case kVK_UpArrow, kVK_DownArrow:
            let step = Int(event.keyCode) == kVK_DownArrow ? 1 : -1
            selection.index = max(0, min(clips.count - 1, selection.index + step))
            selection.scrollRequest += 1
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if let selected { pick(selected) }
        case kVK_Delete:
            if let selected {
                history.remove(selected)
                selection.index = max(0, min(selection.index, history.clips.count - 1))
            }
        default:
            guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                  let number = event.charactersIgnoringModifiers.flatMap({ Int($0) }),
                  number >= 1, number <= min(9, clips.count)
            else { return false }
            pick(clips[number - 1])
        }
        return true
    }

    // MARK: ⌘⇧C from anywhere

    // Carbon hot keys are still the way to do this without asking for
    // Accessibility or Input Monitoring permission.
    private func registerHotKey() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                  eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            let app = Unmanaged<CopyTrain>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { app.toggle() }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), nil)

        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_C), UInt32(cmdKey | shiftKey),
            EventHotKeyID(signature: 0x43545243, id: 1),
            GetApplicationEventTarget(), 0, &hotKey)
        NSLog(status == noErr ? "CopyTrain: shortcut ready" : "CopyTrain: shortcut failed (\(status))")
    }
}

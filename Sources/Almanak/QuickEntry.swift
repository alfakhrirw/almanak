import AlmanakCore
import AppKit
import SwiftUI

/// The floating entry window, opened from anywhere with a global shortcut.
@MainActor
final class QuickEntryPanel: NSPanel, NSWindowDelegate {
    private static var current: QuickEntryPanel?

    static func toggle() {
        if let current { current.close(); return }
        let panel = QuickEntryPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 230),
            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.title = "New Event or Task"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { panel.standardWindowButton(button)?.isHidden = true }
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = panel
        let view = QuickEntryView { [weak panel] in panel?.close() }.environment(AppModel.shared)
        let host = NSHostingView(rootView: view)
        // Keeps the window at its own size instead of adding room for the hidden title bar.
        host.sizingOptions = []
        panel.contentView = host
        panel.setFrame(NSRect(x: 0, y: 0, width: 520, height: 230), display: false)
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: screen.midX - 260, y: screen.maxY - screen.height * 0.2))
        }
        current = panel
        panel.makeKeyAndOrderFront(nil)
        // The text field exists only after the first layout, so SwiftUI focus set on appear comes too early.
        panel.contentView?.layoutSubtreeIfNeeded()
        DispatchQueue.main.async { [weak panel] in
            guard let panel, let field = panel.contentView?.firstDescendant(NSTextField.self) else { return }
            panel.makeFirstResponder(field)
        }
    }

    override var canBecomeKey: Bool { true }

    func windowWillClose(_ notification: Notification) { Self.current = nil }

    func windowDidResignKey(_ notification: Notification) {
        // Keep the window while its error message is on screen.
        if AppModel.shared.errorMessage == nil { close() }
    }
}

struct QuickEntryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let close: () -> Void
    @State private var text = ""

    var body: some View {
        let entry = model.parse(text)
        let canAdd = entry.title.nonEmpty != nil
        VStack(alignment: .leading, spacing: 12) {
            Text("New event or task").font(.callout).foregroundStyle(.quiet)
            TextField("New event or task", text: $text, prompt: Text("Makan siang dengan Sam besok jam 1 di Senopati"))
                .textFieldStyle(.plain).font(.title2)
                .onSubmit { add(entry) }
            Divider()
            if canAdd { EntryPreview(entry: entry) } else {
                Text("Type in English or Indonesian. Start with “todo” or “ingatkan” for a task, and use /name to pick a calendar.")
                    .foregroundStyle(.quiet).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack {
                if let error = model.errorMessage { Text(error).foregroundStyle(.problem).lineLimit(2) }
                Spacer()
                Button("Edit Details") { edit(entry) }.keyboardShortcut("e").help("Open the full editor (⌘E)")
                Button(entry.kind == .event ? "Add Event" : "Add Task") { add(entry) }.keyboardShortcut(.defaultAction).disabled(!canAdd)
            }
        }
        .padding(20)
        .frame(width: 520, height: 230)
        .ignoresSafeArea()
        .onAppear { model.errorMessage = nil }
        .onExitCommand(perform: close)
    }

    private func add(_ entry: ParsedEntry) {
        guard entry.title.nonEmpty != nil else { return }
        if model.add(entry) { close() }
    }

    private func edit(_ entry: ParsedEntry) {
        let item = model.editorItem(entry)
        close()
        AppDelegate.showMainWindow()
        model.editor = item
    }
}

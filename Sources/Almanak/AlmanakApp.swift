import AlmanakCore
import Carbon.HIToolbox
import SwiftUI

@main
struct AlmanakApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared

    var body: some Scene {
        Window("Almanak", id: "main") {
            MainView().environment(model).background { WindowOpener() }
        }
        .defaultSize(width: 1180, height: 780)
        .commands { AppCommands(model: model) }

        Window("Offer Times", id: "availability") { AvailabilityView().environment(model) }
            .defaultSize(width: 760, height: 600)

        Settings { SettingsView().environment(model) }

        MenuBarExtra { MenuBarView().environment(model) } label: { MenuBarLabel(model: model) }
            .menuBarExtraStyle(.window)
    }
}

/// Lets code outside a view, such as a global shortcut, reopen the main window.
private struct WindowOpener: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View { Color.clear.onAppear { AppDelegate.openMain = { openWindow(id: "main") } } }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static var openMain: (() -> Void)?

    static func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        openMain?()
    }

    @discardableResult
    static func updateHotKeys() -> Bool {
        guard AppModel.shared.defaults.bool(forKey: Keys.shortcuts) else { HotKeys.unregister(); return true }
        return HotKeys.register([
            (kVK_ANSI_N, { QuickEntryPanel.toggle() }),
            (kVK_ANSI_J, { AppModel.shared.nextMeeting.map(AppModel.shared.join) }),
        ])
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.updateHotKeys()
        #if DEBUG
        SelfCheck.startIfAsked()
        #endif
    }

    func applicationDidBecomeActive(_ notification: Notification) { AppModel.shared.refresh() }

    // The menu bar item keeps working after the window closes.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

/// The menu contents are views because a menu built directly in `Commands` is not
/// refreshed when the model changes, which left items disabled after events loaded.
private struct AppCommands: Commands {
    @Bindable var model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) { NewItems(model: model) }
        CommandGroup(after: .textEditing) {
            Button("Find Events") { AppDelegate.showMainWindow(); model.isSearching = true }.keyboardShortcut("f")
        }
        CommandGroup(before: .sidebar) {
            Picker("View", selection: $model.mode) {
                ForEach(Array(ViewMode.allCases.enumerated()), id: \.element) { index, mode in
                    Text(mode.title).tag(mode).keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
            }
            .pickerStyle(.inline)
            Toggle("Tasks", isOn: $model.showsTasks).keyboardShortcut("t", modifiers: [.command, .option])
            Divider()
        }
        CommandMenu("Go") { GoItems(model: model) }
    }
}

private struct NewItems: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Quick Entry") { QuickEntryPanel.toggle() }.keyboardShortcut("n")
        Button("New Event…") { AppDelegate.showMainWindow(); model.newEvent() }.keyboardShortcut("n", modifiers: [.command, .shift]).disabled(model.eventAccess != .allowed)
        Button("New Task…") { AppDelegate.showMainWindow(); model.newTask() }.keyboardShortcut("n", modifiers: [.command, .option]).disabled(model.taskAccess != .allowed)
        Divider()
        Button("Offer Times…") { openWindow(id: "availability") }.keyboardShortcut("o", modifiers: [.command, .shift])
    }
}

private struct GoItems: View {
    let model: AppModel

    var body: some View {
        Button("Today") { model.goToToday() }.keyboardShortcut("t")
        Button("Previous") { model.step(-1) }.keyboardShortcut("[")
        Button("Next") { model.step(1) }.keyboardShortcut("]")
        Divider()
        Button("Join Next Call") { model.nextMeeting.map(model.join) }.keyboardShortcut("j", modifiers: [.command, .shift]).disabled(model.nextMeeting == nil)
        Divider()
        Button("All Calendars") { model.activeSetID = nil }.keyboardShortcut("0", modifiers: .control)
        ForEach(Array(model.sets.prefix(9).enumerated()), id: \.element.id) { index, set in
            Button(set.name) { model.activeSetID = set.id }.keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .control)
        }
    }
}

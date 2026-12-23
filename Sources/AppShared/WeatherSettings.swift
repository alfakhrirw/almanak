import SwiftUI
import WidgetKit

/// The rows that choose the city whose weather the widgets show.
struct WeatherSettings: View {
    @Environment(AppModel.self) private var model
    @State private var place: WeatherPlace?
    @State private var isChoosing = false

    var body: some View {
        Group {
            LabeledContent("City", value: place?.name ?? "None")
            Button(place == nil ? "Choose a City" : "Change City") { isChoosing = true }
                // On the button, not the group: a group gives every row its own sheet, and they close each other.
                .sheet(isPresented: $isChoosing) { CitySearch { save($0) } }
            if place != nil { Button("Turn Off Weather", role: .destructive) { save(nil) } }
            Text("Widgets show the weather there. Forecasts come from [Open-Meteo.com](https://open-meteo.com/). It is sent only the city you search for and choose, never your location or calendars.")
                .font(.callout).foregroundStyle(.quiet)
        }
        .onAppear { place = model.defaults.weatherPlace }
    }

    private func save(_ new: WeatherPlace?) {
        place = new
        if let new { model.defaults.set(try? JSONEncoder().encode(new), forKey: Keys.weatherPlace) } else { model.defaults.removeObject(forKey: Keys.weatherPlace) }
        if !model.isDemo { WidgetCenter.shared.reloadAllTimelines() }
    }
}

private struct CitySearch: View {
    private enum Phase { case start, searching, found([WeatherPlace]), nothing(String), failed }

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var phase = Phase.start
    @FocusState private var isFocused: Bool
    let choose: (WeatherPlace) -> Void

    var body: some View {
        #if os(macOS)
        VStack(alignment: .leading, spacing: 12) {
            field.textFieldStyle(.roundedBorder)
            results.frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack { Spacer(); Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction) }
        }
        .padding(20).frame(width: 380, height: 380)
        .modifier(Search(name: name, run: search))
        #else
        NavigationStack {
            VStack(spacing: 0) {
                field.padding(12).background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10)).padding()
                results.frame(maxHeight: .infinity)
            }
            .navigationTitle("Choose a City").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .modifier(Search(name: name, run: search))
        #endif
    }

    private var field: some View {
        HStack {
            Text("City").foregroundStyle(.quiet).accessibilityHidden(true)
            TextField("City", text: $name, prompt: Text("Type its name").foregroundStyle(.hint)).labelsHidden().accessibilityLabel("City").focused($isFocused).autocorrectionDisabled()
        }
        .onAppear { isFocused = true }
    }

    @ViewBuilder private var results: some View {
        switch phase {
        case .start: Color.clear
        case .searching: ProgressView("Searching")
        case .found(let places):
            List(places) { place in
                Button { choose(place); dismiss() } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name)
                        if !place.region.isEmpty { Text(place.region).font(.callout).foregroundStyle(.quiet) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
        case .nothing(let name): ContentUnavailableView("No city called “\(name)”", systemImage: "magnifyingglass", description: Text("Check the spelling, or try a larger city nearby.").foregroundStyle(.quiet))
        case .failed:
            ContentUnavailableView {
                Label("Could not search", systemImage: "wifi.slash")
            } description: { Text("Check your internet connection.").foregroundStyle(.quiet) } actions: { Button("Try Again") { Task { await search() } } }
        }
    }

    private func search() async {
        let wanted = name.trimmingCharacters(in: .whitespaces)
        guard wanted.count > 1 else { phase = .start; return }
        phase = .searching
        do {
            let places = try await WeatherService.search(wanted)
            if !Task.isCancelled { phase = places.isEmpty ? .nothing(wanted) : .found(places) }
        } catch {
            if !Task.isCancelled { phase = .failed }
        }
    }

    /// Searches shortly after the typing stops.
    private struct Search: ViewModifier {
        let name: String
        let run: () async -> Void
        func body(content: Content) -> some View {
            content.task(id: name) {
                try? await Task.sleep(for: .milliseconds(400))
                if !Task.isCancelled { await run() }
            }
        }
    }
}

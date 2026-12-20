import SwiftUI

struct SettingsView: View {
    var app: AppModel
    var body: some View {
        @Bindable var app = app
        NavigationStack {
            List {
                Section {
                    Picker("Distance", selection: $app.preferences.units) { Text("Miles").tag(Units.miles); Text("Kilometres").tag(Units.kilometres) }
                    Button("Show the welcome again") { app.go(.onboarding) }
                    Link("Permissions", destination: URL(string: UIApplication.openSettingsURLString)!)
                } footer: { Text("Understanding what you say: \(Assistant.engine).") }
                Section {
                    if app.runs.isEmpty { Text("No runs yet").foregroundStyle(.secondary) }
                    ForEach(app.runs) { run in
                        Button { app.go(.summary(run, demo: false)) } label: {
                            LabeledContent { Text("\(app.units.distance(run.metres)) \(app.units.short)").monospacedDigit() } label: {
                                Text(run.name); Text(run.start.formatted(date: .abbreviated, time: .shortened))
                            }
                        }
                    }
                    .onDelete { for i in $0 { app.delete(app.runs[i]) } }
                } header: { Text("Your runs") } footer: { Text("Everything stays on this phone. Deleting a run or the app removes it for good.") }
                Section { NavigationLink("Font licences") { ScrollView { Text(licences).font(.footnote).padding() } } }
            }
            .tint(Color.forest)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Back") { app.go(.ask) } } }
            .navigationTitle("Settings")
        }
        .preferredColorScheme(.light)
    }
    private var licences: String {
        ["Geist-OFL", "STIXTwoText-OFL"].compactMap { Bundle.main.url(forResource: $0, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } }.joined(separator: "\n\n\n")
    }
}

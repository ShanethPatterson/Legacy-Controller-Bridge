import DCommandKit
import AppKit
import SwiftUI

struct MeteringView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        @Bindable var model = model
        Form {
            Picker("Mono tracks", selection: $model.profile.prefs.meterMono) {
                Text("Level + GR").tag("level_gr"); Text("Level").tag("level"); Text("GR").tag("gr")
            }
            Picker("Stereo tracks", selection: $model.profile.prefs.meterStereo) {
                Text("L / R").tag("lr"); Text("L / R + GR").tag("lr_gr"); Text("Sum + GR").tag("sum_gr")
            }
            Picker("Range", selection: $model.profile.prefs.meterRange) { Text("Full").tag("full"); Text("Compact").tag("compact") }
            if model.profile.prefs.meterRange == "compact" {
                Text("Compact keeps level in the green segments and GR in the yellow.").foregroundStyle(.secondary)
            }
        }
        .pickerStyle(.segmented)
        .formStyle(.grouped)
        .frame(maxWidth: 560)
        .padding()
    }
}

struct PreferencesView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        @Bindable var model = model
        Form {
            Section("Units, left to right") {
                ForEach(model.profile.prefs.units.indices, id: \.self) { i in
                    Text(unitTitle(model.profile.prefs.units[i]))
                }
                .onMove { model.profile.prefs.units.move(fromOffsets: $0, toOffset: $1) }
                .onDelete { model.profile.prefs.units.remove(atOffsets: $0) }
                Menu("Add unit") {
                    ForEach(unitStrips.keys.sorted().filter { !model.profile.prefs.units.contains($0) }, id: \.self) { unit in
                        Button(unitTitle(unit)) { model.profile.prefs.units.append(unit) }
                    }
                }
            }
            Section {
                Button("Make a problem report", systemImage: "ladybug") {
                    do { NSWorkspace.shared.activateFileViewerSelecting([try model.writeReport()]) }
                    catch { Log.write(.error, "app", "problem report not written: \(error)") }
                }
            }
        }
        .pickerStyle(.segmented)
        .formStyle(.grouped)
        .frame(maxWidth: 560)
        .padding()
    }

    private func unitTitle(_ unit: String) -> String { "\(mainUnitModels.contains(unit) ? "Main unit" : "Fader module") (\(unitStrips[unit] ?? 0) strips)" }
}

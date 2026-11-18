import DCommandKit
import SwiftUI

/// Plug-in maps: which parameter each EQ / Dynamics knob drives, for the plug-ins the bridge has read from the
/// Inserts page (Cycle or an unmapped knob reads them). Unset knobs use the name match; a set one overrides it.
struct PluginMapsView: View {
    @Environment(AppModel.self) private var model
    @State private var selected: String?
    private static let eqKnobRoles = eqBands.flatMap { band in ["freq", "gain", "q"].map { KnobRole(band: band, $0) } }
    private static let dynKnobRoles = ["threshold", "ratio", "attack", "release", "gain", "knee"].map { KnobRole($0) }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            List(model.snapshot.pluginParameters.keys.sorted(), id: \.self, selection: $selected) { name in
                HStack {
                    Text(name)
                    Spacer()
                    if model.profile.pluginMaps[name] != nil { Image(systemName: "pencil").foregroundStyle(.secondary) }
                }
            }
            .frame(width: 220)
            if let name = selected, let parameters = model.snapshot.pluginParameters[name] {
                Form {
                    Section("EQ") { ForEach(Self.eqKnobRoles, id: \.self) { row(name, parameters, $0, .eq) } }
                    Section("Dynamics") { ForEach(Self.dynKnobRoles, id: \.self) { row(name, parameters, $0, .dynamics) } }
                    if model.profile.pluginMaps[name] != nil {
                        Button("Use the name match") { model.profile.pluginMaps[name] = nil }
                    }
                }
                .formStyle(.grouped)
                .frame(maxWidth: 520)
            } else {
                ContentUnavailableView("Plug-in maps", systemImage: "slider.horizontal.3")
            }
        }
    }

    private func row(_ name: String, _ parameters: [String], _ knob: KnobRole, _ kind: SectionKind) -> some View {
        let current = (model.profile.pluginMaps[name] ?? autoMap(parameters, section: kind))[knob] ?? ""
        let title = knob.band.map { "\($0) \(knob.role)" } ?? knob.role.capitalized
        return Picker(title, selection: Binding(get: { current }, set: { set(name, parameters, knob, $0) })) {
            Text("—").tag("")
            ForEach(parameters, id: \.self) { Text($0).tag($0) }
        }
    }

    /// The first edit starts from the name match of both sections, so the rest of the map stays as it was.
    private func set(_ name: String, _ parameters: [String], _ knob: KnobRole, _ parameter: String) {
        var map = model.profile.pluginMaps[name]
            ?? autoMap(parameters, section: .eq).merging(autoMap(parameters, section: .dynamics)) { a, _ in a }
        map[knob] = parameter.isEmpty ? nil : parameter
        model.profile.pluginMaps[name] = map
    }
}

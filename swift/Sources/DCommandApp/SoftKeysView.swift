import DCommandKit
import SwiftUI

/// The console's soft key section, bound to EuControl soft keys by label. Auto-match binds every console key whose
/// printed label is also an EuControl soft key's label.
struct SoftKeysView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Button("Auto-match by name", systemImage: "wand.and.stars") { autoMatch() }
                            .disabled(matches.isEmpty)
                        Text(model.snapshot.softkeyLabels.isEmpty ? "EuControl reports no soft keys yet" : "\(matches.count) matches")
                            .foregroundStyle(.secondary)
                    }
                    MainSectionsView(sections: [.softKeys])
                    if !model.snapshot.softkeyLabels.isEmpty {
                        Text("EuControl soft keys").font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], alignment: .leading, spacing: 6) {
                            ForEach(model.snapshot.softkeyLabels, id: \.self) { label in
                                Chip(name: label.replacingOccurrences(of: "\r\n", with: " "), blank: false)
                            }
                        }
                    }
                }
                .padding(20)
            }
            InspectorView().frame(width: 320)
        }
    }

    /// Console soft keys whose printed label equals an EuControl soft key label (case and spacing ignored).
    private var matches: [(ControlSpec, String)] {
        let labels = Dictionary(model.snapshot.softkeyLabels.map { (normalize($0), $0) }, uniquingKeysWith: { a, _ in a })
        return MainLayout.softKeyGroups.flatMap(\.1).compactMap { key in labels[normalize(key.label)].map { (key, $0) } }
    }

    private func autoMatch() {
        for (key, label) in matches { model.setBinding(SwitchBinding([.press: .softkeyLabel(label)]), for: key) }
    }

    private func normalize(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
}

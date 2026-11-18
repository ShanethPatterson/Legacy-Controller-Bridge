import DCommandKit
import SwiftUI

/// What the selected control does: an action per gesture. Stock D-Command behaviour is the default for every control.
struct InspectorView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let control = model.selection {
                Text(control.label).font(.title3.weight(.semibold))
                let binding = model.binding(for: control) ?? SwitchBinding([:])
                ForEach(PressGesture.allCases, id: \.self) { gesture in
                    Picker(gesture.title, selection: actionBinding(control, binding, gesture)) {
                        Text("Nothing").tag(Action?.none)
                        ForEach(choices, id: \.self) { Text(title($0)).tag(Action?.some($0)) }
                    }
                }
                if binding.actions[.double] != nil {
                    Toggle("Single press fires at once", isOn: Binding(
                        get: { binding.instant },
                        set: { var b = binding; b.instant = $0; model.setBinding(b, for: control) }))
                }
            } else {
                ContentUnavailableView("Select a control", systemImage: "hand.tap")
            }
            Spacer()
            HStack {
                Text("\(model.profile.changes) changes").foregroundStyle(.secondary)
                Spacer()
                Button("Restore D-Command") { model.restoreDefaults() }.disabled(model.profile.changes == 0)
            }
        }
        .padding(18)
        .frame(maxHeight: .infinity)
        .background(.black.opacity(0.25))
    }

    /// Every action, plus the soft keys EuControl currently reports, by label.
    private var choices: [Action] {
        let layouts = model.profile.layouts.indices.flatMap { [Action.layout($0 + 1), .layoutStore($0 + 1)] }
        let current = model.selection.flatMap { model.binding(for: $0) }.map { Array($0.actions.values) } ?? []
        var seen = Set<Action>()
        return (Action.names.compactMap(Action.init) + layouts + model.snapshot.softkeyLabels.map { .softkeyLabel($0) } + current)
            .filter { seen.insert($0).inserted }
    }

    private func actionBinding(_ control: ControlSpec, _ binding: SwitchBinding, _ gesture: PressGesture) -> Binding<Action?> {
        Binding(get: { binding.actions[gesture] }, set: { action in
            var b = binding
            b.actions[gesture] = action
            model.setBinding(b.actions.isEmpty ? nil : b, for: control)
        })
    }
}

extension PressGesture {
    var title: String { ["press": "Single press", "double": "Double press", "hold": "Press and hold"][rawValue]! }
}

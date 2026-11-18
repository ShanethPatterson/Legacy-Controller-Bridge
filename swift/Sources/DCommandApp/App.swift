import AppKit
import SwiftUI

@main
struct DCommandApp: App {
    @State private var model = AppModel()

    init() {
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            Self.snapshot(to: CommandLine.arguments[i + 1])
        }
        NSApplication.shared.setActivationPolicy(.regular)     // a window app even when run from `swift run`
        NSApplication.shared.activate()
    }

    /// Developer aid: render the console page offscreen to a PNG and quit (works with the screen locked).
    @MainActor private static func snapshot(to path: String) -> Never {
        let model = AppModel(runEngine: false)
        model.selection = StripLayout.bottom[1][0]
        let layouts = CommandLine.arguments.contains("layouts")
        let tracks: [String?] = ["Kick", "Snare", "HiHat", nil, "OH L", "OH R", nil, "Bass", "Ld Vox", "BGV"]
        let page = Group {
            if layouts {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 4) { ForEach(tracks.indices, id: \.self) { Slot(number: $0 + 1, track: tracks[$0]) } }
                    FlowChips(names: ["Gtr 1a", "Gtr 1b", "Synth", "Pad", "Vox FX", "Drum Bus"], blank: "")
                }
                .padding(20)
            } else {
                HStack(alignment: .top, spacing: 0) { ConsoleCanvas(); InspectorView().frame(width: 320) }
            }
        }
        .environment(model).background(Theme.background).environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { exit(1) }
        try? png.write(to: URL(fileURLWithPath: path))
        exit(0)
    }

    var body: some Scene {
        WindowGroup("D-Command") {
            RootView()
                .environment(model)
                .frame(minWidth: 1100, minHeight: 720)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in model.stop() }
        }
        .windowStyle(.hiddenTitleBar)
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(Page.allCases, selection: $model.section) { Text($0.rawValue).tag($0) }
                .navigationSplitViewColumnWidth(180)
        } detail: {
            Group {
                switch model.section {
                case .console: ConsoleView()
                case .metering: MeteringView()
                case .layouts: LayoutsView()
                case .softkeys: SoftKeysView()
                case .plugins: PluginMapsView()
                case .preferences: PreferencesView()
                default: ContentUnavailableView(model.section.rawValue, systemImage: "hammer")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.background)
            .toolbar {
                ToolbarItem(placement: .status) { Text(status).foregroundStyle(.secondary) }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var status: String {
        if let error = model.engineError { return error }
        return model.snapshot.connected ? "EuCon connected · \(model.snapshot.tracks) tracks" : "Waiting for EuControl"
    }
}

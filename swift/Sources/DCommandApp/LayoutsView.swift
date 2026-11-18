import DCommandKit
import SwiftUI

/// Custom fader layouts: drag session tracks onto strips, blanks anywhere, more pages than the surface has strips.
/// A console switch mapped to layout.N recalls it; layout.store.N (e.g. on a hold) stores what the strips show.
struct LayoutsView: View {
    @Environment(AppModel.self) private var model
    @State private var selected: Int?
    @State private var page = 0
    private static let blank = "\u{2400}"                     // drag payload for a blank fader

    var body: some View {
        @Bindable var model = model
        HStack(alignment: .top, spacing: 0) {
            List(selection: $selected) {
                ForEach(model.profile.layouts.indices, id: \.self) { i in
                    TextField("Name", text: $model.profile.layouts[i].name).tag(i)
                }
                .onDelete { model.profile.layouts.remove(atOffsets: $0); selected = nil }
            }
            .frame(width: 200)
            .safeAreaInset(edge: .bottom) {
                Menu("New layout", systemImage: "plus") {
                    Button("Empty") { add(FaderLayout(name: "Layout \(model.profile.layouts.count + 1)", tracks: [])) }
                    Button("One per track colour") { colourLayouts().forEach(add) }
                    Menu("All tracks of a type") {
                        ForEach(trackTypes.sorted { $0.value < $1.value }, id: \.key) { name, type in
                            if model.snapshot.trackTypes.values.contains(type) {
                                Button(name.capitalized) { add(FaderLayout(name: name.capitalized, tracks: [], match: "type:\(name)")) }
                            }
                        }
                    }
                }
                .padding(8)
            }
            VStack(alignment: .leading, spacing: 18) {
                if let i = selected, model.profile.layouts.indices.contains(i) {
                    editor(i)
                } else {
                    ContentUnavailableView("No layout selected", systemImage: "slider.vertical.3")
                }
                Form {
                    Picker("Small sessions justify", selection: $model.profile.prefs.bankAlign) { Text("Left").tag("left"); Text("Right").tag("right") }
                    Picker("Sends on faders and spills sit", selection: $model.profile.prefs.sendsAlign) { Text("Left").tag("left"); Text("Right").tag("right") }
                    Picker("Bank to the focused track", selection: $model.profile.prefs.followFocus) { Text("Off").tag("off"); Text("On").tag("on") }
                    Picker("Last strip shows the focused track", selection: $model.profile.prefs.focusStrip) { Text("Off").tag("off"); Text("On").tag("on") }
                }
                .pickerStyle(.segmented).formStyle(.grouped).frame(maxWidth: 520)
            }
            .padding(20)
        }
    }

    private var stripCount: Int { (try? Hardware(units: model.profile.prefs.units))?.strips.count ?? 0 }

    @ViewBuilder private func editor(_ i: Int) -> some View {
        let layout = model.profile.layouts[i]
        let tracks = layout.rule.map { rule in            // a colour / type layout shows what it matches now
            model.snapshot.trackNames.filter { (rule.param == paramTrackColor ? model.snapshot.trackColors : model.snapshot.trackTypes)[$0] == rule.value }
                .map(Optional.some)
        } ?? layout.tracks
        let pages = max(1, (tracks.count + stripCount - 1) / max(1, stripCount))
        Picker("Page", selection: $page) { ForEach(0..<pages + 1, id: \.self) { Text($0 == pages ? "+" : "\($0 + 1)").tag($0) } }
            .pickerStyle(.segmented).frame(width: CGFloat(60 * (pages + 1))).labelsHidden()
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(0..<stripCount, id: \.self) { s in
                    let index = page * stripCount + s
                    Slot(number: index + 1, track: index < tracks.count ? tracks[index] : nil,
                         color: index < tracks.count ? tracks[index].flatMap { model.snapshot.trackColors[$0] } : nil)
                        .dropDestination(for: String.self) { items, _ in
                            guard layout.rule == nil, let item = items.first else { return false }
                            set(i, index, item == Self.blank ? nil : item)
                            return true
                        }
                        .contextMenu { Button("Blank") { set(i, index, nil) } }
                }
            }
        }
        if layout.rule == nil {
            Text("Tracks").font(.headline)
            FlowChips(names: model.snapshot.trackNames, colors: model.snapshot.trackColors, blank: Self.blank)
        }
    }

    private func add(_ layout: FaderLayout) {
        model.profile.layouts.append(layout)
        selected = model.profile.layouts.count - 1
    }

    /// One layout per colour in use, named after its first track; they follow recolouring in Pro Tools.
    private func colourLayouts() -> [FaderLayout] {
        var seen: [Int] = []
        for name in model.snapshot.trackNames { if let c = model.snapshot.trackColors[name], !seen.contains(c) { seen.append(c) } }
        return seen.map { c in
            let first = model.snapshot.trackNames.first { model.snapshot.trackColors[$0] == c } ?? "Colour"
            return FaderLayout(name: first, tracks: [], match: "color:\(c)")
        }
    }

    private func set(_ layout: Int, _ index: Int, _ track: String?) {
        var tracks = model.profile.layouts[layout].tracks
        if index >= tracks.count { tracks += Array(repeating: nil, count: index - tracks.count + 1) }
        tracks[index] = track
        while tracks.last == .some(nil) { tracks.removeLast() }
        model.profile.layouts[layout].tracks = tracks
    }
}

/// A fader slot: tall like the real strip, the track chip on top.
struct Slot: View {
    let number: Int, track: String?
    var color: Int? = nil
    var body: some View {
        VStack(spacing: 8) {
            Text("\(number)").font(.caption2).foregroundStyle(.secondary)
            Chip(name: track ?? "", blank: track == nil, color: color).frame(width: 48)
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 3).fill(Color(white: 0.08)).frame(width: 6)
                RoundedRectangle(cornerRadius: 2).fill(LinearGradient(colors: [.white, Color(white: 0.6)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 28, height: 16).offset(y: 60).opacity(track == nil ? 0.25 : 1)
            }
        }
        .padding(6)
        .frame(width: 58, height: 260)
        .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// A track, as DAWs draw track headers: a rounded rectangle.
struct Chip: View {
    let name: String, blank: Bool
    var color: Int? = nil                                   // Pro Tools track colour (param 27, ARGB), as a tint
    var body: some View {
        Text(blank ? "" : name).font(.system(size: 10, weight: .semibold)).lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(blank ? Color.clear : tint, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(white: 0.4), style: StrokeStyle(lineWidth: 1, dash: blank ? [3] : [])))
    }
}

extension Chip {
    private var tint: Color {
        guard let color else { return Color(white: 0.24) }
        let argb = UInt32(truncatingIfNeeded: color)
        func channel(_ shift: UInt32) -> Double { 0.2 * 0.55 + Double(argb >> shift & 0xFF) / 255 * 0.45 }   // 45% over the chip grey
        return Color(red: channel(16), green: channel(8), blue: channel(0))
    }
}

struct FlowChips: View {
    let names: [String]
    var colors: [String: Int] = [:]
    let blank: String
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], alignment: .leading, spacing: 6) {
            Chip(name: "", blank: true).overlay(Image(systemName: "plus")).draggable(blank)
            ForEach(names, id: \.self) { Chip(name: $0, blank: false, color: colors[$0]).draggable($0) }
        }
        .frame(maxWidth: 900)
    }
}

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
                Button("New layout", systemImage: "plus") {
                    model.profile.layouts.append(FaderLayout(name: "Layout \(model.profile.layouts.count + 1)", tracks: []))
                    selected = model.profile.layouts.count - 1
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
        let tracks = model.profile.layouts[i].tracks
        let pages = max(1, (tracks.count + stripCount - 1) / max(1, stripCount))
        Picker("Page", selection: $page) { ForEach(0..<pages + 1, id: \.self) { Text($0 == pages ? "+" : "\($0 + 1)").tag($0) } }
            .pickerStyle(.segmented).frame(width: CGFloat(60 * (pages + 1))).labelsHidden()
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(0..<stripCount, id: \.self) { s in
                    let index = page * stripCount + s
                    Slot(number: index + 1, track: index < tracks.count ? tracks[index] : nil)
                        .dropDestination(for: String.self) { items, _ in
                            guard let item = items.first else { return false }
                            set(i, index, item == Self.blank ? nil : item)
                            return true
                        }
                        .contextMenu { Button("Blank") { set(i, index, nil) } }
                }
            }
        }
        Text("Tracks").font(.headline)
        FlowChips(names: model.snapshot.trackNames, blank: Self.blank)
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
    var body: some View {
        VStack(spacing: 8) {
            Text("\(number)").font(.caption2).foregroundStyle(.secondary)
            Chip(name: track ?? "", blank: track == nil).frame(width: 48)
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
    var body: some View {
        Text(blank ? "" : name).font(.system(size: 10, weight: .semibold)).lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(blank ? Color.clear : Color(white: 0.24), in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(white: 0.4), style: StrokeStyle(lineWidth: 1, dash: blank ? [3] : [])))
    }
}

struct FlowChips: View {
    let names: [String], blank: String
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], alignment: .leading, spacing: 6) {
            Chip(name: "", blank: true).overlay(Image(systemName: "plus")).draggable(blank)
            ForEach(names, id: \.self) { Chip(name: $0, blank: false).draggable($0) }
        }
        .frame(maxWidth: 900)
    }
}

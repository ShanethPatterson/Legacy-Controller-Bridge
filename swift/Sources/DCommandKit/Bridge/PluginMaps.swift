/// Plug-in maps: which plug-in parameter each EQ / DYN section knob drives, for plug-ins EuControl does not map to its
/// EQ and Dynamics pages. autoMap guesses a map from the parameter names EuControl shows on the Inserts page (I1:
/// "High Band Gain", "Low-Mid Band Freq", "Lo_gain", "MidLo_Q" ...); the user reviews and adjusts it in the app.

public enum SectionKind: String, Sendable { case eq, dynamics }

/// One knob or switch of a section by its role: an EQ band ("LF", "LMF", "HMF", "HF") and "freq" / "gain" / "q",
/// or a dynamics role ("threshold", "ratio", "attack", "release", "gain", "knee").
public struct KnobRole: Hashable, Sendable {
    public let band: String?, role: String
    public init(band: String? = nil, _ role: String) { (self.band, self.role) = (band, role) }

    /// "LF.gain", "threshold": the profile's spelling.
    public var key: String { band.map { "\($0).\(role)" } ?? role }
    public init?(key: String) {
        let parts = key.split(separator: ".").map(String.init)
        switch parts.count {
        case 2 where eqBands.contains(parts[0]) && eqRoles[parts[1]] != nil: self.init(band: parts[0], parts[1])
        case 1 where dynRoles[parts[0]] != nil: self.init(parts[0])
        default: return nil
        }
    }
}

private let bandWords: [(band: String, words: [[String]])] = [   // most specific first: "low mid" before "low"
    ("LMF", [["low", "mid"], ["lo", "mid"], ["mid", "lo"], ["mid", "low"], ["lmf"]]),
    ("HMF", [["high", "mid"], ["hi", "mid"], ["mid", "hi"], ["mid", "high"], ["hmf"]]),
    ("LF", [["low"], ["lo"], ["lf"], ["bass"]]),
    ("HF", [["high"], ["hi"], ["hf"], ["treble"]]),
]
private let eqRoles: [String: [String]] = ["freq": ["freq", "frequency", "f"], "gain": ["gain", "g"], "q": ["q", "bandwidth", "bw"]]
private let dynRoles: [String: [String]] = ["threshold": ["threshold", "thresh", "thr"], "ratio": ["ratio"],
                                            "attack": ["attack", "att"], "release": ["release", "rel"],
                                            "gain": ["makeup", "gain", "output"], "knee": ["knee"]]

/// "Low-Mid Band Freq" -> ["low", "mid", "band", "freq"]; "MidLo_gain" -> ["mid", "lo", "gain"].
func words(_ name: String) -> [String] {
    var out: [String] = [], current = ""
    for ch in name {
        if !(ch.isLetter || ch.isNumber) || (ch.isUppercase && !current.isEmpty && current.last!.isLowercase) {
            if !current.isEmpty { out.append(current.lowercased()) }
            current = ch.isLetter || ch.isNumber ? String(ch) : ""
        } else {
            current.append(ch)
        }
    }
    if !current.isEmpty { out.append(current.lowercased()) }
    return out
}

private func contains(_ haystack: [String], _ needle: [String]) -> Bool {
    needle.count <= haystack.count && (0...(haystack.count - needle.count)).contains { Array(haystack[$0..<$0 + needle.count]) == needle }
}

/// The section role a parameter name most likely is, and how closely: the index of the matched word in the role's
/// list, so "Attack" (0) beats "AttType" (1, the abbreviation) for attack.
private func match(_ parameter: String, in section: SectionKind) -> (role: KnobRole, rank: Int)? {
    let w = words(parameter)
    let ranked = (section == .eq ? eqRoles : dynRoles).compactMap { role, words in words.firstIndex(where: w.contains).map { (role, $0) } }
    guard let (role, rank) = ranked.min(by: { ($0.1, $0.0) < ($1.1, $1.0) }) else { return nil }
    guard section == .eq else { return (KnobRole(role), rank) }
    return bandWords.first { $0.words.contains { contains(w, $0) } }.map { (KnobRole(band: $0.band, role), rank) }
}

public func role(of parameter: String, in section: SectionKind) -> KnobRole? { match(parameter, in: section)?.role }

/// Section role -> parameter name: the closest match wins, then the first; parameters that fit no role are left for the user.
public func autoMap(_ parameters: [String], section: SectionKind) -> [KnobRole: String] {
    var best: [KnobRole: (name: String, rank: Int)] = [:]
    for name in parameters {
        if let m = match(name, in: section), m.rank < (best[m.role]?.rank ?? .max) { best[m.role] = (name, m.rank) }
    }
    return best.mapValues(\.name)
}

extension Sections {
    /// Each parameter page's names (slot -> name) of the plug-in in insert slot `slot` of the focused track: open it from
    /// the Inserts page (knob push, bracketed by touch as the iPad does, I1), step its pages until page 0 returns (L1),
    /// then back to the slot list.
    func readParameters(slot: Int, done: @escaping ([[Int: String]]) -> Void) {
        open(slot) { [self] in readAllPages { [self] pages in close(); done(pages) } }
    }

    /// Every parameter page of the knob page shown, from page 0, until page 0 comes back (L1).
    func readAllPages(_ done: @escaping ([[Int: String]]) -> Void) {
        readPages(from: 1, first: names, found: [names], done)
    }

    private func readPages(from page: Int, first: [Int: String], found: [[Int: String]], _ done: @escaping ([[Int: String]]) -> Void) {
        requestParamPage(page) { [self] in
            guard names != first && page < maxParamPages else { return done(found) }
            readPages(from: page + 1, first: first, found: found + [names], done)
        }
    }

    /// Open insert slot `slot` on the Inserts page (closing another first).
    private func open(_ slot: Int, then done: @escaping () -> Void) {
        show(pageInserts) { [self] in
            guard openPlugin != slot else { return done() }
            close()
            send(knobMsg(knobKindTouch, knobGroup, UInt8(slot), 1))
            tap(knobKindPush, knobGroup, UInt8(slot))
            send(knobMsg(knobKindTouch, knobGroup, UInt8(slot), 0))
            (openPlugin, paramPage) = (slot, 0)
            after(labelWaitS, done)
        }
    }

    /// Back from an open plug-in to the slot list.
    func close() {
        guard openPlugin != nil else { return }
        tap(knobKindBack, knobGroup, 0)
        openPlugin = nil
    }

    func knobRole(_ section: UInt8, _ b: UInt8) -> KnobRole? {
        if section == eqSection { return eqTarget(b).map { KnobRole(band: $0.band, $0.role) } }
        return dynKnobs.first { $0.value == b }.map { KnobRole($0.key) }
    }

    /// No EuControl page has knob b: find an insert on the focused track whose map has it (the user's, else autoMap
    /// of its parameter names), open it at that parameter's page, and hand back the parameter's knob slot.
    func reachMapped(_ section: UInt8, _ b: UInt8, only plugin: String? = nil, then done: @escaping (Int?) -> Void) {
        guard let role = knobRole(section, b) else { return done(nil) }
        withInserts { [self] inserts in
            search(inserts.filter { plugin == nil || $0.1 == plugin }[...], role, section == eqSection ? .eq : .dynamics, done)
        }
    }

    /// The focused track's inserts (slot, plug-in name), from the Inserts page's slot list ("a EQ3 7-Band").
    private func withInserts(_ done: @escaping ([(Int, String)]) -> Void) {
        show(pageInserts) { [self] in
            close()
            after(labelWaitS) { [self] in
                done((0..<knobSlots).compactMap { slot in names[slot].flatMap { $0.count > 2 ? (slot, String($0.dropFirst(2))) : nil } })
            }
        }
    }

    private func map(_ plugin: String, _ pages: [[Int: String]], _ kind: SectionKind) -> [KnobRole: String] {
        // A profile map covers both sections; EQ roles carry a band, Dynamics roles none.
        userMap(plugin)?.filter { ($0.key.band != nil) == (kind == .eq) }
            ?? autoMap(pages.flatMap { p in p.keys.sorted().map { p[$0]! } }.filter { !$0.isEmpty }, section: kind)
    }

    /// Cycle: EuControl's own EQ / Dynamics plug-in, then each insert with a map for this section, then back.
    func cycle(_ section: UInt8) {
        let kind: SectionKind = section == eqSection ? .eq : .dynamics
        withInserts { [self] inserts in
            usable(inserts[...], kind, found: []) { [self] plugins in
                let order: [String?] = [nil] + plugins
                let next = order[((order.firstIndex { $0 == cycled[section] } ?? 0) + 1) % order.count]
                cycled[section] = next
                Log.write(.info, "sections", "cycle \(kind): \(next ?? "EuControl's \(pluginNames[section] ?? "-")") of \(plugins)")
                page = nil
                prime()                                         // EuControl's pages back; a mapped insert opens on touch
                text(section, Self.displayCell, abbreviate(next ?? pluginNames[section] ?? ""))
            }
        }
    }

    private func usable(_ inserts: ArraySlice<(Int, String)>, _ kind: SectionKind, found: [String], _ done: @escaping ([String]) -> Void) {
        guard let (slot, plugin) = inserts.first else { return done(found) }
        withPages(plugin, slot) { [self] pages in
            let ok = map(plugin, pages, kind).count >= minMappedRoles
            usable(inserts.dropFirst(), kind, found: ok ? found + [plugin] : found, done)
        }
    }

    private func search(_ inserts: ArraySlice<(Int, String)>, _ role: KnobRole, _ kind: SectionKind, _ done: @escaping (Int?) -> Void) {
        guard let (slot, plugin) = inserts.first else { return done(nil) }
        withPages(plugin, slot) { [self] pages in
            guard let parameter = map(plugin, pages, kind)[role],
                  let page = pages.firstIndex(where: { $0.values.contains(parameter) }),
                  let knob = pages[page].first(where: { $0.value == parameter })?.key else {
                return search(inserts.dropFirst(), role, kind, done)
            }
            Log.write(.info, "sections", "\(role.key) -> \(plugin) \"\(parameter)\" (page \(page + 1), knob \(knob))")
            open(slot) { [self] in
                guard paramPage != page else { return done(knob) }
                requestParamPage(page) { done(knob) }
            }
        }
    }

    /// A plug-in's parameter pages, read once per plug-in name.
    private func withPages(_ plugin: String, _ slot: Int, _ done: @escaping ([[Int: String]]) -> Void) {
        if let pages = pluginPages[plugin] { return done(pages) }
        readParameters(slot: slot) { [self] pages in
            pluginPages[plugin] = pages
            done(pages)
        }
    }
}

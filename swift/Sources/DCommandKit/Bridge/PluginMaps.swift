/// Plug-in maps: which plug-in parameter each EQ / DYN section knob drives, for plug-ins EuControl does not map to its
/// EQ and Dynamics pages. autoMap guesses a map from the parameter names EuControl shows on the Inserts page (I1:
/// "High Band Gain", "Low-Mid Band Freq", "Lo_gain", "MidLo_Q" ...); the user reviews and adjusts it in the app.

public enum SectionKind: String, Sendable { case eq, dynamics }

/// One knob or switch of a section by its role: an EQ band ("LF", "LMF", "HMF", "HF") and "freq" / "gain" / "q",
/// or a dynamics role ("threshold", "ratio", "attack", "release", "gain", "knee").
public struct KnobRole: Hashable, Sendable {
    public let band: String?, role: String
    public init(band: String? = nil, _ role: String) { (self.band, self.role) = (band, role) }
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
    /// Every parameter name of the plug-in in insert slot `slot` of the focused track, page by page: open it from the
    /// Inserts page (knob push, bracketed by touch as the iPad does, I1), step its pages until page 0 returns (L1),
    /// then back to the slot list.
    func readParameters(slot: Int, done: @escaping ([String]) -> Void) {
        show(pageInserts) { [self] in
            send(knobMsg(knobKindTouch, knobGroup, UInt8(slot), 1))
            tap(knobKindPush, knobGroup, UInt8(slot))
            send(knobMsg(knobKindTouch, knobGroup, UInt8(slot), 0))
            after(labelWaitS) { [self] in readPages(from: 1, first: names, found: shownNames(), done) }
        }
    }

    private func readPages(from page: Int, first: [Int: String], found: [String], _ done: @escaping ([String]) -> Void) {
        requestParamPage(page) { [self] in
            guard names != first && page < maxParamPages else {
                tap(knobKindBack, knobGroup, 0)
                return done(found)
            }
            readPages(from: page + 1, first: first, found: found + shownNames(), done)
        }
    }

    private func shownNames() -> [String] { (0..<knobSlots).compactMap { names[$0] }.filter { !$0.isEmpty } }
}

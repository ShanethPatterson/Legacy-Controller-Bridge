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

/// The section role a parameter name most likely is, or nil.
public func role(of parameter: String, in section: SectionKind) -> KnobRole? {
    let w = words(parameter)
    let roles = section == .eq ? eqRoles : dynRoles
    guard let role = roles.first(where: { $0.value.contains(where: w.contains) })?.key else { return nil }
    guard section == .eq else { return KnobRole(role) }
    return bandWords.first { $0.words.contains { contains(w, $0) } }.map { KnobRole(band: $0.band, role) }
}

/// Section role -> parameter name, first match wins; parameters that fit no role are left for the user.
public func autoMap(_ parameters: [String], section: SectionKind) -> [KnobRole: String] {
    var map: [KnobRole: String] = [:]
    for name in parameters { if let r = role(of: name, in: section), map[r] == nil { map[r] = name } }
    return map
}

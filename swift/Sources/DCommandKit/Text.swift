/// Fit Pro Tools names and parameter values into the D-Command's 6-character cells.

private let vowels: Set<Character> = ["a", "e", "i", "o", "u"]
private let valueUnits = ["dB", "Hz", "ms", "s", "%"]

/// Drop spaces/punctuation, then lowercase vowels from the right (keeping the first letter), then truncate.
/// Matches PT's own D-Command abbreviation where we have samples ("Audio10" -> "Audi10", S2).
public func abbreviate(_ name: String, width: Int = textCellChars) -> String {
    var chars = name.count > width ? name.filter { $0.isLetter || $0.isNumber }.map { $0 } : Array(name)
    var i = chars.count - 1
    while chars.count > width && i > 0 {
        if vowels.contains(chars[i]) { chars.remove(at: i) }
        i -= 1
    }
    return String(chars.prefix(width))
}

/// Values keep their sign and decimal point: drop spaces, then a trailing .0, then the unit, then truncate.
public func fitValue(_ text: String, width: Int = textCellChars) -> String {
    var value = text.replacingOccurrences(of: " ", with: "")
    if value.count > width { value = dropTrailingZero(value) }
    if value.count > width { value = dropUnit(value) }
    return String(value.prefix(width))
}

/// "200.0Hz" -> "200Hz": a "." followed only by zeros and then non-digits.
private func dropTrailingZero(_ v: String) -> String {
    guard let dot = v.lastIndex(of: ".") else { return v }
    let rest = v[v.index(after: dot)...]
    let zeros = rest.prefix { $0 == "0" }
    guard !zeros.isEmpty, !rest.dropFirst(zeros.count).contains(where: \.isNumber) else { return v }
    return String(v[..<dot]) + rest.dropFirst(zeros.count)
}

/// Drop a trailing unit after a digit, "." or a "k" multiplier (which stays).
private func dropUnit(_ v: String) -> String {
    for unit in valueUnits where v.hasSuffix(unit) {
        let stem = v.dropLast(unit.count)
        if let last = stem.last, last.isNumber || last == "." || last == "k" { return String(stem) }
    }
    return v
}

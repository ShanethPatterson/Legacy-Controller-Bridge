/// Do To All / Do To Selected as in the D-Command Guide p.46: a single press applies to the next operation only, held
/// applies to every operation while held, a double press latches on and flashes until pressed a second time.

enum DoToMode: Equatable {
    case holding(used: Bool)    // used: an operation ran while held, so the release leaves nothing armed
    case armed(at: Double)      // single press: waits for the next operation (or a quick second press: latch)
    case latched
}

let doToNames: [String: Address] = ["do_to_all": doToAll, "do_to_selected": doToSelected]

extension Bridge {
    func doToSwitch(_ name: String, pressed: Bool) {
        if pressed {
            switch doTo[name] {
            case .latched?:                                    // pressed a second time: off
                doTo[name] = nil
                doToSwallowRelease.insert(name)
            case .armed(let at)?:                              // quick = double press: latch; slow: cancel
                doTo[name] = now() - at < doublePressS ? .latched : nil
                doToSwallowRelease.insert(name)
            default:
                doTo[name] = .holding(used: false)
            }
        } else if doToSwallowRelease.remove(name) == nil, case .holding(let used)? = doTo[name] {
            doTo[name] = used ? nil : .armed(at: now())
        }
        mainLEDs()
    }

    /// An operation took the Do To scope: a single press is spent, a held one no longer arms on release.
    func doToUsed() {
        for (name, mode) in doTo {
            switch mode {
            case .holding: doTo[name] = .holding(used: true)
            case .armed: doTo[name] = nil
            case .latched: break
            }
        }
        mainLEDs()
    }

    var doToLatched: Bool { doTo.values.contains(.latched) }

    func doToLEDs() {
        for (name, address) in doToNames {
            mainLED(address, doTo[name] == .latched ? blinkOn : doTo[name] != nil)
        }
    }
}

/// Do To All / Do To Selected (D-Command Guide p.46) and Set to Default (p.47) share one behaviour: a single press
/// applies to the next operation only, held applies to every operation while held, a double press latches on and
/// flashes until pressed a second time.

enum DoToMode: Equatable {
    case holding(used: Bool)    // used: an operation ran while held, so the release leaves nothing armed
    case armed(at: Double)      // single press: waits for the next operation (or a quick second press: latch)
    case latched
}

let doToNames: [String: Address] = ["do_to_all": doToAll, "do_to_selected": doToSelected, "set_to_default": setToDefault]
let scopeNames = ["do_to_all", "do_to_selected"]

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

    /// An operation used these modes: a single press is spent, a held one no longer arms on release.
    func doToUsed(_ names: [String]) {
        for name in names {
            switch doTo[name] {
            case .holding?: doTo[name] = .holding(used: true)
            case .armed?: doTo[name] = nil
            default: break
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

    /// Set to Default + Select: volume to 0 dB (p.47) on the track, or every Do To All / Selected track. EuControl's
    /// reset (param 89) acts on the touched control, so each fader is touched around it, as Option + touch does.
    func resetVolume(_ obj: UInt32) {
        for o in takeScope().map(scopeObjects) ?? [obj] {
            surface.sendControl(o, paramFaderTouch, 1)
            surface.sendControl(o, paramReset, 0, flags: controlFlagsZero)
            surface.sendControl(o, paramFaderTouch, 0)
        }
        doToUsed(["set_to_default"])
        Log.write(.info, "bridge", "Set to Default: \(names[obj] ?? "?") to 0 dB")
    }
}

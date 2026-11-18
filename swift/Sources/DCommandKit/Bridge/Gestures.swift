/// Single / double / hold presses of switches whose binding uses double or hold. Other switches never pass through
/// here, so they keep firing on the press itself with no added latency. `instant` keeps that for a switch with a
/// double too: the single fires at once, and a quick second press runs the double instead of a second single.

/// Run work after a delay; the result cancels it. Injected so tests drive time with a manual clock.
public typealias Schedule = (Double, @escaping () -> Void) -> Cancel
public typealias Cancel = () -> Void

public final class Gestures<Key: Hashable> {
    var doubleS = doublePressS, holdS = DCommandKit.holdS
    private let schedule: Schedule
    private let fire: (Key, PressGesture) -> Void
    private var single: [Key: Cancel] = [:]      // first tap waiting to see whether a second follows
    private var holding: [Key: Cancel] = [:]
    private var consumed = Set<Key>()             // this press already became a double or a hold

    public init(schedule: @escaping Schedule, fire: @escaping (Key, PressGesture) -> Void) {
        (self.schedule, self.fire) = (schedule, fire)
    }

    public func feed(_ key: Key, pressed: Bool, binding: SwitchBinding) {
        if pressed {
            if let first = single.removeValue(forKey: key) {
                first()
                fireOnce(key, .double)
            } else if binding.actions[.hold] != nil {
                holding[key] = schedule(holdS) { [weak self] in self?.fireOnce(key, .hold) }
            }
            return
        }
        holding.removeValue(forKey: key)?()
        if consumed.remove(key) != nil { return }
        if binding.actions[.double] == nil {
            fire(key, .press)
        } else if binding.instant {
            fire(key, .press)
            single[key] = schedule(doubleS) { [weak self] in self?.single[key] = nil }
        } else {
            single[key] = schedule(doubleS) { [weak self] in
                self?.single[key] = nil
                self?.fire(key, .press)
            }
        }
    }

    private func fireOnce(_ key: Key, _ gesture: PressGesture) {
        holding[key] = nil
        consumed.insert(key)
        fire(key, gesture)
    }
}

/// Fader position conversion between the D-Command (0..1023) and EUCON (0..1023) through Pro Tools' dB law:
/// piecewise-linear between measured anchors (taperAnchors), so equal dB maps to equal dB.

func interpolate(_ x: Int, _ xs: [Int], _ ys: [Int]) -> Int {
    let upper = xs.firstIndex { $0 > x } ?? xs.count
    let i = min(max(upper - 1, 0), xs.count - 2)
    let (x0, x1, y0, y1) = (Double(xs[i]), Double(xs[i + 1]), Double(ys[i]), Double(ys[i + 1]))
    return Int((y0 + (y1 - y0) * (Double(x) - x0) / (x1 - x0)).rounded(.toNearestOrEven))
}

private let dcmdScale = taperAnchors.map(\.dcmd), euconScale = taperAnchors.map(\.eucon)
private let faderScale = sendKnobAnchors.map(\.fader), sendScale = sendKnobAnchors.map(\.send)

public func dcmdToEucon(_ position: Int) -> Int { interpolate(position, dcmdScale, euconScale) }
public func euconToDcmd(_ value: Int) -> Int { interpolate(value, euconScale, dcmdScale) }
public func dcmdToSend(_ position: Int) -> Int { interpolate(dcmdToEucon(position), faderScale, sendScale) }
public func sendToDcmd(_ value: Int) -> Int { euconToDcmd(interpolate(value, sendScale, faderScale)) }

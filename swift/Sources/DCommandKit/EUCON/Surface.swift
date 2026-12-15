import Foundation

/// The emulated Avid Control's side of the EUCON data connection, without the networking: bytes from EuControl go in
/// through `feed`, bytes for EuControl come out through `write`. (bridge/eucon/server.py, minus the capture replay.)
/// Confined to the engine queue, like everything the bridge drives.
public final class EuconSurface: @unchecked Sendable {
    public var onControl: (UInt32, UInt32, Int32) -> Void = { _, _, _ in }   // (object, param, value)
    public var onText: (UInt32, UInt32, String) -> Void = { _, _, _ in }     // (object, param, text)
    public var onLabel: (UInt8, UInt8, UInt8, String) -> Void = { _, _, _, _ in }   // 0x8e: (sub, group, index, text)
    public var onKnob: (UInt8, UInt8, UInt8, Int32) -> Void = { _, _, _, _ in }     // 0x8d: (kind, group, index, value)
    public var onMeter: (MeterSample) -> Void = { _ in }
    public var onTransport: (UInt8, UInt32) -> Void = { _, _ in }           // (button, state)
    public var onCounter: (UInt8, String) -> Void = { _, _ in }             // (which counter, text)
    public var onApp: (String) -> Void = { _ in }                           // focused EUCON application
    public var onSessionStart: () -> Void = {}                              // new data connection: object ids reset
    public var onTracksRemoved: ([UInt32]) -> Void = { _ in }               // deleted or made inactive
    public var onSoftkeys: () -> Void = {}                                  // a soft key's label or light changed

    public let lmac: Bytes
    public var write: (Bytes) -> Void = { _ in }
    public var schedule: (Double, @escaping @Sendable () -> Void) -> Void = { _, work in work() }   // the engine queue's timer
    public private(set) var ready = false
    public private(set) var trackObjects: [Int: UInt32] = [:]        // track number -> object id (per connection)
    public private(set) var softkeys = SoftKeys()
    private var subscribed = Set<UInt32>()
    private var state: [ControlKey: Int32] = [:]                          // last value per (object, param) from EuControl
    private var buffer = Bytes()
    private var holding = false                                       // replying to the hello: queue what follows
    private var processing = false
    private var dump: FileHandle?

    private struct ControlKey: Hashable { let object: UInt32, param: UInt32 }

    public init(lmac: Bytes = bridgeLMAC, dumpPath: String? = nil) {
        self.lmac = lmac
        if let dumpPath {
            if !FileManager.default.fileExists(atPath: dumpPath) { FileManager.default.createFile(atPath: dumpPath, contents: nil) }
            dump = FileHandle(forWritingAtPath: dumpPath)
            _ = try? dump?.seekToEnd()
        }
    }

    /// A new data connection from EuControl: greet it. `localIP` goes into the identity reply.
    public func connect(localIP: Bytes) {
        (ready, holding, buffer, app) = (false, false, [], nil)
        trackObjects.removeAll()
        subscribed.removeAll()
        state.removeAll()
        softkeys = SoftKeys()
        self.localIP = localIP
        onSessionStart()
        write(Handshake.greeting)
    }
    private var localIP: Bytes = [0, 0, 0, 0]

    public func disconnect() { ready = false }

    /// EuControl's last value for (object, param).
    func value(_ object: UInt32, _ param: UInt32) -> Int32? { state[ControlKey(object: object, param: param)] }

    public func feed(_ chunk: Bytes) {
        writeDump(chunk)
        buffer += chunk
        process()
    }

    private func process() {
        guard !processing else { return }          // the outer loop picks up where a nested call would start
        processing = true
        defer { processing = false }
        var i = 0
        while !holding, i < buffer.count, let n = messageLength(buffer, i) {
            handle(Bytes(buffer[i..<i + n]))
            i += n
        }
        if !holding, i < buffer.count, !isKnownLead(buffer[i]) {
            Log.write(.error, "eucon", String(format: "unknown lead 0x%02x; dropping %d buffered bytes", buffer[i], buffer.count - i))
            i = buffer.count
        }
        buffer.removeFirst(i)
    }

    /// A failing dump (disk full, 2026-11-17 12:52) must not take the EuControl connection down with it.
    private func writeDump(_ chunk: Bytes) {
        guard let dump else { return }
        do { try dump.write(contentsOf: Data(chunk)) } catch {
            Log.write(.error, "eucon", "dump stopped (\(error)); the connection to EuControl continues")
            self.dump = nil
        }
    }

    // MARK: EuControl -> surface
    /// Bytes `handle` reads before any text, per lead (fixed-size leads are framed whole).
    private let headerLen: [UInt8: Int] = [textLead: 20, labelLead: 24, levelStreamLead: levelEntriesOffset, trackListLead: trackListHeader,
                                           counterLead: 12, gridLabelLead: 28, meterContainerLead: 8]
    private var app: String?

    private func handle(_ msg: Bytes) {
        // Length-prefixed messages can frame shorter than the fixed fields read below; never index past them.
        guard msg.count >= headerLen[msg[0]] ?? 0 else { return Log.write(.warning, "eucon", "short message: \(msg.hex)") }
        switch msg[0] {
        case clientHelloLead where !ready:
            write(Handshake.reply(lmac: lmac, ip: localIP))
            holding = true
            schedule(initDelayS) { [self] in
                write(Handshake.initState.flatMap { $0 })
                (ready, holding) = (true, false)
                Log.write(.info, "eucon", "handshake done: reply + \(Handshake.initState.count) init messages sent")
                process()
            }
        case trackListLead where msg.slice(1, 4) == trackListKind:
            let count = min(Int(msg.u32(at: 8)), (msg.count - trackListHeader) / 4)
            keepTracks(Set((0..<count).map { msg.u32(at: trackListHeader + 4 * $0) }))
        case textLead:
            let object = msg.u32(at: 4), param = msg.u32(at: 8), text = msg.string(at: 16).trimmingCharacters(in: .whitespaces)
            if param == paramTrackNumber {
                if let track = Int(text) { renumber(object, track) } else if text.isEmpty { unnumber(object) }
            }
            onText(object, param, text)
        case labelLead:
            onLabel(msg[1], msg[2], msg[3], msg.string(at: 20))
        case levelStreamLead:
            parseLevelStream(msg).forEach(onMeter)
        case meterContainerLead where msg[1] == meterContainerSub:
            parseContainer(msg).forEach(onMeter)
        case counterLead where msg[1] == appNameKind && msg[2] == 0:
            let name = msg.string(at: 8)
            if name != app { app = name; onApp(name) }      // EuControl repeats it on every knob-page change
        case counterLead where msg[1] == counterKind:
            onCounter(msg[2], msg.string(at: 8))
        case let lead where [counterLead, gridLabelLead, softkeyLead].contains(lead)
                            && [softkeyBankCommands, softkeyBankMemLoc].contains(msg[1]):
            softkeyMessage(msg)
        case transportLead where msg[1] == transportKind && msg[3] == transportState:
            onTransport(msg[2], msg.u32(at: 4))
        case knobLead:
            onKnob(msg[1], msg[2], msg[3], msg.i32(at: 16))
        case controlLead:
            let key = ControlKey(object: msg.u32(at: 4), param: msg.u32(at: 8)), value = msg.i32(at: 12)
            if state[key] != value {
                state[key] = value
                onControl(key.object, key.param, value)
            }
        default:
            break
        }
    }

    private func softkeyMessage(_ msg: Bytes) {
        let key = SoftKey(msg[1], msg[2])
        if msg[0] == softkeyLead {
            let value = msg.u32(at: 4)
            if msg[1] == softkeyBankCommands && msg[2] == gridPageKey {
                softkeys.gridPage = value
            } else if msg[3] == softkeyLightSub && softkeys.unlit[key] != (value != 0) {
                softkeys.unlit[key] = value != 0
                onSoftkeys()
            }
            return
        }
        guard msg[3] == softkeyLabelField else { return }
        if msg[0] == gridLabelLead && msg.u32(at: 4) != softkeys.gridPage { return }
        let text = msg.string(at: msg[0] == gridLabelLead ? gridLabelTextLenAt : softkeyLabelTextLenAt)
        if softkeys.labels[key] != text {
            softkeys.labels[key] = text
            onSoftkeys()
        }
    }

    /// Drop the tracks that left EuControl's track list (deleted or made inactive in Pro Tools).
    private func keepTracks(_ live: Set<UInt32>) {
        let removed = trackObjects.values.filter { !live.contains($0) }
        guard !removed.isEmpty else { return }
        trackObjects = trackObjects.filter { live.contains($0.value) }
        subscribed.subtract(removed)
        Log.write(.info, "eucon", "tracks removed: objects \(removed.map { "0x" + String($0, radix: 16) }.joined(separator: ", "))")
        onTracksRemoved(removed)
    }

    /// Inserting or moving a track re-sends the new numbers of every shifted track (dump 66): an object's old number
    /// is dropped unless another object has already taken it. A new object is subscribed and its meters enabled.
    private func renumber(_ object: UInt32, _ track: Int) {
        if let old = trackObjects.first(where: { $0.value == object })?.key, old != track { trackObjects[old] = nil }
        trackObjects[track] = object
        if subscribed.insert(object).inserted {
            sendControl(object, paramTrackSubscribe, 0, flags: controlFlagsSubscribe)
            sendControl(object, paramTrackActivate, 1, flags: controlFlagsActivate)
        }
    }

    /// An empty track number: the track is in a folder that was just closed (I2), so it has no strip. Its state is kept.
    private func unnumber(_ object: UInt32) { trackObjects = trackObjects.filter { $0.value != object } }

    // MARK: surface -> EuControl
    public func sendRaw(_ msg: Bytes) {
        guard ready else { return }
        write(msg)
    }

    public func sendControl(_ object: UInt32, _ param: UInt32, _ value: Int32, flags: Bytes = controlFlagsSurface) {
        var msg: Bytes = [controlLead] + flags
        msg.append(u32: object)
        msg.append(u32: param)
        msg.append(u32: UInt32(bitPattern: value))
        if ready || param == paramTrackSubscribe || param == paramTrackActivate { write(msg) }
    }

    public func sendSoftkey(_ key: SoftKey, pressed: Bool) {
        var msg: Bytes = [softkeyLead, key.bank, key.key, softkeySub]
        msg.append(u32: pressed ? 1 : 0)
        sendRaw(msg)
    }

    /// Select soft-key grid page `page` (0-based) as the iPad does after a navigation key (S2: `00 13 a2 00 [page]`).
    /// HYPOTHESIS: the iPad then re-registers the page's icons (`88`); whether EuControl needs that is untested.
    public func selectSoftkeyPage(_ page: UInt32) {
        var msg = softkeyPageSelect
        msg.append(u32: page)
        sendRaw(msg)
    }

    public func sendTransport(_ button: UInt8, value: UInt32 = 1) {
        var msg: Bytes = [transportLead, transportKind, button, transportCommand]
        msg.append(u32: value)
        sendRaw(msg)
    }
}

import Foundation
import Network

/// EuControl's two TCP connections to the emulated surface, and its Bonjour advertisement. EuControl (the client)
/// opens a data connection, then a heartbeat connection. Close the iPad app first: EuControl accepts one Avid Control.
/// Confined to the engine queue: every callback is delivered on it.
public final class EuconServer: @unchecked Sendable {
    public let surface: EuconSurface
    private let queue: DispatchQueue
    private var listener: NWListener?
    private var data: NWConnection?, heartbeat: NWConnection?

    public init(surface: EuconSurface, queue: DispatchQueue) {
        (self.surface, self.queue) = (surface, queue)
        surface.write = { [weak self] bytes in
            self?.data?.send(content: Data(bytes), completion: .contentProcessed { error in
                if let error { Log.write(.warning, "eucon", "send failed: \(error)") }
            })
        }
        surface.schedule = { delay, work in queue.asyncAfter(deadline: .now() + delay, execute: work) }
    }

    /// Listen on `port` (0 = any) and, if `advertise`, publish the Bonjour service EuControl looks for.
    public func start(port: UInt16 = euconPort, advertise: Bool = true) throws {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true        // small control messages must go out at once: Nagle + delayed ACKs made knobs laggy
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.allowLocalEndpointReuse = true
        let listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: port) ?? .any)
        if advertise {
            let name = surfaceName(surface.lmac)
            let lmac = surface.lmac.map { String(format: "%02X", $0) }.joined(separator: "-")
            let txt = NWTXTRecord(["d": "1", "hbs": "1", "lmac": lmac, "Port": "\(port)", "version": euconVersionTXT])
            listener.service = NWListener.Service(name: "Avid Control (\(name)) \(name.suffix(4))", type: euconService,
                                                  domain: "local", txtRecord: txt)
            Log.write(.info, "eucon", "advertising \(name) on \(euconService) port \(port)")
        }
        listener.newConnectionHandler = { [weak self] in self?.accept($0) }
        listener.stateUpdateHandler = { state in
            if case .failed(let error) = state { Log.write(.error, "eucon", "listener failed: \(error)") }
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    public var port: UInt16? { listener?.port?.rawValue }

    public func stop() {
        listener?.cancel()
        dataEnded()
    }

    private func accept(_ connection: NWConnection) {
        let isData = data == nil
        Log.write(.info, "eucon", "connection from \(connection.endpoint) (\(isData ? "data" : "heartbeat"))")
        if isData {
            data = connection
            connection.stateUpdateHandler = { [weak self, weak connection] state in
                guard let self, let connection else { return }
                switch state {
                case .ready:
                    surface.connect(localIP: Self.localIPv4(connection))
                    receive(connection)
                case .failed, .cancelled:
                    if data === connection { dataEnded() }
                default: break
                }
            }
        } else {
            heartbeat = connection
            connection.stateUpdateHandler = { [weak self, weak connection] state in
                if case .ready = state, let connection { self?.beat(connection) }
            }
            discard(connection)
        }
        connection.start(queue: queue)
    }

    private func receive(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: maxReceiveBytes) { [weak self] content, _, isComplete, error in
            guard let self, data === connection else { return }
            if let content { surface.feed(Bytes(content)) }
            if isComplete || error != nil {
                Log.write(.warning, "eucon", "EuControl closed the data connection\(error.map { ": \($0)" } ?? "")")
                dataEnded()
            } else {
                receive(connection)
            }
        }
    }

    /// Stop sending into a closed socket, and drop the heartbeat too so EuControl reconnects from scratch, as it does
    /// when the bridge restarts. Left alone, EuControl kept the heartbeat and never came back (2026-11-17).
    private func dataEnded() {
        surface.disconnect()
        data?.cancel()
        heartbeat?.cancel()
        (data, heartbeat) = (nil, nil)
    }

    private func beat(_ connection: NWConnection) {
        guard heartbeat === connection else { return }
        connection.send(content: Data(euconHeartbeat), completion: .idempotent)
        queue.asyncAfter(deadline: .now() + euconHeartbeatS) { [weak self] in self?.beat(connection) }
    }

    private func discard(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: maxReceiveBytes) { [weak self] _, _, isComplete, error in
            if !isComplete && error == nil { self?.discard(connection) }
        }
    }

    private static func localIPv4(_ connection: NWConnection) -> Bytes {
        if case .hostPort(.ipv4(let address), _) = connection.currentPath?.localEndpoint { return Bytes(address.rawValue) }
        return [0, 0, 0, 0]
    }
}

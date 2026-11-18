import Foundation
import Network
import Testing
@testable import DCommandKit

@Suite struct Server {
    @Test func greetsThenAnswersTheHelloOverTCP() async throws {
        let queue = DispatchQueue(label: "engine")
        let server = EuconServer(surface: EuconSurface(), queue: queue)
        try server.start(port: 0, advertise: false)
        defer { server.stop() }
        for _ in 0..<100 where server.port == nil || server.port == 0 { try await Task.sleep(for: .milliseconds(10)) }
        let port = try #require(server.port)

        let client = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        let received = Received()
        client.start(queue: DispatchQueue(label: "client"))
        func read() {
            client.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, done, _ in
                if let data { received.append(Bytes(data)) }
                if !done { read() }
            }
        }
        read()
        try await received.wait(atLeast: Handshake.greeting.count)
        #expect(received.bytes == Handshake.greeting)
        client.send(content: Data([clientHelloLead] + Bytes(repeating: 0, count: 79)), completion: .idempotent)
        let expected = Handshake.greeting.count + 80 + Handshake.initState.count * 8
        try await received.wait(atLeast: expected)
        #expect(received.bytes.slice(8, 88).slice(16, 22) == bridgeLMAC)        // our surface ID in the reply
        #expect(received.bytes.count == expected)
        client.cancel()
    }
}

private final class Received: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Bytes()
    var bytes: Bytes { lock.withLock { data } }
    func append(_ chunk: Bytes) { lock.withLock { data += chunk } }
    func wait(atLeast n: Int) async throws {
        for _ in 0..<300 where bytes.count < n { try await Task.sleep(for: .milliseconds(10)) }
    }
}

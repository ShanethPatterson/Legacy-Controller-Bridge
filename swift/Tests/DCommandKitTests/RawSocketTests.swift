import Foundation
import Testing
@testable import DCommandKit

@Suite struct InterfaceMAC {
    @Test func matchesIfconfig() throws {
        let ifconfig = Process()
        ifconfig.executableURL = URL(fileURLWithPath: "/sbin/ifconfig")
        ifconfig.arguments = ["en0"]
        let pipe = Pipe()
        ifconfig.standardOutput = pipe
        try ifconfig.run()
        ifconfig.waitUntilExit()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let ether = output.split(separator: "\n").first { $0.contains("ether ") }!.split(separator: " ")[1]
        #expect(try interfaceMAC("en0").map { String(format: "%02x", $0) }.joined(separator: ":") == ether)
        #expect(throws: SystemError.self) { try interfaceMAC("nope0") }
    }
}

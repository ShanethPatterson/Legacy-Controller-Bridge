import Darwin

/// Raw Ethernet send/receive through macOS BPF. Needs read/write on /dev/bpf* (access_bpf group).
public protocol FrameIO: AnyObject {
    var mac: Bytes { get }
    func send(_ frame: Bytes) throws
    func recv(timeout: Double) throws -> [Bytes]
    func close()
}

public struct SystemError: Error, CustomStringConvertible {
    public let call: String, code: Int32
    public var description: String { "\(call): \(String(cString: strerror(code)))" }
}

// <net/bpf.h> ioctl encodings (_IOW/_IOR) for 64-bit macOS.
private let biocSetIf: UInt = 0x8020426C, biocImmediate: UInt = 0x80044270, biocSHdrCmplt: UInt = 0x80044275
private let biocSSeeSent: UInt = 0x80044277, biocGBLen: UInt = 0x40044266
private let bpfDeviceCount = 256, bpfAlignment = 4, ifreqSize = 32
private let bpfHeaderLen = 18                // timeval32 (8), caplen u32, datalen u32, hdrlen u16

public final class RawSocket: FrameIO {
    public let mac: Bytes
    private let fd: Int32
    private let bufferLen: Int

    public init(interface: String) throws {
        fd = try Self.openBPF()
        do {
            var ifreq = Bytes(interface.utf8.prefix(ifreqSize - 1)) + Bytes(repeating: 0, count: ifreqSize)
            try Self.ioctl(fd, biocSetIf, &ifreq)
            var one: UInt32 = 1, zero: UInt32 = 0, length: UInt32 = 0
            try Self.ioctl(fd, biocImmediate, &one)
            try Self.ioctl(fd, biocSHdrCmplt, &one)             // we supply the source MAC
            try Self.ioctl(fd, biocSSeeSent, &zero)             // don't loop our own frames back
            try Self.ioctl(fd, biocGBLen, &length)
            bufferLen = Int(length)
            mac = try interfaceMAC(interface)
        } catch {
            Darwin.close(fd)
            throw error
        }
    }

    public func send(_ frame: Bytes) throws {
        guard frame.withUnsafeBytes({ Darwin.write(fd, $0.baseAddress, $0.count) }) == frame.count else {
            throw SystemError(call: "write", code: errno)
        }
    }

    /// Frames available within `timeout` seconds (possibly several per read).
    public func recv(timeout: Double) throws -> [Bytes] {
        var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let ready = poll(&pfd, 1, Int32(timeout * 1000))
        guard ready > 0 else {
            if ready < 0 && errno != EINTR { throw SystemError(call: "poll", code: errno) }
            return []
        }
        var buf = Bytes(repeating: 0, count: bufferLen)
        let n = buf.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
        guard n >= 0 else { throw SystemError(call: "read", code: errno) }
        var frames: [Bytes] = [], i = 0
        while i + bpfHeaderLen <= n {                           // bpf_hdr fields are host (little) endian
            let caplen = Int(buf[i + 8]) | Int(buf[i + 9]) << 8 | Int(buf[i + 10]) << 16 | Int(buf[i + 11]) << 24
            let hdrlen = Int(buf[i + 16]) | Int(buf[i + 17]) << 8
            frames.append(buf.slice(i + hdrlen, i + hdrlen + caplen))
            i += (hdrlen + caplen + bpfAlignment - 1) & ~(bpfAlignment - 1)
        }
        return frames
    }

    public func close() { Darwin.close(fd) }

    private static func openBPF() throws -> Int32 {
        for n in 0..<bpfDeviceCount {
            let fd = open("/dev/bpf\(n)", O_RDWR)
            if fd >= 0 { return fd }
            if errno != EBUSY { throw SystemError(call: "open /dev/bpf\(n)", code: errno) }   // busy: try the next
        }
        throw SystemError(call: "open /dev/bpf*", code: EBUSY)
    }

    private static func ioctl<T>(_ fd: Int32, _ request: UInt, _ value: inout T) throws {
        try check(withUnsafeMutablePointer(to: &value) { Darwin.ioctl(fd, request, $0) }, request)
    }

    // An Array must pass its element storage: the generic version would hand the kernel the Array struct itself.
    private static func ioctl(_ fd: Int32, _ request: UInt, _ bytes: inout Bytes) throws {
        try check(bytes.withUnsafeMutableBytes { Darwin.ioctl(fd, request, $0.baseAddress!) }, request)
    }

    private static func check(_ result: Int32, _ request: UInt) throws {
        guard result == 0 else { throw SystemError(call: "ioctl \(String(request, radix: 16))", code: errno) }
    }
}

/// The interface's MAC from its AF_LINK address.
public func interfaceMAC(_ interface: String) throws -> Bytes {
    var list: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&list) == 0 else { throw SystemError(call: "getifaddrs", code: errno) }
    defer { freeifaddrs(list) }
    var cursor = list
    while let entry = cursor?.pointee {
        defer { cursor = entry.ifa_next }
        guard String(cString: entry.ifa_name) == interface, let addr = entry.ifa_addr,
              addr.pointee.sa_family == UInt8(AF_LINK) else { continue }
        return addr.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { dl in
            // sdl_data is declared 12 bytes but holds name + address, which can run past it.
            let start = UnsafeRawPointer(dl) + MemoryLayout<sockaddr_dl>.offset(of: \.sdl_data)! + Int(dl.pointee.sdl_nlen)
            return Bytes(UnsafeRawBufferPointer(start: start, count: Int(dl.pointee.sdl_alen)))
        }
    }
    throw SystemError(call: "no MAC for \(interface)", code: ENXIO)
}

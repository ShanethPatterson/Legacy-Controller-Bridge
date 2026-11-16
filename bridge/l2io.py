"""Raw Ethernet send/receive through macOS BPF. Needs read/write on /dev/bpf* (access_bpf group)."""

from __future__ import annotations

import errno
import fcntl
import os
import select
import struct

from bridge.constants import (
    BIOCGBLEN, BIOCIMMEDIATE, BIOCSETIF, BIOCSHDRCMPLT, BIOCSSEESENT, BPF_ALIGNMENT,
    BPF_DEVICE_COUNT, IFREQ_SIZE,
)

BPF_HDR = struct.Struct("=IIIIH")      # tstamp sec, usec (timeval32), caplen, datalen, hdrlen


def _open_bpf() -> int:
    for n in range(BPF_DEVICE_COUNT):
        try:
            return os.open(f"/dev/bpf{n}", os.O_RDWR)
        except OSError as e:
            if e.errno != errno.EBUSY:     # device in use by another reader; try the next one
                raise
    raise OSError("no free /dev/bpf device")


def interface_mac(interface: str) -> bytes:
    """Read the interface MAC from ifconfig output (no extra dependency)."""
    out = os.popen(f"ifconfig {interface}").read()
    for line in out.splitlines():
        parts = line.split()
        if parts and parts[0] == "ether":
            return bytes.fromhex(parts[1].replace(":", ""))
    raise OSError(f"no MAC for {interface}")


class RawSocket:
    def __init__(self, interface: str):
        self.fd = _open_bpf()
        fcntl.ioctl(self.fd, BIOCSETIF, struct.pack(f"{IFREQ_SIZE}s", interface.encode()))
        for request in (BIOCIMMEDIATE, BIOCSHDRCMPLT):
            fcntl.ioctl(self.fd, request, struct.pack("I", 1))
        fcntl.ioctl(self.fd, BIOCSSEESENT, struct.pack("I", 0))
        self.buffer_len = struct.unpack("I", fcntl.ioctl(self.fd, BIOCGBLEN, struct.pack("I", 0)))[0]
        self.mac = interface_mac(interface)

    def send(self, frame: bytes) -> None:
        os.write(self.fd, frame)

    def recv(self, timeout: float) -> list[bytes]:
        """Frames available within `timeout` seconds (possibly several per read)."""
        ready, _, _ = select.select([self.fd], [], [], timeout)
        if not ready:
            return []
        buf, frames, i = os.read(self.fd, self.buffer_len), [], 0
        while i + BPF_HDR.size <= len(buf):
            _, _, caplen, _, hdrlen = BPF_HDR.unpack_from(buf, i)
            frames.append(buf[i + hdrlen:i + hdrlen + caplen])
            i += (hdrlen + caplen + BPF_ALIGNMENT - 1) & ~(BPF_ALIGNMENT - 1)
        return frames

    def close(self) -> None:
        os.close(self.fd)

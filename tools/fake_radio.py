#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""An ExpressLRS receiver on a serial port, for tests without a radio: 250 packets a second (CRSF) on a pseudo-terminal.

  tools/fake_radio.py STICKS LINK     (as root, LINK=/dev/ttyACM9: fpvNOW looks for /dev/ttyACM* and ttyUSB*)

STICKS is a file that is read again for each packet: roll pitch throttle yaw (-1 .. 1), arm (0, 1), link quality (0: not
heard) and, if there, reset (channel 6; 0, 1). "0 0 -1 0 0 98" is a radio at rest: echo that into it to begin with."""
import os, pty, sys, time, tty


def crc(b):
    c = 0
    for x in b:
        c ^= x
        for _ in range(8):
            c = (c << 1 ^ 0xD5) & 255 if c & 128 else c << 1 & 255
    return c


def frame(kind, payload):
    b = bytes([kind]) + bytes(payload)
    return bytes([0xC8, len(b) + 1]) + b + bytes([crc(b)])


if len(sys.argv) != 3:
    sys.exit(__doc__)
sticks, link = sys.argv[1:]
if os.path.exists(link) and not os.path.islink(link):
    sys.exit(link + " is a real one")
ours, theirs = pty.openpty()
tty.setraw(theirs)
os.set_blocking(ours, False)
if os.path.islink(link):
    os.unlink(link)
os.symlink(os.ttyname(theirs), link)
try:
    k = 0
    while True:
        try:
            v = [float(x) for x in open(sticks).read().split()]
        except (OSError, ValueError):
            v = []
        if len(v) >= 6: # (else it is being written)
            ch = [int(992 + 819 * x) for x in v[:4]] + [1792 if v[4] else 191, 1792 if len(v) > 6 and v[6] else 191] + [992] * 10
            bits = sum((c & 2047) << (11 * i) for i, c in enumerate(ch))
            try:
                if k % 10 == 0:
                    os.write(ours, frame(0x14, [60, 0, int(v[5]), 12, 0, 5, 2, 0, 0, 0]))
                os.write(ours, frame(0x16, bits.to_bytes(22, "little")))
            except BlockingIOError: # (nobody reads)
                pass
        k += 1
        time.sleep(0.004)
except KeyboardInterrupt:
    pass
finally:
    os.unlink(link)

#!/usr/bin/env python3
"""
TRNG register control via /dev/mem (Linux on Zynq PS).
Requires root. Maps the AXI-Lite peripheral base address into userspace.

Usage:
    sudo python3 trng_ctrl.py status
    sudo python3 trng_ctrl.py enable
    sudo python3 trng_ctrl.py disable
    sudo python3 trng_ctrl.py reseed
    sudo python3 trng_ctrl.py src [all|chua|zener|rf]
    sudo python3 trng_ctrl.py bypass [on|off]
"""

import sys
import mmap
import struct
import argparse

# Must match Vivado block design AXI peripheral address
TRNG_BASE   = 0x43C0_0000
PAGE_SIZE   = 4096

REG_CTRL    = 0x00
REG_STATUS  = 0x04
REG_BITS_LO = 0x08
REG_VERSION = 0x0C

SRC_MAP = {"all": 0, "chua": 1, "zener": 2, "rf": 3}


class TRNGRegs:
    def __init__(self, base: int = TRNG_BASE):
        self._fd   = open("/dev/mem", "r+b")
        self._mm   = mmap.mmap(self._fd.fileno(), PAGE_SIZE,
                               offset=base & ~(PAGE_SIZE - 1))
        self._off  = base & (PAGE_SIZE - 1)

    def _rd(self, reg: int) -> int:
        self._mm.seek(self._off + reg)
        return struct.unpack("<I", self._mm.read(4))[0]

    def _wr(self, reg: int, val: int) -> None:
        self._mm.seek(self._off + reg)
        self._mm.write(struct.pack("<I", val & 0xFFFF_FFFF))

    def ctrl(self) -> int:    return self._rd(REG_CTRL)
    def status(self) -> int:  return self._rd(REG_STATUS)
    def bits(self) -> int:    return self._rd(REG_BITS_LO)
    def version(self) -> int: return self._rd(REG_VERSION)

    def set_ctrl(self, enable=None, bypass=None, reseed=False, src=None) -> None:
        c = self.ctrl()
        if enable  is not None: c = (c & ~1)   | (1 if enable else 0)
        if bypass  is not None: c = (c & ~2)   | (2 if bypass else 0)
        if reseed:               c = c | 4
        if src     is not None:  c = (c & ~0x18) | (SRC_MAP[src] << 3)
        self._wr(REG_CTRL, c)

    def close(self):
        self._mm.close()
        self._fd.close()


def print_status(r: TRNGRegs) -> None:
    s   = r.status()
    c   = r.ctrl()
    ver = r.version()
    hok = s & 0x7
    print(f"TRNG v{ver>>16}.{ver&0xFFFF}")
    print(f"  Enabled   : {'yes' if c & 1 else 'no'}")
    print(f"  Bypass    : {'yes' if c & 2 else 'no'}")
    print(f"  Src select: {['all','chua','zener','rf'][(c>>3)&3]}")
    print(f"  Health OK : chua={'ok' if hok&1 else 'FAIL'}  "
          f"zener={'ok' if hok&2 else 'FAIL'}  rf={'ok' if hok&4 else 'FAIL'}")
    print(f"  Alarm     : {'YES' if s & 8 else 'no'}")
    print(f"  RCT fail  : 0x{(s>>4)&0xFF:02X}")
    print(f"  APT fail  : 0x{(s>>12)&0xFF:02X}")
    print(f"  Bits out  : {r.bits():,}")


def main() -> None:
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="cmd")
    sub.add_parser("status")
    sub.add_parser("enable")
    sub.add_parser("disable")
    sub.add_parser("reseed")
    p_src = sub.add_parser("src"); p_src.add_argument("which", choices=SRC_MAP)
    p_bp  = sub.add_parser("bypass"); p_bp.add_argument("state", choices=["on","off"])
    args = parser.parse_args()

    r = TRNGRegs()
    try:
        if   args.cmd == "status":  print_status(r)
        elif args.cmd == "enable":  r.set_ctrl(enable=True);  print("enabled")
        elif args.cmd == "disable": r.set_ctrl(enable=False); print("disabled")
        elif args.cmd == "reseed":  r.set_ctrl(reseed=True);  print("reseed triggered")
        elif args.cmd == "src":     r.set_ctrl(src=args.which); print(f"src={args.which}")
        elif args.cmd == "bypass":  r.set_ctrl(bypass=(args.state=="on")); print(f"bypass={args.state}")
        else: parser.print_help()
    finally:
        r.close()


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""
Capture random bitstream from TRNG UART and write to binary file.
Optionally runs NIST STS on the captured data via subprocess.
"""

import argparse
import serial
import sys
import time
from pathlib import Path


def capture(port: str, baud: int, num_bytes: int, out_path: Path) -> None:
    print(f"Opening {port} @ {baud} baud — capturing {num_bytes} bytes")
    with serial.Serial(port, baud, timeout=5) as ser, open(out_path, "wb") as f:
        received = 0
        start = time.time()
        while received < num_bytes:
            chunk = ser.read(min(4096, num_bytes - received))
            if not chunk:
                print("Timeout — no data received", file=sys.stderr)
                sys.exit(1)
            f.write(chunk)
            received += len(chunk)
            elapsed = time.time() - start
            rate = received / elapsed if elapsed > 0 else 0
            print(f"\r{received}/{num_bytes} bytes  {rate:.0f} B/s  ", end="", flush=True)
        print(f"\nCaptured {received} bytes → {out_path}")


def run_nist_sts(binary_path: Path, sts_dir: Path) -> None:
    import subprocess, os
    assess = sts_dir / "assess"
    if not assess.exists():
        print("NIST STS binary not found at", assess)
        return

    input_script = f"0\n{binary_path}\n1\n{binary_path.stat().st_size * 8}\n0\n"
    result = subprocess.run(
        [str(assess), str(binary_path.stat().st_size * 8)],
        input=input_script,
        capture_output=True,
        text=True,
        cwd=sts_dir,
    )
    print(result.stdout[-3000:])  # tail of output
    if result.returncode != 0:
        print("STS error:", result.stderr[:500], file=sys.stderr)


def main() -> None:
    parser = argparse.ArgumentParser(description="TRNG host capture tool")
    parser.add_argument("--port",  default="/dev/ttyUSB1", help="UART port")
    parser.add_argument("--baud",  type=int, default=115200)
    parser.add_argument("--bytes", type=int, default=1_000_000, help="bytes to capture")
    parser.add_argument("--out",   default="trng_output.bin", help="output file")
    parser.add_argument("--nist",  default="", help="path to NIST STS directory (optional)")
    args = parser.parse_args()

    out = Path(args.out)
    capture(args.port, args.baud, args.bytes, out)

    if args.nist:
        run_nist_sts(out, Path(args.nist))


if __name__ == "__main__":
    main()

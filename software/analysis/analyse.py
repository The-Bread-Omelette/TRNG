#!/usr/bin/env python3
"""
Offline statistical analysis of TRNG binary output.
Runs before sending to NIST STS — quick sanity checks.
"""

import sys
import math
import argparse
import struct
from pathlib import Path
from collections import Counter


def load_bits(path: Path) -> list[int]:
    data = path.read_bytes()
    bits = []
    for byte in data:
        for i in range(7, -1, -1):
            bits.append((byte >> i) & 1)
    return bits


def monobit_test(bits: list[int]) -> tuple[float, bool]:
    n = len(bits)
    s = sum(1 if b else -1 for b in bits)
    s_obs = abs(s) / math.sqrt(n)
    # p-value approximation via erfc
    import math
    p = math.erfc(s_obs / math.sqrt(2))
    return p, p >= 0.01


def runs_test(bits: list[int]) -> tuple[float, bool]:
    n = len(bits)
    pi = sum(bits) / n
    if abs(pi - 0.5) >= 2 / math.sqrt(n):
        return 0.0, False
    v = 1 + sum(1 for i in range(n - 1) if bits[i] != bits[i + 1])
    p = math.erfc(abs(v - 2 * n * pi * (1 - pi)) /
                  (2 * math.sqrt(2 * n) * pi * (1 - pi)))
    return p, p >= 0.01


def block_frequency_test(bits: list[int], m: int = 128) -> tuple[float, bool]:
    n = len(bits)
    n_blocks = n // m
    chi_sq = 0.0
    for i in range(n_blocks):
        block = bits[i * m:(i + 1) * m]
        pi_i = sum(block) / m
        chi_sq += (pi_i - 0.5) ** 2
    chi_sq *= 4 * m
    # p-value via incomplete gamma (scipy if available, else approx)
    try:
        from scipy.stats import chi2
        p = 1 - chi2.cdf(chi_sq, df=n_blocks)
    except ImportError:
        p = math.exp(-chi_sq / 2)  # rough approximation
    return p, p >= 0.01


def serial_correlation(bits: list[int], lag: int = 1) -> float:
    n = len(bits)
    mean = sum(bits) / n
    num = sum((bits[i] - mean) * (bits[i + lag] - mean) for i in range(n - lag))
    den = sum((b - mean) ** 2 for b in bits)
    return num / den if den > 0 else 0.0


def byte_distribution(data: bytes) -> dict:
    counts = Counter(data)
    expected = len(data) / 256
    chi_sq = sum((counts.get(b, 0) - expected) ** 2 / expected for b in range(256))
    return {"chi_sq": chi_sq, "pass": chi_sq < 310.46}  # p=0.01, df=255


def entropy_estimate(data: bytes) -> float:
    counts = Counter(data)
    n = len(data)
    return -sum((c / n) * math.log2(c / n) for c in counts.values() if c > 0)


def longest_run_of_ones(bits: list[int]) -> int:
    max_run = cur = 0
    for b in bits:
        cur = cur + 1 if b else 0
        max_run = max(max_run, cur)
    return max_run


def main() -> None:
    parser = argparse.ArgumentParser(description="TRNG output analysis")
    parser.add_argument("file", help="binary file from TRNG")
    parser.add_argument("--sample", type=int, default=1_000_000,
                        help="max bits to analyse")
    args = parser.parse_args()

    path = Path(args.file)
    if not path.exists():
        print(f"File not found: {path}", file=sys.stderr)
        sys.exit(1)

    data = path.read_bytes()
    bits = load_bits(path)[:args.sample]
    n = len(bits)

    print(f"\nTRNG Analysis — {path.name}")
    print(f"  Bytes: {len(data):,}  Bits analysed: {n:,}\n")

    # Bit balance
    ones = sum(bits)
    zeros = n - ones
    bias = abs(ones - zeros) / n
    print(f"Bit balance:  1s={ones/n*100:.3f}%  0s={zeros/n*100:.3f}%  bias={bias:.6f}")
    print(f"  {'PASS' if bias < 0.01 else 'FAIL'}  (threshold: <1%)\n")

    # Shannon entropy
    ent = entropy_estimate(data[:args.sample // 8])
    print(f"Byte entropy: {ent:.6f} bits/byte  (ideal: 8.000000)")
    print(f"  {'PASS' if ent > 7.9 else 'FAIL'}  (threshold: >7.9)\n")

    # Monobit
    p, ok = monobit_test(bits)
    print(f"NIST Monobit:  p={p:.6f}  {'PASS' if ok else 'FAIL'}")

    # Runs
    p, ok = runs_test(bits)
    print(f"NIST Runs:     p={p:.6f}  {'PASS' if ok else 'FAIL'}")

    # Block frequency
    p, ok = block_frequency_test(bits)
    print(f"Block Freq:    p={p:.6f}  {'PASS' if ok else 'FAIL'}")

    # Serial correlation
    sc = serial_correlation(bits)
    print(f"Serial corr (lag=1): {sc:.6f}  {'PASS' if abs(sc) < 0.01 else 'FAIL'}")

    # Byte chi-square
    res = byte_distribution(data[:args.sample // 8])
    print(f"Byte chi-sq:   {res['chi_sq']:.2f}/310.46  {'PASS' if res['pass'] else 'FAIL'}")

    # Longest run
    lr = longest_run_of_ones(bits[:20000])
    print(f"Longest run of 1s (first 20k bits): {lr}  {'PASS' if lr < 36 else 'WARN'}")

    print()


if __name__ == "__main__":
    main()

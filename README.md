# Triple-Source TRNG — Zynq Z7-20

Hardware true random number generator combining three independent physical entropy sources, SHA-3/Keccak-1600 post-processing, and an AES-256-CTR DRBG output stage. Validated against NIST SP800-90A/B.

## Architecture

```
Chua's Circuit  ─┐
Zener Avalanche ─┼→ ADC0804 → Von Neumann × 3 → XOR Combiner
RF Antenna      ─┘                                     │
                                              Keccak-1600 Sponge (SHA3-256)
                                                         │
                                              AES-256-CTR DRBG (SP800-90A)
                                                    │          │
                                                 UART TX    AXI4-Stream → DMA
```

**Entropy pipeline:**
1. Three ADC0804 ICs sample independent physical noise sources at ~10 kHz
2. Von Neumann extraction removes first-order bias in hardware (FPGA gate logic)
3. Keccak-1600 sponge (SHA3-256 mode) conditions 1088-bit rate blocks → 256-bit seeds
4. AES-256-CTR DRBG stretches seeds to high-throughput output (NIST SP800-90A §10.2.1)
5. NIST SP800-90B continuous health tests (RCT + APT) run in parallel on all three sources

**FPGA:** Xilinx Zynq Z7-20 (XC7Z020-CLG484), 100 MHz PL clock
**Interface:** AXI4-Lite registers (PS control), AXI4-Stream + DMA (bulk output), UART (streaming to host)

## Repository Layout

```
rtl/
  top/            trng_top.v              — system integration
  entropy/        adc0804_ctrl.v          — ADC0804 FSM sequencer
                  von_neumann_extractor.v — parallel VN debias
                  entropy_combiner.v      — XOR combiner with src mux
  conditioning/   keccak_conditioner.v   — Keccak-1600 sponge (SHA3-256)
                  aes_ctr_drbg.v         — AES-256-CTR DRBG
                  aes_round.v            — AES round function
                  aes_sbox.v             — FIPS 197 S-box LUT
                  aes256_keysched.v      — AES-256 key expansion
  health/         entropy_health_monitor.v — RCT + APT per SP800-90B
  interface/      trng_axi_regs.v        — AXI4-Lite CSR block
                  axis_output_fifo.v     — async FIFO + AXI4-Stream
                  uart_tx.v              — 8N1 UART transmitter

sim/
  tb/             tb_trng_top.v          — full system testbench
                  tb_keccak.v            — Keccak known-answer test
                  tb_vn_extractor.v      — VN bias test
  sim_all.tcl     — run all TBs in Vivado xsim

constraints/
  trng_z720.xdc   — pin assignments, false paths

scripts/
  create_project.tcl  — Vivado project setup
  create_bd.tcl       — PS7 + AXI + DMA block design

software/
  host/
    capture.py      — UART capture + NIST STS launcher
    trng_ctrl.py    — /dev/mem register control (Linux PS)
  analysis/
    analyse.py      — offline statistical tests
```

## Build

**Vivado project:**
```bash
vivado -mode batch -source scripts/create_project.tcl
```
Then open `vivado_proj/trng_z720.xpr`, run synthesis + implementation, generate bitstream.

**Simulation:**
```bash
vivado -mode batch -source sim/sim_all.tcl
```

**Capture (on host PC):**
```bash
pip install pyserial
python3 software/host/capture.py --port /dev/ttyUSB1 --bytes 1000000 --out trng.bin
python3 software/analysis/analyse.py trng.bin
```

**Register control (on Zynq Linux):**
```bash
sudo python3 software/host/trng_ctrl.py status
sudo python3 software/host/trng_ctrl.py src all
sudo python3 software/host/trng_ctrl.py reseed
```

## AXI Register Map

| Offset | Name     | Access | Description |
|--------|----------|--------|-------------|
| 0x00   | CTRL     | RW     | [0]=enable [1]=bypass_drbg [2]=reseed_force [4:3]=src_sel |
| 0x04   | STATUS   | RO     | [2:0]=health_ok [3]=alarm [11:4]=rct_fail [19:12]=apt_fail |
| 0x08   | BITS_LO  | RO     | Bits generated (running count) |
| 0x0C   | VERSION  | RO     | 0x0001_0001 |

## Health Monitor Thresholds (NIST SP800-90B Table 1, H=0.5, α=2⁻²⁰)

| Test | Parameter | Value |
|------|-----------|-------|
| RCT  | C (cutoff) | 41 consecutive identical bits |
| APT  | W (window) | 512 samples |
| APT  | B (threshold) | 410 occurrences |

## Component Justifications

**Why three sources?** Degradation in any one source (temperature drift, Zener exiting avalanche, Chua locking to periodic orbit) is statistically diluted. Matches HSM practice per BSI AIS-31.

**Why Keccak over SHA-256?** Keccak's sponge construction naturally handles variable-length entropy absorption without padding complexity. The rate/capacity split gives provable security against side-channel reconstruction of internal state.

**Why AES-CTR-DRBG over raw Keccak output?** AES-CTR-DRBG provides forward secrecy and backtracking resistance per SP800-90A — if an adversary observes output, they cannot reconstruct prior output. Raw Keccak squeeze does not provide this without additional state separation.

**Why FPGA over microcontroller?** Parallel 8-bit ADC bus capture requires deterministic simultaneous sampling. Sequential CPU cannot guarantee zero timing jitter across 8 pins. Von Neumann extraction and health monitoring run as gate-level logic, not ISR code.

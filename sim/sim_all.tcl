#!/usr/bin/env tclsh
# Run all TRNG testbenches in Vivado xsim
# Usage: vivado -mode batch -source sim_all.tcl

set RTL_DIR  "../../rtl"
set TB_DIR   "../tb"
set OUT_DIR  "./xsim_out"

proc compile_and_run {tb_name src_list} {
    global OUT_DIR
    set cmd "xvlog -sv $src_list"
    exec {*}$cmd
    exec xelab -debug typical $tb_name -s ${tb_name}_sim
    exec xsim ${tb_name}_sim -R -log ${OUT_DIR}/${tb_name}.log
    puts "\n=== $tb_name done — see ${OUT_DIR}/${tb_name}.log ===\n"
}

file mkdir $OUT_DIR

set common_rtl [list \
    $RTL_DIR/entropy/adc0804_ctrl.v \
    $RTL_DIR/entropy/von_neumann_extractor.v \
    $RTL_DIR/entropy/entropy_combiner.v \
    $RTL_DIR/conditioning/aes_sbox.v \
    $RTL_DIR/conditioning/aes_round.v \
    $RTL_DIR/conditioning/aes256_keysched.v \
    $RTL_DIR/conditioning/aes_ctr_drbg.v \
    $RTL_DIR/conditioning/keccak_conditioner.v \
    $RTL_DIR/health/entropy_health_monitor.v \
    $RTL_DIR/interface/uart_tx.v \
    $RTL_DIR/interface/trng_axi_regs.v \
    $RTL_DIR/interface/axis_output_fifo.v \
    $RTL_DIR/top/trng_top.v \
]

# VN extractor test
compile_and_run tb_vn_extractor [concat $RTL_DIR/entropy/von_neumann_extractor.v \
    $TB_DIR/tb_vn_extractor.v]

# Keccak test
compile_and_run tb_keccak [concat $RTL_DIR/conditioning/keccak_conditioner.v \
    $TB_DIR/tb_keccak.v]

# Full system test
compile_and_run tb_trng_top [concat $common_rtl $TB_DIR/tb_trng_top.v]

puts "All simulations complete."

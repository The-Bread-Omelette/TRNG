# Create Vivado project for TRNG on Zynq Z7-20
# Usage: vivado -mode batch -source create_project.tcl

set PROJ_NAME   trng_z720
set PROJ_DIR    ./vivado_proj
set PART        xc7z020clg484-1

create_project $PROJ_NAME $PROJ_DIR -part $PART -force

set_property target_language Verilog [current_project]

# Add RTL sources
set rtl_files [glob -r ../rtl -include *.v]
add_files -fileset sources_1 $rtl_files
set_property top trng_top [current_fileset]

# Add constraints
add_files -fileset constrs_1 ../constraints/trng_z720.xdc

# Add simulation sources
add_files -fileset sim_1 [glob ../sim/tb/*.v]
set_property top tb_trng_top [get_filesets sim_1]

# Block design: PS7 + AXI interconnect + TRNG PL wrapper
source create_bd.tcl

# Synthesis strategy
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]
set_property STEPS.SYNTH_DESIGN.ARGS.FLATTEN_HIERARCHY rebuilt [get_runs synth_1]
set_property STEPS.SYNTH_DESIGN.ARGS.DIRECTIVE PerformanceOptimized [get_runs synth_1]

# Implementation
set_property strategy Performance_ExplorePostRoutePhysOpt [get_runs impl_1]

puts "Project created at $PROJ_DIR/$PROJ_NAME.xpr"
puts "Run: open_project $PROJ_DIR/$PROJ_NAME.xpr"

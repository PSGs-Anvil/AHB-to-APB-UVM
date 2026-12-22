onerror {quit -code 1}
if {![file isdirectory work]} {vlib work}
vlog -sv +incdir+. bridge_rtl.v top.sv
vsim -sv_seed 23 -voptargs=+acc work.top
log -r /top/bus/*
run -all
quit -f

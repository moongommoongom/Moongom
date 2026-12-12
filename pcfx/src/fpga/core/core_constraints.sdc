// MODIFIED for PCFX Pocket 0.8 (2026-12-13): Analogue openFPGA core template adapted to wire in the PC-FX core.

#
# PC-FX core constraints (read by apf/apf_constraints.sdc after derive_pll_clocks)
#

# All pcfx_pll outputs come from one VCO and are related to each other
# (clk_sys, clk_sdram = 3x, clk_vid = 2x, clk_pix = 1/2, same edges), so they
# share one group. Everything else is asynchronous to them.
set pcfx_clks [get_clocks {ic|pcfx|pll|altera_pll_i|*}]

set_clock_groups -asynchronous \
 -group { bridge_spiclk } \
 -group { clk_74a } \
 -group { clk_74b } \
 -group $pcfx_clks

# ---- SDRAM, ported from the MiSTer rtl/mem/sdram.sdc (v3) --------------------
set sdram_ctrl_clk_pin {ic|pcfx|pll|altera_pll_i|cyclonev_pll|counter[1].output_counter|divclk}
set sdram_ctrl_clk [get_clocks $sdram_ctrl_clk_pin]
if {[get_collection_size $sdram_ctrl_clk] == 0} {
	post_message -type error "core_constraints.sdc: no SDRAM controller clock matched"
}

# SDRAM_CLK leaves the chip inverted from the controller clock.
create_generated_clock -name sdram_clk_pin -invert \
	-source [get_pins $sdram_ctrl_clk_pin] \
	[get_ports {dram_clk}]

set sdram_out_ports [get_ports {dram_cke dram_a[*] dram_ba[*] dram_dqm[*] dram_cas_n dram_ras_n dram_we_n dram_dq[*]}]
set_output_delay -clock sdram_clk_pin -max 1.500 $sdram_out_ports
set_output_delay -clock sdram_clk_pin -min -0.800 $sdram_out_ports

# clk_cap is phase stepped at run time and pcfx_memory calibrates the capture
# in hardware, so the pin-to-cell path has no static check. Cell to the
# 32 capture registers is bounded instead.
set_false_path -from [get_ports {dram_dq[*]}] -to [get_registers {*|altddio_in:u_sdram_dq_capture|*}]
set sdram_cap_cells [get_registers -nowarn {*|altddio_in:u_sdram_dq_capture|*}]
# Fabric fallback (sdram.sv without SYNTHESIS): same clk_cap -> clk budget.
set sdram_cap_cells [add_to_collection $sdram_cap_cells [get_registers -nowarn {*|sdram:u_sdram|dq_capture_h_q[*] *|sdram:u_sdram|dq_align_l_q[*]}]]
set sdram_cap_regs  [get_registers -nowarn {*|sdram:u_sdram|dq_cap_q[*]}]
for {set i 16} {$i < 32} {incr i} {
	set sdram_cap_regs [add_to_collection $sdram_cap_regs [get_registers -nowarn "*|pcfx_memory:*|mr_q\[$i\]"]]
}
if {[get_collection_size $sdram_cap_cells] > 0 && [get_collection_size $sdram_cap_regs] > 0} {
	# One clk_sdram period plus the 0.97 ns clk_sdram phase lead in pcfx_pll
	# (max_delay drops PLL phase, so it is added back here).
	set_max_delay -from $sdram_cap_cells -to $sdram_cap_regs 8.730
	set_min_delay -from $sdram_cap_cells -to $sdram_cap_regs -15.000
}

# Controller <-> board handoffs: the memory word (mr_q) is held for three
# controller clocks, write data (wp_d / cp_d) is set up two board clocks ahead.
set board_clks [remove_from_collection $pcfx_clks $sdram_ctrl_clk]
set mr_q_regs [get_registers -nowarn {*|pcfx_memory:*|mr_q[*]}]
if {[get_collection_size $mr_q_regs] > 0} {
	set_multicycle_path -setup -start 3 -from $mr_q_regs -to $board_clks
	set_multicycle_path -hold -start 2 -from $mr_q_regs -to $board_clks
}
set wp_d_regs [get_registers -nowarn {*|pcfx_memory:*|wp_d[*] *|pcfx_memory:*|cp_d[*]}]
if {[get_collection_size $wp_d_regs] > 0} {
	# clk_sdram runs 0.97 ns late (pcfx_pll), so the clock that used to be
	# the second after k is now the third: setup 3, hold back to the first.
	set_multicycle_path -setup -end 3 -from $board_clks -to $wp_d_regs
	set_multicycle_path -hold -end 1 -from $board_clks -to $wp_d_regs
}
# clk_sdram is shifted 0.97 ns late: the clk_sdram edge right after a
# clk_sys edge k is the one that used to coincide with k, and the design
# samples clk_sys signals on the edge after that. Setup is checked there;
# the default hold then lands on the 0.97 ns edge, which must still see the
# old value.
set sys_clk [get_clocks {ic|pcfx|pll|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}]
set_multicycle_path -setup -end 2 -from $sys_clk -to $sdram_ctrl_clk
# The socket samples (pcfx_memory s_*) load on every clk_sdram edge but are
# read only between p1 and p2, so the 0.97 ns edge may already catch the
# new value: their hold goes back one clk_sdram clock. Every other
# clk_sys -> clk_sdram register (ce_sck_q, freeze, KRAM requests, ...) keeps
# the default hold on the 0.97 ns edge.
set sock_regs [get_registers -nowarn {*|pcfx_memory:*|s_*}]
if {[get_collection_size $sock_regs] > 0} {
	set_multicycle_path -hold -end 1 -from $sys_clk -to $sock_regs
}
# Bulk / background ports (save_slot): 4-phase, the fields are set with or
# before req and only change after ack, so a field caught one clk_sdram
# edge early is harmless; req itself keeps the default hold.
set port_regs [get_registers -nowarn {*|pcfx_memory:*|bkq_addr[*] *|pcfx_memory:*|bkq_d[*] *|pcfx_memory:*|bkq_be[*] *|pcfx_memory:*|bkq_we *|pcfx_memory:*|bgq_addr[*] *|pcfx_memory:*|bgq_d[*] *|pcfx_memory:*|bgq_we}]
if {[get_collection_size $port_regs] > 0} {
	set_multicycle_path -hold -end 1 -from $sys_clk -to $port_regs
}

set ans_src [get_registers -nowarn {*|pcfx_memory:*|cp_hold[*] *|pcfx_memory:*|k_hold[*]}]
set ans_dst [get_registers -nowarn {*|pcfx_memory:*|rom_q[*] *|pcfx_memory:*|fx_q[*] *|pcfx_memory:*|ka_q[*] *|pcfx_memory:*|kb_q[*]}]
if {[get_collection_size $ans_src] > 0 && [get_collection_size $ans_dst] > 0} {
	set_multicycle_path -hold -start 1 -from $ans_src -to $ans_dst
}

# Quasi-static clk_sys signals into the SDRAM controller: run (the clock
# enable gate, 0 -> 1 once after reset with savestates off) and board_reset.
# Their clk_sys -> clk_sdram paths were the worst left in v5 (~1.15 ns PLL
# counter skew on top of one clk_sdram period).
set qs_regs [get_registers -nowarn {*pcfx_pocket:pcfx|run* *pcfx_pocket:pcfx|board_reset*}]
if {[get_collection_size $qs_regs] > 0} {
	set_false_path -from $qs_regs -to $sdram_ctrl_clk
}

# CPU clock-enable multicycle, as in the MiSTer PCFX.sdc.
set cpu_ce_regs [get_registers -nowarn {*|NECv810:u_cpu|*}]
set cpu_fast_regs [get_registers -nowarn {
	*|NECv810:u_cpu|necv810_regfile:u_gpr|*
	*|NECv810:u_cpu|necv810_integer_engine:u_int|addend_q*
	*|NECv810:u_cpu|necv810_integer_engine:u_int|multiplicand3_q*
	*|NECv810:u_cpu|necv810_bus_engine:u_bus|ready_s_q*
	*|NECv810:u_cpu|necv810_bus_engine:u_bus|szrq_s_q*
	*|NECv810:u_cpu|necv810_bus_engine:u_bus|hldrq_s_q*
	*|NECv810:u_cpu|necv810_bus_engine:u_bus|early_*
	*|NECv810:u_cpu|hold_data_q*
	*|NECv810:u_cpu|trace_valid_o*
	*|NECv810:u_cpu|*altsyncram*
}]
set cpu_ce_regs [remove_from_collection $cpu_ce_regs $cpu_fast_regs]
if {[get_collection_size $cpu_ce_regs] > 0} {
	set_multicycle_path -setup 2 -from $cpu_ce_regs -to $cpu_ce_regs
	set_multicycle_path -hold 1 -from $cpu_ce_regs -to $cpu_ce_regs
}

# SRAM (VDC VRAM) pin timing: not constrained yet.

# ---- KRAM in cellular RAM (PCFX_KRAM_PSRAM): the parts run asynchronously
# and pcfx_kram_psram gives every edge whole clk_sdram periods of margin
# (see its header), so the pins carry no clock relationship.
set_false_path -to   [get_ports {cram0_* cram1_*}]
set_false_path -from [get_ports {cram0_dq[*] cram1_dq[*]}]

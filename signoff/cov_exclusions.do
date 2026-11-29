# =============================================================================
# Code-coverage exclusions (Questa). Apply after merging:
#   vsim -c -viewcov merged.ucdb -do signoff/cov_exclusions.do
# Every exclusion needs a comment explaining why the code is unreachable.
# TEMPLATE: option spelling of 'coverage exclude' differs between Questa
# releases - check 'help coverage exclude' in your version before relying on it.
# =============================================================================
# FSM default branches: state register is 2 bits, all encodings decoded; the
# default exists for synthesis safety only (WB_WR_STATE_LEGAL proves it unused).
coverage exclude -scope /tb_top/dut/u_wr_ctrl -ftrans state_q -comment "illegal encoding 2'b11, unreachable (WB_WR_STATE_LEGAL)"
# Unused sideband inputs (AxLOCK/CACHE/PROT/QOS) never toggle by design (spec 3.7)
coverage exclude -scope /tb_top/dut -togglenode s_axi_awcache s_axi_arcache s_axi_awqos s_axi_arqos -comment "ignored inputs, spec 3.7"
coverage save merged_excluded.ucdb
quit -f


# Top-level module name
NAME		:= top

USERNAME	:= $(shell whoami)
DIR_TMP		:= /tmp/$(USERNAME)verilog


default:
	@echo
	@echo "Make targets. Either change module name in Makefile line 16 or add the"
	@echo "text 'NAME=xyz' after 'make' for simulation and synthesis targets below."
	@echo "  make                     			print this help summary"
	@echo "  make clean               			deletes some generated files"
	@echo "  make cleanall            			deletes all generated files"
	@echo "Make targets for synthesis"
	@echo "  make NAME=<top level module name> synth	synthesize top level module"
	@echo
	@echo "Synthesis Procedure:"
	@echo "  1) add all modules to be synthesized to file xyz.vfs"
	@echo "  2) 'make NAME=xyz synth'"
	@echo

dc-$(NAME).tcl: dc-template.tcl $(NAME).vfs Makefile
	@echo "===== Making a new dc-$(NAME).tcl"
	awk '/BEFORE_ANALYZE_SECTION/ {exit} {print}' dc-template.tcl | sed 's/prac/$(NAME)/' | sed 's/dc-template.tcl/dc-$(NAME).tcl/' > dc-$(NAME).tcl
	grep -v '#' $(NAME).vfs | grep '.*\.v' | awk '{print "analyze -format verilog " $$1}' >> dc-$(NAME).tcl
	awk '/AFTER_ANALYZE_SECTION/,EOF' dc-template.tcl | grep -v 'AFTER_ANALYZE_SECTION' | sed 's/prac/$(NAME)/' >> dc-$(NAME).tcl
	@echo "===== New dc-$(NAME).tcl ready"
	@echo 

synth: dc-$(NAME).tcl
	dc_shell -f dc-$(NAME).tcl | tee $(NAME).logs

# Remove generated files
clean:
	rm -f  *.mr
	rm -f  *-verilog.pvl
	rm -f  *-verilog.syn
	rm -f  default.svf
	rm -f  simv
	rm -rf simv.daidir
	rm -f  vcs.key
	rm -rf simv.daidir/
	rm -rf $(DIR_TMP)
	rm -rf INCA_libs/

cleanall: clean
	rm -f $(NAME).area
	rm -f $(NAME).cell
	rm -f dc-$(NAME).tcl
	rm -f $(NAME).db
	rm -f $(NAME).hier
	rm -f $(NAME).history
	rm -f $(NAME).log
	rm -f $(NAME).logs
	rm -f $(NAME).logs.clean
	rm -f $(NAME).logv
	rm -f $(NAME).net
	rm -f $(NAME).pow
	rm -f $(NAME).tim
	rm -f $(NAME).vg
	rm -f $(NAME).dsn
	rm -f $(NAME).trn
	rm -f $(NAME).vpd
	rm -f command.log

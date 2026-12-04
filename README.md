# DVS-PG: per-PE dynamic voltage scaling and power gating for a row-stationary CNN accelerator

Source and scripts for *A Post-Route Per-Processing Element Dynamic Voltage Scaling and Power
Gating Macro for Row-Stationary CNN Accelerators* (Yue Yang, Aaron Stillmaker).

The design is a 7x7 row-stationary processing-element (PE) array in which each PE is assigned,
once per tile pass, to one of three supply rails (1.25 V, 1.10 V, 0.95 V) or power-gated OFF,
according to how many non-zero multiply-accumulate (MAC) operations it has to do.

| Design | Level | Folder |
|---|---|---|
| Fixed-voltage baseline accelerator | Full chip, post-route | `Synthesis/1_baseline_top`, `innovus/1_baseline_top` |
| Baseline PE | Single macro, post-route | `Synthesis/3_baseline_PE`, `innovus/3_baseline_PE` |
| DVS-PG PE | Single macro with UPF, post-route | `Synthesis/4_dvs_pg_PE`, `innovus/4_dvs_pg_PE` |
| DVS-PG array | RTL; power estimated from the PE macro | `RTL/`, `python/` |

## Requirements

- Nangate 45 nm Open Cell Library (FreePDK45, PDKv1_3_v2010_12), including the low-power cells.
  The scripts expect it under `/synopsys/Nangate_FreePDK45/NangateOpenCellLibrary_PDKv1_3_v2010_12`;
  change `LIBROOT` in `innovus/power_common.tcl`, the paths in each `innovus/*/*.view` and
  `1_init_design.cmd`, and each `Synthesis/*/.synopsys_dc.setup` if it is elsewhere.
- Synopsys Design Compiler (S-2021.06), Cadence Innovus 20.1 (Voltus for the IR-drop step).
- A Verilog simulator: ModelSim/Questa or Cadence Xcelium.
- Python 3 with NumPy and Matplotlib; PyTorch and torchvision for the VGG-16 evaluation.

## Layout

| Folder | Contents |
|---|---|
| `RTL/` | Synthesizable Verilog of the DVS-PG accelerator; testbenches in `RTL/tb/` |
| `Synthesis/` | One Design Compiler run per design, each with its own RTL snapshot ([README](Synthesis/README.md)) |
| `innovus/` | One place-and-route run per design ([README](innovus/README.md)) |
| `python/` | Golden reference, RTL verification, and the array-level power evaluation |

Folder numbers are the same in `Synthesis/` and `innovus/`: each place-and-route run picks up the
netlist written by the synthesis folder of the same name, so run the synthesis first.

## RTL

| File | Description |
|---|---|
| `top.v` | Accelerator top level: global buffer, control unit and 7x7 PE cluster; exports the per-PE power-switch and isolation controls. |
| `control_unit.v` | Top-level FSM and tile sequencer with the per-PE utilization monitor. Counts each PE's non-zero MACs for the coming pass and applies Algorithm 1 (HI above 10, MED from 5 to 10, LO below 5, OFF at zero or for an idle column); inserts the eight-cycle rail-settling stall. |
| `PE_RS_Cluster_multicast.v` | 7x7 PE array with multicast weight and activation distribution and row-wise partial-sum accumulation; masks the outputs of gated PEs. |
| `PE_RS.v` | PE macro: scratchpad, MAC, operand multiplexer and controller; decodes the 2-bit rail select into the three header `sleep` signals and `iso_en`. |
| `pe_ctrl.v` | Row-stationary FSM for one PE: weight load, activation load and compute. |
| `SPad.v` | Per-PE scratchpad, a flip-flop register file of 16 words. |
| `MAC.v`, `mux2.v` | 16-bit multiply-accumulate unit and its operand multiplexer. |
| `GLB_simple.v` | Global buffer with activation, weight and partial-sum banks. |
| `tb/accelerator_top_sv_TB.sv` | Full-accelerator test: a 14x14 feature map and a 3x3 kernel in four tile passes (expected output from `python/gold_reference.py`). |
| `tb/alg1_check_TB.sv` | Self-checking test of the rail assignment against Algorithm 1 for random non-zero patterns. |

Known limitation: a PE that is power-gated for a pass loses the kernel row held in its
scratchpad. Kernel rows are loaded once per row tile and reused across column tiles, so a
power-aware implementation must reload or retain them; this RTL does neither.

## Reproducing the results

1. RTL verification of a full 224x224 convolution (1,024 tile passes), bit-exact against Python:

       python python/verify_224.py --run              # ModelSim/Questa
       python python/verify_224.py --run --sim xrun   # Xcelium

2. Synthesis, then place and route of each design (see the two folder READMEs):

       cd Synthesis/<folder> && dc_shell -f dc-top.tcl | tee top.logs
       cd innovus/<folder>   && ./run_all.sh

3. Array-level estimate under VGG-16 (global 50% L1 magnitude pruning, 100 ImageNette
   validation images; needs the torchvision `vgg16-397923af.pth` weights):

       cd python && mkdir -p results
       python array_avg.py --weights vgg16-397923af.pth --val <imagenette>/val --out results
       python summarize.py --npz results/nz_hist.npz --out results 
       python prune_accuracy.py vgg16-397923af.pth <imagenette>/val

   `summarize.py` takes the post-route per-PE powers from constants at the top of the file. 

## Results reported in the paper

All power is on the 1.80 ns (556 MHz) clock at the tool-default switching activity of 0.2.

| Design | 1.25 V | 1.10 V | 0.95 V | Gated OFF | Cell area | Footprint |
|---|---|---|---|---|---|---|
| Baseline PE (mean of six runs) | 5.159 mW | 3.525 mW | 2.540 mW | n/a | 4,278 um2 | 7,158 um2 |
| DVS-PG PE (mean of six runs) | 12.879 mW | 8.656 mW | 6.128 mW | 0.761 mW | 7,552 um2 | 8,575 um2 |

The baseline full chip has 318,894 um2 of cells on a 0.477 mm2 die and meets setup and hold at
1.80 ns, with the inputs held 0.40 ns after the clock edge. The estimated DVS-PG array power
under VGG-16 is 152.7 mW, against 252.8 mW for 49 baseline PEs at 1.25 V and 124.5 mW at 0.95 V.

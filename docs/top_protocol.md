# ISP Top Level: Interface and Protocol (draft)

Group 9, EE4292 IC Lab Fall 2026. RTL: `hdl/ISP_TOP.v` (module `ISP`).
Port names follow the user manual (ver2). Status: rough version, updated 2026-12-10 (line buffers moved to off-chip SRAMs, section 3a).

## 1. Ports

| Group | Dir | Name | Width | Description |
|---|---|---|---|---|
| System | in | `clk` | 1 | Clock, target 200 MHz |
| | in | `s_rst_n` | 1 | Synchronous reset, active low |
| Control | in | `enable` | 1 | Start one frame. 1-cycle pulse, only seen while `busy = 0` |
| | out | `busy` | 1 | High from the cycle after `enable` until the frame is written |
| | out | `done` | 1 | 1-cycle pulse after the last output pixel is written |
| Instruction | in | `img_width` | 3 | Width code, sampled with `enable` (table in 4.) |
| | in | `img_height` | 3 | Height code, sampled with `enable` |
| Data | in | `sram_in_data` | 12 | Bayer pixel from Input SRAM (1-cycle read latency) |
| | out | `sram_out_wdata` | 24 | `{R[7:0], G[7:0], B[7:0]}` to Output SRAM |
| SRAM ctrl | out | `sram_in_addr` | 21 | Input SRAM read address (raster index `row*W + col`) |
| | out | `sram_out_addr` | 21 | Output SRAM write address (raster index) |
| | out | `sram_out_wen` | 1 | Output SRAM write enable, active low |
| Line SRAM 0 (bilateral) | out | `sram_lb0_raddr` | 11 | Read address (column), read every cycle |
| | in | `sram_lb0_rdata` | 48 | `{r-4, r-3, r-2, r-1}` 12 bit each, 1 cycle after `raddr` |
| | out | `sram_lb0_waddr` | 11 | Write address (column) |
| | out | `sram_lb0_wdata` | 48 | `{r-3, r-2, r-1, new pixel}` (column shifted up by one row) |
| | out | `sram_lb0_wen` | 1 | Write enable, active low |
| Line SRAM 1 (demosaic) | | `sram_lb1_*` | | Same as line SRAM 0 |
| Config | in | `cfg_valid` | 1 | Configuration write request |
| | out | `cfg_ready` | 1 | High while idle (`busy = 0`) |
| | in | `cfg_addr` | 10 | Register word address |
| | in | `cfg_wdata` | 32 | Write data |

## 2. Protocol

1. **Reset.** Hold `s_rst_n = 0` for at least 1 clock edge. All configuration registers go to their default values.
2. **Configure (optional).** While `cfg_ready = 1`, drive `cfg_valid`, `cfg_addr`, `cfg_wdata`. A write happens on every rising edge where `cfg_valid && cfg_ready`, so back-to-back writes take one cycle each. Writes are not accepted while `busy = 1`; registers keep their values between frames.
3. **Start.** Put the image size codes on `img_width` / `img_height` and pulse `enable` for one cycle. The codes only need to be valid in that cycle.
4. **Run.** `busy` rises in the next cycle. The ISP then
   - reads the Input SRAM at addresses `0 .. W*H-1`, one per cycle, raster order. Data is expected on `sram_in_data` one cycle after the address (synchronous SRAM read);
   - writes RGB results to the Output SRAM at addresses `0 .. W*H-1`, raster order, one per cycle, with `sram_out_wen = 0` in each write cycle.
   - The input image must stay unchanged in the Input SRAM until `done`.
5. **Finish.** In the cycle after the last write, `done = 1` for one cycle and `busy` falls in the same cycle. A new `enable` (and new config writes) can be given from that cycle on.

```
clk        _|‾|_|‾|_|‾|_|‾|_|‾|_ ... _|‾|_|‾|_|‾|_
cfg_valid  ‾‾‾‾‾‾‾‾\_____________ ... ______________
cfg_ready  ‾‾‾‾‾‾‾‾‾‾‾‾\_________ ... ______/‾‾‾‾‾‾‾
enable     ________/‾‾‾\_________ ... ______________
busy       ____________/‾‾‾‾‾‾‾‾ ... ‾‾‾‾‾‾\_______
done       ______________________ ... ______/‾‾‾\___
```

Latency and throughput (measured in RTL simulation with the current stubs):
- 1 pixel/cycle input and output, no stalls.
- Cycles from `enable` to `done` = `W*H + 2W + ~12`. For 1920x1080: 2,077,452 cycles = 10.39 ms at 200 MHz.
- Each real 5x5 window stage (bilateral, demosaic) adds about `2W + 2` cycles of latency. With the real bilateral filter, expect `W*H + 4W + small` cycles.

## 3. Internal stream interface (between stages)

Every stage has the same minimal interface, so a stub can be replaced by the real module without changing the top:

```
input  s_rst_n              // per-frame core reset (core_rst_n from the top)
input  [10:0] img_w, img_h  // image size in pixels, stable during a frame
input  in_valid,  in_data   // one pixel per valid cycle, raster order
output out_valid, out_data  // registered outputs
```

- **Start only at the top.** `enable` starts the top FSM. In the INIT cycle the top pulls `core_rst_n` low for one cycle, which clears every stage (counters, valid flags). There is no `frame_start` port in the stages.
- **Valid only.** The sender drives `valid`; there is no `ready` / back-pressure, because no stage ever stalls: the read controller streams 1 pixel/cycle, the output SRAM accepts 1 write/cycle, and window stages (bilateral, demosaic) fill their line buffers while still accepting a pixel every cycle. Gaps (`in_valid = 0`) are allowed.
- **Done only from the last layer.** Middle stages have no `done`. Each window stage counts rows/columns itself, runs its own flush cycles after the last input pixel (see `demosaic.v`), then waits for the next reset. The last stage (`gamma`) counts its output pixels and pulses `frame_done` with the last pixel; the top turns that into the external `done`.
- **What the frame reset must not clear.** `cfg_regs` and the AWB gain registers stay on the global `s_rst_n` (AWB gets it as `gain_rst_n`), so the configuration and the frame-update gains survive from one frame to the next. AWB finds its own end of frame with a pixel counter.
- Data widths: Bayer 12 bit; RGB between demosaic and gamma is three separate 12-bit buses R, G, B (demosaic `R_pixel/G_pixel/B_pixel`, AWB/CCM/GAMMA `r_*/g_*/b_*`); gamma output 8 bit per channel, packed `{R, G, B}` = 24 bit for the output SRAM.

## 3a. Off-chip line buffer SRAMs

No SRAM macro is available, and 4 lines x 1920 x 12 bit as flip-flops would be about 92k FFs per window stage, so the line buffers are outside the chip (modeled in the testbench by `sim/sram_2p_model.v`). One SRAM per 5x5 window stage: `lb0` = bilateral (stub for now: read parked at 0, never written), `lb1` = demosaic.

SRAM type: two-port (1 read port + 1 write port), 1920 words x 48 bit, one write enable. About 11.5 KB each.

- **FIFO per column.** The word of column `c` holds rows r-1 .. r-4 of that column, `{r-4, r-3, r-2, r-1}`, newest in the low 12 bits. When the stage consumes column `c` of row r, it writes back `{r-3, r-2, r-1, pixel r}`: the oldest row drops out and the new pixel enters at the bottom. No rotation mux, but the write is the whole 48-bit word (chosen by Owen 2026-12-10).
- **Read.** Synchronous: `rdata` = `mem[raddr]` of the previous rising edge. The stage reads every cycle; it drives the address of the column it will consume next (`col + 1`, wrapping at `img_w`, or the same column again if the stream stalls). `img_w` is a run-time value, depth is always 1920.
- **Write.** Registered: `waddr`, `wdata` and `wen` are captured together in the cycle the column is consumed (the `rdata` of that same column), and reach the SRAM one cycle later. The read and the write in one cycle are never the same address (write is one column behind).
- **Throughput.** 1 read + 1 write per cycle, so the stage still takes 1 pixel/cycle. Latency of the stage does not change.
- **Content between frames.** Not cleared. Rows that are not yet written in a frame are never used (mirror padding at the top border).
- **Pins.** 11 + 48 + 11 + 48 + 1 = 119 per SRAM, 238 for both (the rest of the top has 134).
- **Not allowed:** a single-port SRAM (needs a read and a write every cycle).

## 4. Image size codes (provisional, agreed 2026-12-07)

Defined only in `hdl/img_size_dec.v`.

| Code | Width | Height |
|---|---|---|
| 0 | 64 | 64 |
| 1 | 128 | 128 |
| 2 | 256 | 256 |
| 3 | 512 | 512 |
| 4 | 640 | 480 |
| 5 | 1280 | 720 |
| 6 | 1920 | 1080 |
| 7 | reserved (decoded as 64) | reserved (decoded as 64) |

RTL constraints: 5 <= W <= 1920, H >= 5, even sizes keep the RGGB phase.

## 5. Configuration register map (draft)

| Address | Name | Bits | Default |
|---|---|---|---|
| 0x000-0x003 | BLC black level R, Gr, Gb, B | [11:0] | 0 |
| 0x004 | BLC digital gain | [15:0], format TBD | 0x1000 |
| 0x010-0x01F | Bilateral spatial weights | reserved | |
| 0x020-0x03F | Bilateral range-weight LUT | reserved | |
| 0x040 | AWB control, bit0 = auto (1) / manual (0) | [0] | 1 |
| 0x041-0x043 | AWB manual gain R, G, B | [15:0], format TBD | 0x1000 |
| 0x044-0x045 | AWB statistic threshold low, high | [11:0] | 0, 0xFFF |
| 0x050-0x058 | CCM c00, c01, c02, c10, ..., c22 | [15:0] signed, format TBD | identity |
| 0x100-0x140 | Gamma LUT R (65 points) | reserved | |
| 0x180-0x1C0 | Gamma LUT G (65 points) | reserved | |
| 0x200-0x240 | Gamma LUT B (65 points) | reserved | |

## 6. Simulation

```
cd sim
python3 gen_pattern.py --w 64 --h 64 --out pat
# demosaic unit test (bit exact vs. MHC reference inside the testbench)
# self-checking, random + corner patterns, preset sizes; FULL_SIZE_TEST=1 adds 720p and 1080p
iverilog -g2005 -Ptb_demosaic.FULL_SIZE_TEST=0 -o tb_dm tb_demosaic.v ../hdl/demosaic.v sram_2p_model.v && vvp tb_dm
# full top + behavioral SRAMs (size code 0 = 64x64)
iverilog -g2005 -DWC=0 -DHC=0 -DW=64 -DH=64 -o tb_isp tb_ISP.v sram_model.v sram_2p_model.v ../hdl/*.v && vvp tb_isp
```
With VCS: `vcs -full64 -R +v2k +define+WC=0+HC=0+W=64+H=64 tb_ISP.v sram_model.v sram_2p_model.v ../hdl/*.v`.
(`../hdl/*.v` must not contain unfinished files; `hdl/user_demosaic.v` also defines module `demosaic`, so list files explicitly while it exists.)

## 7. Open items

- Fixed-point formats of BLC gain, AWB gains, CCM coefficients.
- Implement BLC, bilateral, AWB (frame update), CCM, gamma; LUT storage in `cfg_regs.v`.
- Line buffers: done (off-chip two-port SRAM, 3a). `hdl/line_buffer.v` is no longer used by `demosaic.v`.
- Bilateral: use the `lb0` port with the same FIFO scheme as `demosaic.v`.
- `golden_isp.hex` from `gen_pattern.py` still models the old stub pipeline, so `tb_ISP` reports mismatches now that AWB/CCM/GAMMA are real; the Python model needs the new stages.
- `demosaic.v` does the MHC kernels in one cycle; add a pipeline stage if 200 MHz timing fails.

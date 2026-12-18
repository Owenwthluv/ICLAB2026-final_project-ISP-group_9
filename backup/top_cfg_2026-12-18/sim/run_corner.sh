#!/bin/sh
# Corner-case ISP regression: extreme input images, 3 frames each (one size per pattern).
# Usage: sh run_corner.sh [sizes...]      e.g. sh run_corner.sh 0 2   (default 0 2)
set -e
cd "$(dirname "$0")"
SIZES=${*:-"0 2"}
PATTERNS="zero max bl checker colcheck noise ramp stripe cast sparse spikes"
iverilog -g2001 -o isp_sim tb_ISP.v ../hdl/ISP_TOP_draft.v ../hdl/BLC.v ../hdl/img_size_dec.v \
    ../hdl/DN.v ../hdl/DN/*.v ../hdl/demosaic.v ../hdl/AWB.v ../hdl/Divider.v \
    ../hdl/CCM.v ../hdl/GAMMA.v ../hdl/GAMMA_LUT.v
for s in $SIZES; do
    for p in $PATTERNS; do
        python3 gen_isp.py --size $s --pattern $p --frames 3 --out pat_c_$p$s > /dev/null
        r=$(vvp -n isp_sim +PAT=pat_c_$p$s +SIZE=$s +FRAMES=3 +PROBE | grep -E "ALL PASS|FAIL" || true)
        echo "$p size$s: ${r:-NO RESULT}"
    done
done

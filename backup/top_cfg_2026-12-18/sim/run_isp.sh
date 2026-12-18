#!/bin/sh
# Full ISP regression with iverilog: synthetic patterns for all 5 sizes.
# Usage: sh run_isp.sh [sizes...]      e.g. sh run_isp.sh 0 2
#        RAW=photo.dng sh run_isp.sh 4  (use a RAW file instead of synthetic)
set -e
cd "$(dirname "$0")"
SIZES=${*:-"0 1 2 3 4"}
iverilog -g2001 -o isp_sim tb_ISP.v ../hdl/ISP_TOP_draft.v ../hdl/BLC.v ../hdl/img_size_dec.v \
    ../hdl/DN.v ../hdl/DN/*.v ../hdl/demosaic.v ../hdl/AWB.v ../hdl/Divider.v \
    ../hdl/CCM.v ../hdl/GAMMA.v ../hdl/GAMMA_LUT.v
for s in $SIZES; do
    if [ -n "$RAW" ]; then
        python3 gen_isp.py --size $s --raw "$RAW" --out pat_raw$s
        vvp -n isp_sim +PAT=pat_raw$s +SIZE=$s +PROBE | grep -v WARNING
    else
        python3 gen_isp.py --size $s --out pat_isp$s
        vvp -n isp_sim +PAT=pat_isp$s +SIZE=$s +PROBE | grep -v WARNING
    fi
done

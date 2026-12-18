#!/bin/sh
# Full ISP regression with iverilog, one pattern per size.
# A pattern = s_rst_n, cfg write (BL + CCM) once, then several images fed twice each.
# Usage: sh run_isp.sh [sizes...]      e.g. sh run_isp.sh 0 2
#        RAW=photo.dng sh run_isp.sh 4  (one RAW image instead of the synthetic ones)
set -e
cd "$(dirname "$0")"
SIZES=${*:-"0 1 2 3 4"}
BL="256,256,256,256"
CCM="1.6,-0.4,-0.2,-0.3,1.5,-0.2,-0.1,-0.6,1.7"
iverilog -g2001 -o isp_sim tb_ISP.v ../hdl/ISP_TOP_draft.v ../hdl/cfg_regs.v ../hdl/BLC.v \
    ../hdl/img_size_dec.v ../hdl/DN.v ../hdl/DN/*.v ../hdl/demosaic.v ../hdl/AWB.v \
    ../hdl/Divider.v ../hdl/CCM.v ../hdl/GAMMA.v ../hdl/GAMMA_LUT.v
for s in $SIZES; do
    if [ -n "$RAW" ]; then
        P=pat_raw$s
        rm -rf $P
        python3 gen_isp.py --size $s --raw "$RAW" --bl $BL --ccm=$CCM --out $P/img00
        cp $P/img00/cfg.hex $P/
        vvp -n isp_sim +PAT=$P +IMGS=1 +SIZE=$s +PROBE | grep -v WARNING
    else
        P=pat_isp$s
        rm -rf $P
        python3 gen_isp.py --size $s --seed 1 --bl $BL --ccm=$CCM --out $P/img00
        python3 gen_isp.py --size $s --seed 2 --bl $BL --ccm=$CCM --out $P/img01
        cp $P/img00/cfg.hex $P/
        vvp -n isp_sim +PAT=$P +IMGS=2 +SIZE=$s +PROBE | grep -v WARNING
    fi
done

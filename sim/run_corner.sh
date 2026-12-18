#!/bin/sh
# Corner-case ISP regression. Per size, two patterns (s_rst_n + cfg once each):
#   pat_c<s>   11 extreme images, default cfg (BL 256, CCM identity)
#   pat_cx<s>  extreme cfg: mixed BL 0/4095/100/1000, CCM with large negative
#              and saturating coefficients (clip to 0 and 4095)
# Usage: sh run_corner.sh [sizes...]      e.g. sh run_corner.sh 0 2   (default 0 2)
set -e
cd "$(dirname "$0")"
SIZES=${*:-"0 2"}
iverilog -g2001 -o isp_sim tb_ISP.v ../hdl/ISP_TOP_draft.v ../hdl/cfg_regs.v ../hdl/BLC.v \
    ../hdl/img_size_dec.v ../hdl/DN.v ../hdl/DN/*.v ../hdl/demosaic.v ../hdl/AWB.v \
    ../hdl/Divider.v ../hdl/CCM.v ../hdl/GAMMA.v ../hdl/GAMMA_LUT.v

make_pat() {
    # make_pat <dir> <size> <bl> <ccm> <patterns...>
    d=$1; s=$2; bl=$3; ccm=$4; shift 4
    rm -rf $d
    k=0
    for p in "$@"; do
        sub=$d/img$(printf %02d $k)
        python3 gen_isp.py --size $s --pattern $p --bl $bl --ccm=$ccm --out $sub > /dev/null
        k=$((k + 1))
    done
    cp $d/img00/cfg.hex $d/
    N_IMG=$k
}

for s in $SIZES; do
    make_pat pat_c$s $s 256,256,256,256 1,0,0,0,1,0,0,0,1 \
        zero max bl checker colcheck noise ramp stripe cast sparse spikes
    r=$(vvp -n isp_sim +PAT=pat_c$s +IMGS=$N_IMG +SIZE=$s +PROBE | grep -E "ALL PASS|FAIL" || true)
    echo "pat_c$s: ${r:-NO RESULT}"
    make_pat pat_cx$s $s 0,4095,100,1000 7.99,-8,0.5,-2,3,-0.75,0x7fff,0x8000,1 \
        noise max ramp checker
    r=$(vvp -n isp_sim +PAT=pat_cx$s +IMGS=$N_IMG +SIZE=$s +PROBE | grep -E "ALL PASS|FAIL" || true)
    echo "pat_cx$s: ${r:-NO RESULT}"
done

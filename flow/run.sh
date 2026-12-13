#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Usage: bash run.sh sim | gcd | uart
# Settings: PERIOD=<ns> UTIL=<percent> bash run.sh uart
set -euo pipefail
cd "$(dirname "$0")"
TARGET=${1:-uart}
YOSYS=${YOSYS:-"igny run yosys"}
OPENROAD=${OPENROAD:-"igny run openroad"}
IVERILOG=${IVERILOG:-"igny run iverilog"}
VVP=${VVP:-"igny run vvp"}
KLAYOUT=${KLAYOUT:-klayout}
RTL="$PWD/../rtl/uart.v $PWD/../rtl/uart_tx.v $PWD/../rtl/uart_rx.v"
mkdir -p ../results

if [ "$TARGET" = sim ]; then
  $IVERILOG -o ../results/tb_uart.vvp $RTL ../tb/tb_uart.v
  $VVP ../results/tb_uart.vvp | tee ../results/regression.log
  grep -q "ALL TESTS PASSED" ../results/regression.log
  exit 0
fi

bash setup_platform.sh
export PLATFORM_DIR="$PWD/orfs/flow/platforms/sky130hd"
case "$TARGET" in
  uart) export DESIGN=uart; VERILOG="$RTL" ;;
  gcd)  export DESIGN=gcd;  VERILOG="$PWD/orfs/flow/designs/src/gcd/gcd.v" ;;
  *)    echo "usage: bash run.sh sim|gcd|uart"; exit 1 ;;
esac
export CLK_PERIOD=${PERIOD:-10}   # ns: replace with your mentor's start value
export UTIL=${UTIL:-45}           # core utilization, percent
export OUT="$(cd ../results && pwd)/$TARGET/p${CLK_PERIOD}_u${UTIL}"
rm -rf "$OUT"
mkdir -p "$OUT"
START=$(date +%s)

# 1. Synthesis (hierarchy is kept so timing paths name uart_tx or uart_rx)
LIB="$PLATFORM_DIR/lib/sky130_fd_sc_hd__tt_025C_1v80.lib"
ABC_PS=$(awk "BEGIN { printf \"%d\", $CLK_PERIOD * 1000 }")
SKIP="-dont_use sky130_fd_sc_hd__probe* -dont_use sky130_fd_sc_hd__lpflow*"
{
  for f in $VERILOG; do echo "read_verilog $f"; done
  echo "synth -top $DESIGN"
  echo "dfflibmap -liberty $LIB $SKIP"
  echo "abc -liberty $LIB $SKIP -D $ABC_PS"
  echo "hilomap -hicell sky130_fd_sc_hd__conb_1 HI -locell sky130_fd_sc_hd__conb_1 LO"
  echo "setundef -zero"
  echo "splitnets"
  echo "opt_clean -purge"
  echo "tee -o $OUT/synth_stat.txt stat -liberty $LIB"
  echo "write_verilog -noattr -noexpr -nohex -nodec $OUT/synth.v"
} > "$OUT/synth.ys"
echo "Synthesis..."
$YOSYS -s "$OUT/synth.ys" > "$OUT/synth.log"

# 2. Place and route
$OPENROAD -exit pnr.tcl 2>&1 | tee "$OUT/pnr.log"

# 3. GDS
sed "s|<lef-files>.*</lef-files>|<lef-files>$PLATFORM_DIR/lef/sky130_fd_sc_hd.tlef</lef-files><lef-files>$PLATFORM_DIR/lef/sky130_fd_sc_hd_merged.lef</lef-files>|" \
  "$PLATFORM_DIR/sky130hd.lyt" > "$OUT/klayout.lyt"
$KLAYOUT -zz -rd orfs_util="$PWD/orfs/flow/util" -rd tech="$OUT/klayout.lyt" \
  -rd in_def="$OUT/final.def" -rd top="$DESIGN" \
  -rd cell_gds="$PLATFORM_DIR/gds/sky130_fd_sc_hd.gds" \
  -rd out_gds="$OUT/final.gds" -r gds.py > "$OUT/gds.log" 2>&1

echo "Run time: $(( $(date +%s) - START )) s" | tee "$OUT/runtime.txt"
echo "Router DRC violations: $(grep -c 'violation type' "$OUT/route_drc.rpt" || true)"
echo "Layout: $OUT/final.gds"

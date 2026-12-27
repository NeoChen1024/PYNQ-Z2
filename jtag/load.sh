#!/usr/bin/env sh
# Loads a bitstream into the PL of the PYNQ-Z2 over the USB-JTAG of the board (J8). It is gone at
# power-off, and no flash or card is touched. The logs (load.log, load.out, ports-close.out and
# ports-open.out) go beside the bitstream.
# If Linux runs on the PS, the design must have a PS7 cell, or the PS stops (docs/vivado.md).
# The ports between the PS and the PL are closed during the load (ports.tcl). Stop each program that
# uses the PL first.
#
#   [VIVADO=/path/to/vivado] sh load.sh design.bit
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
[ $# -eq 1 ] && [ -f "$1" ] || { echo "usage: sh load.sh design.bit" >&2; exit 2; }
bit="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
vivado="${VIVADO:-vivado}"
# xsdb is beside vivado, or XSDB names it.
xsdb="${XSDB:-$(dirname "$(command -v "$vivado")")/xsdb}"
cd "$(dirname "$bit")"

# Vivado and xsdb leave their servers running.
stop_servers() {
    pkill -u "$(id -u)" -x hw_server 2>/dev/null || true
    pkill -u "$(id -u)" -x cs_server 2>/dev/null || true
    sleep 1
}
ports() {
    "$xsdb" "$here/ports.tcl" "$1" >"ports-$1.out" 2>&1 </dev/null || true
    stop_servers
    grep -q "^PORTS=$1" "ports-$1.out"
}

if ! ports close; then
    echo "cannot close the ports between the PS and the PL; nothing loaded; see $(pwd)/ports-close.out" >&2
    echo "if it shows an AHB AP transaction error, power-cycle the board (docs/pl-interface.md)" >&2
    exit 1
fi
status=0
"$vivado" -mode batch -nojournal -log load.log -source "$here/load.tcl" -tclargs "$bit" >load.out 2>&1 </dev/null || status=$?
stop_servers
if [ "$status" -ne 0 ] || ! grep -q '^DONE=1' load.out; then
    # The ports stay closed, because the PL has no complete design.
    "$xsdb" "$here/release.tcl" >/dev/null 2>&1 </dev/null || true
    stop_servers
    echo "load failed; the ports to the PL stay closed; see $(pwd)/load.log" >&2
    exit 1
fi
# ports.tcl also clears the reset vector catch of the cores (release.tcl). The hw_server of Vivado is
# stopped first: if it stayed, it would set the catch again.
if ! ports open; then
    echo "loaded, but the ports to the PL are not open; see $(pwd)/ports-open.out" >&2
    exit 1
fi
echo "loaded $bit"

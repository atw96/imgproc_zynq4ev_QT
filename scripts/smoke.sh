#!/bin/bash
set -euo pipefail
BOARD="${BOARD_IP:-10.0.0.10}"
ssh -o ConnectTimeout=5 "root@$BOARD" "test -e /dev/fb0 && test -e /dev/ttyUL0 && ls /dev/i2c-* && ls /dev/uio* && pidof imgprocd && pidof imgproc-ui"
echo "INFO: smoke PASS"

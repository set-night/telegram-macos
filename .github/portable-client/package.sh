#!/bin/bash
set -euo pipefail
cd /var/tmp/portable-client/tree
[ -x "$CARGO_HOME/bin/cargo" ] || curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain 1.100.0 --no-modify-path
export PATH=$CARGO_HOME/bin:$PATH
rm -rf /var/tmp/package
mkdir /var/tmp/package
python3 package.py /var/tmp/package/Telegram-linux-x86_64
ls -l /var/tmp/package

#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-3-Clause
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
ncs=$(realpath "${1:?Usage: verify-ncs.sh NCS_WORKSPACE MRBC OUTPUT_DIR}")
mrbc=$(realpath "${2:?Specify the mrbc executable}")
out=$(realpath -m "${3:?Specify an output directory}")
version=v3.4.3

expect() {
  if [[ "$1" != "$2" ]]; then
    printf 'Expected %s, found %s\n' "$2" "$1" >&2
    exit 1
  fi
  printf 'Verified %s\n' "$1"
}

expect "$(git -C "$ncs/nrf" rev-parse HEAD)" 6df3695c42f7e3d0ae1d1a2632b3754c49e934f8
expect "$(git -C "$ncs/zephyr" rev-parse HEAD)" d3802faa1ae4b60a4434cd87329bd100164d8a91
launch=(nrfutil sdk-manager toolchain launch --ncs-version "$version"
        --install-dir "$(dirname "$ncs")" --chdir "$ncs" --)
expect "$("${launch[@]}" python3 --version)" 'Python 3.12.4'
expect "$("${launch[@]}" python3 -c 'import os; from pathlib import Path; print((Path(os.environ["ZEPHYR_SDK_INSTALL_DIR"]) / "sdk_version").read_text().strip())')" 1.0.1
mkdir -p "$out"
export CMAKE_BUILD_PARALLEL_LEVEL=${CMAKE_BUILD_PARALLEL_LEVEL:-2}
for target in native_sim qemu_cortex_m3; do
  toolchain=zephyr/gnu
  expected=13
  if [[ "$target" == native_sim ]]; then
    toolchain=host
    expected=12
  fi
  "${launch[@]}" env ZEPHYR_TOOLCHAIN_VARIANT="$toolchain" QEMU_BIN_PATH=/usr/bin \
    west twister -p "$target" -T "$repo/samples" -T "$repo/tests" \
    -x "EXTRA_ZEPHYR_MODULES=$repo" -x "MRUBYC_MRBC=$mrbc" \
    --jobs 2 --outdir "$out/twister-$target" --inline-logs
  "${launch[@]}" python3 -c '
import json
import sys
from pathlib import Path

suites = json.loads(Path(sys.argv[1]).read_text())["testsuites"]
passed = sum(suite["status"] == "passed" for suite in suites)
if passed != int(sys.argv[2]):
    sys.exit(f"Expected {sys.argv[2]} passing configurations, found {passed}")
' "$out/twister-$target/twister.json" "$expected"
done
for board in nrf52840dk/nrf52840 nrf54l15dk/nrf54l15/cpuapp; do
  "${launch[@]}" west build --no-sysbuild -p always -b "$board" \
    -d "$out/build-${board//\//-}" "$repo/samples/hello" -- "-DEXTRA_ZEPHYR_MODULES=$repo"
done

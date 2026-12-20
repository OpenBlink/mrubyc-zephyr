#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-3-Clause
set -euo pipefail

install_dir=$(realpath -m "${1:?Usage: build-mrbc.sh INSTALL_DIR}")
source_version=4.1.1
source_sha=6cda5e4653568443f92006a0e46febd746098bd789ebac1feafa2498b953f299
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl --fail --silent --show-error --location --retry 3 \
  "https://github.com/mruby/mruby/releases/download/$source_version/mruby-$source_version.tar.gz" \
  -o "$work/mruby.tar.gz"
printf '%s  %s\n' "$source_sha" "$work/mruby.tar.gz" | sha256sum --check
mkdir "$work/source"
tar -xzf "$work/mruby.tar.gz" -C "$work/source" --strip-components=1
compiler="$work/source/build/mrbc/bin/mrbc"
(
  cd "$work/source"
  MRUBY_CONFIG=mrbc rake -j "${MRUBYC_BUILD_JOBS:-2}"
)
install -D -m 0755 "$compiler" "$install_dir/bin/mrbc"

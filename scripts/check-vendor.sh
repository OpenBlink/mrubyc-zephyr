#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-3-Clause
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
import_hal=false
if [[ ${1:-} == --import-hal ]]; then
  import_hal=true
  shift
fi
archive=${1:-"$work/mrubyc.tar.gz"}

bash "$repo/scripts/fetch-mrubyc.sh" "$archive"
mkdir -p "$work/upstream" "$work/expected/src" "$work/port/hal"
tar -xzf "$archive" -C "$work/upstream" --strip-components=1
cp "$work"/upstream/LICENSE{,.unicode} "$work/expected/"
cp "$work"/upstream/src/*.{c,h} "$work/upstream/src/VERSION" "$work/expected/src/"
diff -r "$work/expected" "$repo/vendor/mrubyc"

# The vendored set from src/ is *.c, *.h and VERSION. Every other file
# upstream ships in src/ must be listed here so a reviewer decides
# whether to vendor or skip it; a new file fails this check.
known_exclusions="Makefile
UnicodeData.txt
hal_selector.mk"
upstream_exclusions=$(find "$work/upstream/src" -mindepth 1 -maxdepth 1 \
  ! -name '*.c' ! -name '*.h' ! -name VERSION -printf '%f\n' | sort)
# sort(1) ordering is locale-dependent, so sort the literal list too.
sorted_known_exclusions=$(printf '%s\n' "$known_exclusions" | sort)
if [[ "$upstream_exclusions" != "$sorted_known_exclusions" ]]; then
  printf 'error: new files in upstream src/; vendor them or extend known_exclusions:\n' >&2
  diff <(printf '%s\n' "$sorted_known_exclusions") \
    <(printf '%s\n' "$upstream_exclusions") >&2 || true
  exit 1
fi

# zephyr/CMakeLists.txt must compile the same translation units the
# upstream src/Makefile lists in SRCS (hal.c resolves to zephyr/hal here).
upstream_srcs=$(sed -n '/^SRCS =/,/[^\\]$/p' "$work/upstream/src/Makefile" \
  | sed -e 's/#.*//' -e 's/\\//g' | tr ' \t' '\n' | grep -E '\.c$' | sort)
module_srcs=$(sed -n '/^zephyr_library_sources(/,/^)/p' "$repo/zephyr/CMakeLists.txt" \
  | sed -n 's|^[[:space:]]*"\${[a-z_]*_dir}/\([[:alnum:]_]*\.c\)".*|\1|p' | sort)
if [[ "$upstream_srcs" != "$module_srcs" ]]; then
  printf 'error: zephyr_library_sources is out of sync with upstream src/Makefile SRCS:\n' >&2
  diff <(printf '%s\n' "$upstream_srcs") <(printf '%s\n' "$module_srcs") >&2 || true
  exit 1
fi

cp "$work/upstream/hal/zephyr/"hal.{c,h} "$work/upstream/LICENSE" "$work/port/hal/"
shopt -s nullglob
patches=("$repo"/patches/*.patch)
if (( ${#patches[@]} == 0 )); then
  printf 'error: no Zephyr HAL patches found in patches/\n' >&2
  exit 1
fi
for patch in "${patches[@]}"; do
  if ! GIT_CEILING_DIRECTORIES="$work" git -C "$work/port" apply --whitespace=nowarn "$patch"; then
    printf 'error: cannot apply Zephyr HAL patch: %s\n' "$patch" >&2
    exit 1
  fi
done
if "$import_hal"; then
  cp "$work/port/hal/"hal.{c,h} "$work/port/hal/LICENSE" "$repo/zephyr/hal/"
fi
diff -r "$work/port/hal" "$repo/zephyr/hal"
printf 'Verified upstream runtime and Zephyr HAL with local patches\n'

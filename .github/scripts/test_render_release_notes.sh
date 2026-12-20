#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-3-Clause
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/.github/scripts" "$work/.github/release-notes" "$work/scripts" "$work/vendor/mrubyc/src"
cp "$repo/.github/scripts/render_release_notes.sh" "$work/.github/scripts/"
cp "$repo/scripts/build-mrbc.sh" "$work/scripts/"
cp "$repo"/vendor/mrubyc/src/{VERSION,load.c} "$work/vendor/mrubyc/src/"
tag=$(sed -n 's/^MRUBYC_VERSION = "\(.*\)"/v\1/p' "$work/vendor/mrubyc/src/VERSION")
body="$work/.github/release-notes/$tag.md"
cp "$repo/.github/release-notes/$tag.md" "$body"
render="$work/.github/scripts/render_release_notes.sh"

gh() {
  [[ "$*" == "api --method POST repos/OpenBlink/mrubyc-zephyr/releases/generate-notes -f tag_name=$EXPECTED_TAG -f configuration_file_path=.github/release.yml --jq .body // empty" ]] ||
    return 42
  case "${CHANGELOG_MODE:-valid}" in
    valid) printf '%s\n' "Generated from PRs: \`\$(false)\`" ;;
    empty) printf ' \n' ;;
    failure) return 1 ;;
  esac
}
export -f gh
export EXPECTED_TAG="$tag" GH_REPO=OpenBlink/mrubyc-zephyr

expect_failure() {
  local message=$1
  shift
  if bash "$render" "$@" >"$work/output" 2>"$work/error"; then
    printf 'Expected failure: %s\n' "$message" >&2
    exit 1
  fi
  grep -F "$message" "$work/error"
  test ! -s "$work/output"
}

CHANGELOG_MODE=failure bash "$render" "$tag" --check
bash "$render" "$tag" >"$work/output"
grep -F "mruby/c for Zephyr $tag" "$work/output"
compiler=$(sed -nE 's/^source_version=([0-9]+\.[0-9]+\.[0-9]+)$/\1/p' "$work/scripts/build-mrbc.sh")
grep -F "**mrbc $compiler** for **RITE0400** bytecode." "$work/output"
grep -F "https://github.com/OpenBlink/mrubyc-zephyr/blob/$tag/README.md" "$work/output"
test "$(grep -Fc '<summary>Full changelog</summary>' "$work/output")" = 1
grep -Fx "Generated from PRs: \`\$(false)\`" "$work/output"

expect_failure 'The release tag must match' v0.0.0
CHANGELOG_MODE=empty expect_failure 'Generated changelog is empty' "$tag"
CHANGELOG_MODE=failure expect_failure 'Unable to generate the changelog' "$tag"
printf '\n{{TODO}}\n' >> "$body"
expect_failure 'Remove template placeholders' "$tag" --check
rm "$body"
expect_failure 'Missing or empty release notes' "$tag" --check

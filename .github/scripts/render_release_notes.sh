#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-3-Clause
set -euo pipefail

fail() {
  printf 'error: %s\n' "$1" >&2
  exit 1
}

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
tag=${1:-}
mode=${2:-}
[[ -z "$mode" || "$mode" == --check ]] || fail "Expected --check or no second argument"
runtime="$repo/vendor/mrubyc/src"
version=$(sed -nE 's/^MRUBYC_VERSION[[:blank:]]*=[[:blank:]]*"([0-9]+\.[0-9]+\.[0-9]+)".*/\1/p' "$runtime/VERSION")
compiler=$(sed -nE 's/^MRUBY_VERSION[[:blank:]]*=[[:blank:]]*"([0-9]+\.[0-9]+\.[0-9]+)".*/\1/p' "$runtime/VERSION")
rite=$(sed -nE 's/.*RITE_VERSION\[4\] = "([0-9]{4})";.*/\1/p' "$runtime/load.c")
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && "$tag" == "v$version" ]] ||
  fail "The release tag must match the bundled MRUBYC_VERSION (v$version)"
[[ "$compiler" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$rite" =~ ^[0-9]{4}$ ]] ||
  fail "The bundled compiler or RITE version is missing"

body="$repo/.github/release-notes/$tag.md"
[[ -s "$body" ]] || fail "Missing or empty release notes for $tag"
for heading in Install Highlights Upgrade Security 'Known limitations' 'Compatibility and validation' Verify License; do
  grep -Eq "^## $heading([[:space:]]|$)" "$body" || fail "Missing section: $heading"
done
if grep -Eq '\{\{[^}]+\}\}|^## Full changelog|<summary>Full changelog</summary>' "$body"; then
  fail "Remove template placeholders or manually generated changelog from $body"
fi
[[ "$mode" != --check ]] || exit 0

changelog=$(gh api --method POST "repos/${GH_REPO:?GH_REPO is required}/releases/generate-notes" \
  -f "tag_name=$tag" -f configuration_file_path=.github/release.yml \
  --jq '.body // empty') || fail "Unable to generate the changelog for $tag"
[[ "$changelog" =~ [^[:space:]] ]] || fail "Generated changelog is empty"

printf '**mruby/c for Zephyr %s** packages mruby/c %s. Build embedded Ruby scripts with **mrbc %s** for **RITE%s** bytecode.\n\n' \
  "$tag" "$version" "$compiler" "$rite"
cat "$body"
printf '\n<details>\n<summary>Full changelog</summary>\n\n%s\n\n</details>\n' "$changelog"

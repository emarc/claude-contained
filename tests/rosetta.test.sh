#!/usr/bin/env bash
# Rosetta-less Macs: the launcher detects a missing Rosetta, recognises an
# existing `rosetta = false` under [build], and writes it without touching the
# rest of config.toml. Apple Containers only; Docker needs no equivalent.
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
test_root="$(mktemp -d)"
trap 'rm -rf "$test_root"' EXIT
mkdir -p "$test_root/project"

env HOME="$test_root" CLAUDE_CONTAINED_LIB_ONLY=1 bash -s -- "$repo/claude-contained" "$test_root" <<'SUITE'
set -euo pipefail
launcher="$1"
root="$2"
source "$launcher" "$root/project"
config="$CONTAINER_CONFIG_FILE"
[[ "$config" == "$root/.config/container/config.toml" ]]

# Stubs: the host OS, whether Rosetta runs x86_64 code, and the runtime.
FAKE_OS=Darwin
FAKE_ROSETTA=0
uname() { printf '%s\n' "$FAKE_OS"; }
arch() { (( FAKE_ROSETTA )); }
container() { printf '%s\n' "$*" >> "$root/container.log"; }

# Detection: only a Mac where arch -x86_64 fails counts as missing.
rosetta_missing
FAKE_ROSETTA=1
if rosetta_missing; then exit 1; fi
FAKE_ROSETTA=0
FAKE_OS=Linux
if rosetta_missing; then exit 1; fi
FAKE_OS=Darwin

# Parsing: only `rosetta = false` inside [build] counts.
if build_rosetta_disabled; then exit 1; fi
mkdir -p "$(dirname "$config")"
printf '[other]\nrosetta = false\n' > "$config"
if build_rosetta_disabled; then exit 1; fi
printf '[build]\nrosetta = true\n' > "$config"
if build_rosetta_disabled; then exit 1; fi
printf '# mine\n[ build ] # c\ncpus = 4\n  rosetta=false  # off\n' > "$config"
build_rosetta_disabled

# Writing: no file, an unrelated file, and a [build] table with rosetta = true.
rm "$config"
write_build_rosetta_disabled
[[ "$(cat "$config")" == $'[build]\nrosetta = false' ]]
build_rosetta_disabled

printf '[dns]\ndomain = "test"\n' > "$config"
write_build_rosetta_disabled
[[ "$(cat "$config")" == $'[dns]\ndomain = "test"\n\n[build]\nrosetta = false' ]]

printf '[build]\ncpus = 4\nrosetta = true\n[dns]\ndomain = "test"\n' > "$config"
write_build_rosetta_disabled
[[ "$(cat "$config")" == $'[build]\nrosetta = false\ncpus = 4\n[dns]\ndomain = "test"' ]]
build_rosetta_disabled

# The pre-build check: silent with Rosetta or with the setting, refuses
# without a terminal, and on yes writes the setting and resets the builder.
FAKE_ROSETTA=1; rm "$config"
ensure_build_without_rosetta 2> "$root/out" < /dev/null
[[ ! -s "$root/out" && ! -e "$config" ]]
FAKE_ROSETTA=0
if ( ensure_build_without_rosetta ) 2> "$root/out" < /dev/null; then exit 1; fi
[[ "$(cat "$root/out")" == *"rosetta = false"* && ! -e "$config" ]]

# util-linux script(1); BSD/macOS script takes other arguments.
if ! script -qec true /dev/null >/dev/null 2>&1; then echo "SKIP: prompt test needs util-linux script(1)"; exit 0; fi
# Run the prompt on a pseudo-terminal so the read sees a tty.
export root config
export -f ensure_build_without_rosetta rosetta_missing build_rosetta_disabled write_build_rosetta_disabled uname arch container
export FAKE_OS FAKE_ROSETTA CONTAINER_CONFIG_FILE
printf 'n\n' | script -qec 'bash -c ensure_build_without_rosetta' /dev/null > "$root/out" 2>&1 || true
[[ ! -e "$config" && ! -e "$root/container.log" ]]
printf '\n' | script -qec 'bash -c ensure_build_without_rosetta' /dev/null > "$root/out" 2>&1
build_rosetta_disabled
[[ "$(cat "$root/container.log")" == $'system stop\nsystem start\nbuilder delete' ]]
rm "$root/container.log"
ensure_build_without_rosetta < /dev/null
[[ ! -e "$root/container.log" ]]
SUITE
echo "PASS: claude-contained rosetta"

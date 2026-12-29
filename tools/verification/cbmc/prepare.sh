#!/bin/bash
# Mac only. No installation, remote access or execution of the Linux binary.
set -euo pipefail
set -C
umask 077
root=$(cd "$(dirname "$0")/../../.." && pwd)
stage="$root/.local/cbmc-stage"
version=6.11.0
deb="ubuntu-24.04-cbmc-$version-Linux.deb"
license="LICENSE-cbmc-$version"
suffix=${1-a01}
[[ $# -le 1 && $suffix =~ ^a[0-9]{2}$ ]] || exit 64
batch="cbmc-$version-$suffix"
test ! -L "$root/.local"
test ! -L "$stage"
mkdir -p "$stage"
cd "$stage"

fetch() {
  local file=$1 size=$2 hash=$3 url=$4
  test ! -L "$file"
  if ! test -e "$file"; then
    curl -q -fsSL --proto '=https' --max-time 240 --max-filesize "$size" "$url" > "$file"
  fi
  test -f "$file"
  test "$(wc -c < "$file")" -eq "$size"
  printf '%s  %s\n' "$hash" "$file" | shasum -a 256 -c -
}

fetch "$deb" 73477756 b3721aa541038384d7801ea3aeabbcddc3e8845ac8f1cbff637cf8dec7481ac8 \
  "https://github.com/diffblue/cbmc/releases/download/cbmc-$version/$deb"
fetch "$license" 1960 858c0e744b9bab750f6b2801c6921db8c64076d90201977d6219666a75eba0f9 \
  "https://raw.githubusercontent.com/diffblue/cbmc/cbmc-$version/LICENSE"

test ! -L "$batch"
mkdir -p "$batch"
cd "$batch"
for file in cbmc LICENSE SHA256SUMS; do
  test ! -L "$file"
  if test -e "$file"; then test -f "$file"; fi
done
if ! test -e cbmc; then
  ar -p "../$deb" data.tar.gz | tar -xOf - ./usr/bin/cbmc > cbmc
fi
if ! test -e LICENSE; then cat "../$license" > LICENSE; fi
manifest='a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995  cbmc
858c0e744b9bab750f6b2801c6921db8c64076d90201977d6219666a75eba0f9  LICENSE'
printf '%s\n' "$manifest" | shasum -a 256 -c -
if ! test -e SHA256SUMS; then printf '%s\n' "$manifest" > SHA256SUMS; fi
printf '%s\n' "$manifest" | cmp - SHA256SUMS
if ! test -x cbmc; then chmod u+x cbmc; fi
echo "Ready for A: $batch"

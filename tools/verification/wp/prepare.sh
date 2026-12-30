#!/bin/bash
# Mac send-side only. Never install the packages or execute Linux tools here.
set -euo pipefail
set -C
umask 077
root=$(cd "$(dirname "$0")/../../.." && pwd)
suffix=${1-01}
mode=${2-check}
[[ $# -le 2 && $suffix =~ ^[0-9]{2}$ && ( $mode = check || $mode = tar ) ]] || exit 64
stage="$root/.local/wp-stage"
test ! -L "$root/.local"
test ! -L "$stage"
mkdir -p "$stage"

fetch() {
  local file=$1 bytes=$2 digest=$3 path=$4
  test ! -L "$file"
  if ! test -e "$file"; then
    curl -q -fsSL --proto '=https' --max-time 300 --max-filesize "$bytes" \
      "https://deb.debian.org/debian/pool/main/$path" > "$file"
  fi
  test -f "$file"
  test "$(wc -c < "$file")" -eq "$bytes"
  printf '%s  %s\n' "$digest" "$file" | shasum -a 256 -c - >&2
  printf '%s  %s\n' "$digest" "$file"
}

bookworm() {
  fetch frama-c-base.deb 64053860 38eb425a1140ab9c47d3e45819df87b817b3b7b409bca09e2f6f8d5b27db0d40 \
    f/frama-c/frama-c-base_20220511-manganese-3+b4_amd64.deb
  fetch libwhy3-ocaml-dev.deb 10650164 5efb0e1f98ba44e20ad1a3ff71647a6929de572f1851d1f8f25ba3172d224ea0 \
    w/why3/libwhy3-ocaml-dev_1.5.1-1+b2_amd64.deb
  fetch why3.deb 10013096 5824b5ed6f4fe9fc50f3e82d6bcd259e6d543eb3b06227fad6861b358d350c17 \
    w/why3/why3_1.5.1-1+b2_amd64.deb
  fetch z3.deb 7229996 ea6f8b31e4ab7912b9293f7a8acbbc3b74f3c36162fa3ce578d6bf17d2164e53 \
    z/z3/z3_4.8.12-3.1_amd64.deb
}
ocaml() {
  fetch libfindlib-ocaml.deb 168976 722e171e23532cf689ffa408286f2d72aa90385d30bb2b58b87749626ac03e91 \
    f/findlib/libfindlib-ocaml_1.9.6-1+b1_amd64.deb
  fetch libmenhir-ocaml-dev.deb 533244 f821dc649f4259d05cd08b2de0ca4953406e4e60200a4d9a10b4cf63feab75de \
    m/menhir/libmenhir-ocaml-dev_20220210+ds-2_amd64.deb
  fetch libnum-ocaml.deb 170584 b4efc586c0f69c4d76ada2002ae5d9bb9b097b0517abcce01318c2b2d15e91a2 \
    o/ocaml-num/libnum-ocaml_1.4-2_amd64.deb
  fetch libzip-ocaml.deb 86596 77e8ae9b7d22c4b36014f40d68fa52421a8dc0a8dda998acc68aa34aaf81448b \
    c/camlzip/libzip-ocaml_1.11-1+b1_amd64.deb
}
kernel() {
  fetch libocamlgraph-ocaml-dev.deb 4490888 c1dfdbd029100a823f34bdc8154b3538279d0602d6eace0afc7bbbf18b5883d1 \
    o/ocamlgraph/libocamlgraph-ocaml-dev_2.0.0-3+b1_amd64.deb
  fetch libzarith-ocaml.deb 56500 8bf04a496c5a7b4e436c8ac9819705b67dc71328be0d88b1643397de182e17a8 \
    o/ocaml-zarith/libzarith-ocaml_1.12-1+b1_amd64.deb
  fetch libyojson-ocaml.deb 613880 05cc96e402d085e57bfb0eaab9baca031091a81f0ef5fbfb65d6b599ae1ecbfd \
    y/yojson/libyojson-ocaml_2.0.2-2_amd64.deb
  fetch libppx-import-ocaml.deb 59700 3c3caa507d26141032f425318710513293a51c42962989c03ae524e5faaac769 \
    p/ppx-import/libppx-import-ocaml_1.10.0-1+b1_amd64.deb
  fetch libppx-deriving-ocaml.deb 3669588 bfdbae900cc97cd8c76bef2aecaeb4ed575dafcd2b397e16c1a673f74e978952 \
    p/ppx-deriving/libppx-deriving-ocaml_5.2.1-1+b3_amd64.deb
  fetch libresult-ocaml.deb 7288 f8544263127c97a85a9a61ebf8d27a8b46a39fa20a79793a5aa34d10925080c4 \
    o/ocaml-result/libresult-ocaml_1.5-1+b2_amd64.deb
}

base() {
  fetch ocaml-base.deb 667508 c0b44b8aa8045dba80d8328241b439aa8ef47429a87867f1ef2de65f27cb59f5 \
    o/ocaml/ocaml-base_4.13.1-4_amd64.deb
}

inputs=()
for group in bookworm ocaml kernel base; do
  batch="wp-$group-$suffix"
  test ! -L "$stage/$batch"
  mkdir -p "$stage/$batch"
  cd "$stage/$batch"
  manifest=$(set -e; "$group")
  list=SHA256SUMS
  if test "$group" = ocaml; then list=RUNTIME; fi
  test ! -L "$list"
  if ! test -e "$list"; then printf '%s\n' "$manifest" > "$list"; fi
  test -f "$list"
  printf '%s\n' "$manifest" | cmp - "$list"
  inputs+=("$batch/$list")
  while read -r digest file; do
    inputs+=("$batch/$file")
  done <<< "$manifest"
  echo "Ready for A: $batch" >&2
done

if test "$mode" = tar; then
  COPYFILE_DISABLE=1 tar --format=ustar --uid 0 --gid 0 --uname root --gname root \
    -cf - -C "$stage" "${inputs[@]}"
fi

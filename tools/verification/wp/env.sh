#!/bin/bash
# Source once inside the A build container. Keep vendor files in private tmpfs.
set -euo pipefail
wp_suffix=${COREFLOCK_WP_BATCH-01}
[[ $wp_suffix =~ ^[0-9]{2}$ ]] || exit 64
test "$(uname -m)" = x86_64
test "$(id -u)" = 1000
wp_root=$(mktemp -d /tmp/coreflock-wp.XXXXXXXX)
wp_unpack() (
  cd "/work/wp-$1-$wp_suffix"
  printf '%s  %s\n' "$3" "$2" | sha256sum -c -
  sha256sum --strict -c "$2"
  while read -r digest package; do
    dpkg-deb -x "$package" "$wp_root" </dev/null
  done < "$2"
)
wp_unpack bookworm SHA256SUMS 2e30f4a815178155c68a8df53d6714b384ecf1461f603b15f747dddf5bf1ef6d
wp_unpack ocaml RUNTIME 03e60e1c2a9f13805848123a9584cce6d32b8398f5528decce3d8bbdd806b82e
wp_unpack kernel SHA256SUMS 0f51bfbbeeea838f18609b20228feb22273da3a2d9ec3519e116c8603c1e27ce
wp_unpack base SHA256SUMS f21ca8486bb65491de9530fda0d6d948310b743de72ad61410664635eab85f1b
export PATH="$wp_root/usr/bin:$PATH"
export FRAMAC_SHARE="$wp_root/usr/share/frama-c"
export FRAMAC_LIB="$wp_root/usr/lib/frama-c"
export FRAMAC_PLUGIN="$FRAMAC_LIB/plugins"
export OCAMLPATH="$wp_root/usr/lib/ocaml"
export OCAMLLIB="$OCAMLPATH"
export OCAMLFIND_CONF="$wp_root/etc/ocamlfind.conf"
export WHY3LIB="$OCAMLPATH/why3"
export WHY3DATA="$wp_root/usr/share/why3"
export WHY3CONFIG="$wp_root/why3.conf"
test -s "$FRAMAC_PLUGIN/top/Wp.cmxs"
frama-c -version
printf '\n'
why3 --version
z3 --version | grep -Fx 'Z3 version 4.8.12 - 64 bit'
# Why3 1.5.1's CLI searches a compiled-in system directory for subcommands.
# Give the WP plugin its own config, library paths and single pinned prover.
cat > "$WHY3CONFIG" <<CONFIG
[main]
magic = 14
libdir = "$WHY3LIB"
datadir = "$WHY3DATA"

[partial_prover]
name = "Z3"
path = "$wp_root/usr/bin/z3"
version = "4.8.12"
CONFIG
frama-c -wp-detect

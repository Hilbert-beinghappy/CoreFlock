# Source inside an isolated Ubuntu Base container. Nothing installed on the host.
set -euo pipefail
export LC_ALL=C
test "$(uname -sm)" = 'Linux aarch64'
test "$(dpkg --print-architecture)" = arm64
test "$(id -u)" = 1000
sha256sum --strict -c verification/arm64/packages.sha256
mkdir sdk
while read -r hash deb; do dpkg-deb -x "$deb" sdk </dev/null; done < verification/arm64/packages.sha256
ln -s usr/lib sdk/lib
export PATH="$PWD/sdk/usr/bin:$PATH"
export LD_LIBRARY_PATH="$PWD/sdk/usr/lib/aarch64-linux-gnu"
gcc-13 -dumpfullversion | grep -Fx 13.3.0
clang-18 -dumpversion | grep -Fx 18.1.3

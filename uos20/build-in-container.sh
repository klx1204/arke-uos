#!/usr/bin/env bash
# Runs inside debian:10 as root, called by uos20/ci-build.sh.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# Debian 10 (buster) is archived; its glibc 2.28 matches UOS 20.
cat > /etc/apt/sources.list <<'SOURCES'
deb http://archive.debian.org/debian buster main
deb http://archive.debian.org/debian-security buster/updates main
SOURCES
apt-get -o Acquire::Check-Valid-Until=false update
apt-get install -y --no-install-recommends \
    binutils ca-certificates curl file g++ gcc git gzip libasound2-dev \
    libfontconfig1-dev libfreetype6-dev libgstreamer-plugins-base1.0-dev \
    libgstreamer1.0-dev libssl-dev libvulkan-dev libwayland-dev libx11-xcb-dev \
    libxcb1-dev libxkbcommon-dev libxkbcommon-x11-dev libzstd-dev make \
    patch pkg-config tar xz-utils zstd

# Rust 1.100.0 as rust-toolchain.toml names. Minimal avoids the Windows target and dev
# components; RUSTUP_TOOLCHAIN keeps cargo from reading rust-toolchain.toml and pulling them.
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs |
    sh -s -- -y --profile minimal --default-toolchain none
export PATH="/root/.cargo/bin:$PATH"
rustup toolchain install 1.100.0 --profile minimal
export RUSTUP_TOOLCHAIN=1.100.0

# nFPM 2.49.1, the version and hash upstream's linux-build-env action uses.
curl -fsSL -o /tmp/nfpm.tar.gz \
    https://github.com/goreleaser/nfpm/releases/download/v2.49.1/nfpm_2.49.1_Linux_arm64.tar.gz
echo "c28f963b7fca909f4cd26d2b3b0103bd091dcf528850e82bda9beb6ffd610a6d  /tmp/nfpm.tar.gz" |
    sha256sum -c -
tar -xzf /tmp/nfpm.tar.gz -C /usr/local/bin nfpm

version="${TAG#v}+${UOS_REV:-uos20.4}"
cd /work
git clone --depth 1 --branch "$TAG" https://github.com/Koimsurai/Arke.git src
cd src

# UOS 20 runtime fixes (Mali EGL/GLES, Wayland wheel, interface scale up to 200%) and the
# Debian 10 dependency names / postinstall script.
git apply /work/uos20/arke-uos20.patch
git apply /work/uos20/atlas-uos.patch
git apply /work/uos20/color-format-uos.patch
git apply /work/uos20/x11-file-clipboard-uos.patch
git apply /work/uos20/nfpm-uos20.patch
cp /work/uos20/arke-postinstall.sh packaging/linux/arke-postinstall.sh
chmod +x packaging/linux/arke-postinstall.sh
sed -i 's|@POSTINSTALL@|/work/src/packaging/linux/arke-postinstall.sh|' packaging/linux/nfpm.yaml

# wgpu-hal 30.0.1: libmali reports EGL 1.4 with tier-1 configs and no VERTEX_STORAGE.
# Upstream already patches path crates in Cargo.toml, so unpack the crate and patch it there.
cargo fetch --locked
crate=$(find /root/.cargo/registry/cache -name 'wgpu-hal-30.0.1.crate' | head -n 1)
[ -n "$crate" ]
mkdir -p third_party/wgpu-hal
tar -xzf "$crate" -C third_party/wgpu-hal --strip-components=1
patch -p1 -d third_party/wgpu-hal < /work/uos20/wgpu-hal-30.0.1.patch
sed -i '/^\[patch\.crates-io\]$/a wgpu-hal = { path = "third_party/wgpu-hal" }' Cargo.toml
cargo metadata --format-version 1 > /dev/null

export ARKE_CHANNEL=stable
export ARKE_COMMIT="$(git rev-parse --short=8 HEAD)"
export ARKE_UNPORTED=1
export ARKE_VERSION="$version"
export CARGO_TARGET_DIR=/work/target
cargo build --profile release-fast \
    -p arke-app --bin arke \
    -p arke-video-host --bin arke-video-host

# The newest glibc symbol the program needs must be no newer than UOS 20's 2.28.
need=$(objdump -T /work/target/release-fast/arke |
    grep -o 'GLIBC_[0-9][0-9.]*' | sort -uV | tail -n 1)
echo "arke needs $need"
if [ "$(printf '%s\nGLIBC_2.28\n' "$need" | sort -V | tail -n 1)" != GLIBC_2.28 ]; then
    echo "GLIBC baseline is newer than 2.28: $need" >&2
    exit 1
fi

sh ./packaging/linux/bundle.sh "$version" aarch64 \
    /work/target/release-fast/arke /work/out

# The package must install and run on Debian 10 (the same glibc/libgcc generation as UOS 20).
dpkg -i "/work/out/arke-${version}-linux-aarch64.deb"
arke --version
arke --desktop-entry > /dev/null
chmod -R a+rX /work/out

#!/bin/bash
# Build MEGA SDK 3rdparty dependencies for tvOS (device + simulator).
#
# Divergence from the iOS scripts, deliberate and recorded:
#   - tvOS slices only. relay needs appletvos + appletvsimulator; mac, catalyst
#     and iOS slices are dead weight for this spike and roughly triple build time.
#   - arm64 only. Apple TV 4K is arm64 and the sim runs arm64 on Apple Silicon.
#   - libuv bumped 1.45.0 -> 1.52.1. 1.45.0 does not compile for tvOS: the whole
#     posix_spawn family is __API_UNAVAILABLE(watchos, tvos) and 1.45 calls it
#     unguarded. 1.52.1 wraps the block in !(TARGET_OS_TV || TARGET_OS_WATCH).
set -euo pipefail

TVOS_MIN=17.0
CORES=$(sysctl -n hw.ncpu)
ROOT="$(cd "$(dirname "$0")" && pwd)"
# Never inside the package: SPM globs the target path and libuv/curl source
# trees contain their own main(), which makes SwiftPM infer an executable target.
WORK="${TVOS_WORK:-$ROOT/../../../../mega-sdk-tvos-build}"
SRC="$WORK/src"; OUT="$WORK/out"; XCF="$WORK/xcframework"
mkdir -p "$SRC" "$OUT" "$XCF"

SODIUM_VERSION="1.0.16"
UV_VERSION="1.52.1"
CURL_VERSION="8.1.2"
CRYPTOPP_VERSION="b6806f47e9fef7556689e7d3e5a458950acd3365"
OPENSSL_VERSION="3.5.7"

bold() { printf "\033[1;32m==> %s\033[0m\n" "$*"; }

# platform_env <device|simulator>
platform_env() {
  case "$1" in
    device)
      SDKNAME=appletvos
      TARGET="arm64-apple-tvos${TVOS_MIN}" ;;
    simulator)
      SDKNAME=appletvsimulator
      TARGET="arm64-apple-tvos${TVOS_MIN}-simulator" ;;
  esac
  SDKROOT="$(xcrun --sdk $SDKNAME --show-sdk-path)"
  export CC="$(xcrun --sdk $SDKNAME -f clang)"
  export CXX="$(xcrun --sdk $SDKNAME -f clang++)"
  export AR="$(xcrun --sdk $SDKNAME -f ar)"
  export RANLIB="$(xcrun --sdk $SDKNAME -f ranlib)"
  export CFLAGS="-Os -arch arm64 -target ${TARGET} -isysroot ${SDKROOT} -pipe -DNDEBUG"
  export CXXFLAGS="$CFLAGS"
  export CPPFLAGS="$CFLAGS"
  export LDFLAGS="-arch arm64 -target ${TARGET} -isysroot ${SDKROOT} -Wl,-dead_strip"
}

fetch() { # fetch <url> <file>
  [ -f "$SRC/$2" ] || curl -sSL --retry 3 -o "$SRC/$2" "$1"
}

build_autotools() { # build_autotools <name> <srcdir> <platform> <configure-args...>
  local name="$1" dir="$2" plat="$3"; shift 3
  local prefix="$OUT/$name/$plat"
  rm -rf "$prefix"; mkdir -p "$prefix"
  (
    set -e
    cd "$dir"
    platform_env "$plat"
    make distclean >/dev/null 2>&1 || true
    ./configure --prefix="$prefix" --host=arm-apple-darwin \
      --enable-static --disable-shared --disable-dependency-tracking "$@" \
      >"$WORK/$name-$plat-configure.log" 2>&1
    make -j"$CORES" >"$WORK/$name-$plat-make.log" 2>&1
    make install >>"$WORK/$name-$plat-make.log" 2>&1
  )
}

make_xcframework() { # make_xcframework <name> <libfile>
  local name="$1" lib="$2"
  rm -rf "$XCF/$name.xcframework"
  xcodebuild -create-xcframework \
    -library "$OUT/$name/device/lib/$lib"    -headers "$OUT/$name/device/include" \
    -library "$OUT/$name/simulator/lib/$lib" -headers "$OUT/$name/simulator/include" \
    -output "$XCF/$name.xcframework" >/dev/null
  bold "$name.xcframework -> $(ls "$XCF/$name.xcframework" | tr '\n' ' ')"
}

do_sodium() {
  bold "libsodium $SODIUM_VERSION"
  fetch "https://github.com/jedisct1/libsodium/releases/download/${SODIUM_VERSION}/libsodium-${SODIUM_VERSION}.tar.gz" "libsodium.tar.gz"
  rm -rf "$SRC/libsodium-${SODIUM_VERSION}"; tar zxf "$SRC/libsodium.tar.gz" -C "$SRC"
  for p in device simulator; do
    build_autotools libsodium "$SRC/libsodium-${SODIUM_VERSION}" $p --enable-minimal
  done
  make_xcframework libsodium libsodium.a
}

do_uv() {
  bold "libuv $UV_VERSION"
  fetch "https://github.com/libuv/libuv/archive/refs/tags/v${UV_VERSION}.tar.gz" "libuv.tar.gz"
  rm -rf "$SRC/libuv-${UV_VERSION}"; tar zxf "$SRC/libuv.tar.gz" -C "$SRC"
  ( cd "$SRC/libuv-${UV_VERSION}" && sh autogen.sh >"$WORK/libuv-autogen.log" 2>&1 )
  for p in device simulator; do
    build_autotools libuv "$SRC/libuv-${UV_VERSION}" $p
  done
  make_xcframework libuv libuv.a
}

do_curl() {
  bold "curl $CURL_VERSION"
  fetch "https://curl.se/download/curl-${CURL_VERSION}.tar.gz" "curl.tar.gz"
  rm -rf "$SRC/curl-${CURL_VERSION}"; tar zxf "$SRC/curl.tar.gz" -C "$SRC"
  for p in device simulator; do
    # MEGA pins its API certificate and aborts unless the SDK is built with
    # USE_OPENSSL (src/posix/net.cpp), so curl must use OpenSSL, not Secure
    # Transport -- CURLOPT_SSL_CTX_FUNCTION is OpenSSL-only.
    build_autotools libcurl "$SRC/curl-${CURL_VERSION}" $p \
      --with-openssl="$OUT/libopenssl/$p" --with-zlib --disable-manual --disable-ftp \
      --disable-file --disable-ldap --disable-ldaps --disable-rtsp --disable-dict \
      --disable-telnet --disable-tftp --disable-pop3 --disable-imap --disable-smtp \
      --disable-gopher --disable-sspi --enable-ipv6 --disable-smb --disable-ntlm-wb \
      --without-brotli --without-zstd
  done
  make_xcframework libcurl libcurl.a
}


do_cryptopp() {
  bold "cryptopp $CRYPTOPP_VERSION"
  fetch "https://github.com/jnavarrom/cryptopp/archive/${CRYPTOPP_VERSION}.tar.gz" "cryptopp.tar.gz"
  local d="$SRC/cryptopp-${CRYPTOPP_VERSION}"
  rm -rf "$d"; tar zxf "$SRC/cryptopp.tar.gz" -C "$SRC"
  # setenv-ios.sh knows AppleTVOS but has no arm64 AppleTVSimulator case, so we
  # drive GNUmakefile-cross directly with explicit flags for both platforms.
  for plat in device simulator; do
    local prefix="$OUT/libcryptopp/$plat"
    rm -rf "$prefix"; mkdir -p "$prefix/lib" "$prefix/include/cryptopp"
    (
      set -e
      cd "$d"
      platform_env "$plat"
      export IS_IOS=1
      # ARM CRC32 intrinsics break the tvOS cross build, as they do for iOS arm64.
      export CXXFLAGS="$CXXFLAGS -DCRYPTOPP_DISABLE_ARM_CRC32 -std=c++17"
      make -f GNUmakefile-cross clean >/dev/null 2>&1 || true
      make -f GNUmakefile-cross lean -j"$CORES" >"$WORK/libcryptopp-$plat-make.log" 2>&1
      mv libcryptopp.a "$prefix/lib/"
      cp -f *.h "$prefix/include/cryptopp/"
      make -f GNUmakefile-cross clean >/dev/null 2>&1 || true
    )
  done
  make_xcframework libcryptopp libcryptopp.a
}


do_openssl() {
  bold "openssl $OPENSSL_VERSION"
  fetch "https://github.com/openssl/openssl/releases/download/openssl-${OPENSSL_VERSION}/openssl-${OPENSSL_VERSION}.tar.gz" "openssl.tar.gz"
  local d="$SRC/openssl-${OPENSSL_VERSION}"
  rm -rf "$d"; tar zxf "$SRC/openssl.tar.gz" -C "$SRC"
  for plat in device simulator; do
    local prefix="$OUT/libopenssl/$plat"
    rm -rf "$prefix"; mkdir -p "$prefix"
    (
      set -e
      cd "$d"
      platform_env "$plat"
      # OpenSSL's iphoneos-cross target is the right shape for tvOS; the -target
      # flag in CFLAGS is what actually selects the platform. no-async avoids
      # ucontext/fork machinery, no-tests/no-apps avoid building anything that
      # would call the tvOS-prohibited process APIs.
      make distclean >/dev/null 2>&1 || true
      # Configure splits "-arch arm64" and reads arm64 as a second target, so
      # every flag has to travel inside CC instead of on the command line.
      export CC="$CC $CFLAGS"
      ./Configure iphoneos-cross no-shared no-async no-tests no-engine no-dso no-apps no-docs \
        no-legacy --prefix="$prefix" --openssldir="$prefix" \
        >"$WORK/libopenssl-$plat-configure.log" 2>&1
      make -j"$CORES" build_libs >"$WORK/libopenssl-$plat-make.log" 2>&1
      make install_dev >>"$WORK/libopenssl-$plat-make.log" 2>&1
    )
  done
  # Two archives, so lipo them into one static lib per platform for the xcframework.
  for plat in device simulator; do
    libtool -static -o "$OUT/libopenssl/$plat/lib/libopenssl.a" \
      "$OUT/libopenssl/$plat/lib/libssl.a" "$OUT/libopenssl/$plat/lib/libcrypto.a" 2>/dev/null
  done
  make_xcframework libopenssl libopenssl.a
}

case "${1:-all}" in
  sodium) do_sodium ;;
  uv)     do_uv ;;
  curl)   do_curl ;;
  cryptopp) do_cryptopp ;;
  openssl) do_openssl ;;
  all)    do_sodium; do_uv; do_openssl; do_curl; do_cryptopp ;;
  *) echo "usage: $0 [sodium|uv|curl|cryptopp|openssl|all]"; exit 1 ;;
esac

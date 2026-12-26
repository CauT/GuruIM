#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="${RIME_LUA_BUILD_DIR:-$root/.tmp/rime-lua-build}"
output="${RIME_LUA_OUTPUT:-$root/Frameworks/librimeLua.xcframework}"
boost="${BOOST_INCLUDE_DIR:-/opt/homebrew/include}"
if [[ -e "$output" ]]; then
  echo "Refusing to overwrite $output; set RIME_LUA_OUTPUT to a new staging path." >&2
  exit 1
fi
if ! grep -q '^#define BOOST_VERSION 109000$' "$boost/boost/version.hpp"; then
  echo 'This artifact matches the existing Boost 1.90 headers; set BOOST_INCLUDE_DIR accordingly.' >&2
  exit 1
fi
mkdir -p "$work/downloads" "$work/generated/rime" "$work/generated/opencc"
fetch() {
  local name="$1" url="$2" hash="$3"
  local archive="$work/downloads/$name.tar.gz"
  if [[ ! -f "$archive" ]]; then curl -fL --retry 2 "$url" -o "$archive"; fi
  printf '%s  %s\n' "$hash" "$archive" | shasum -a 256 -c -
  mkdir -p "$work/$name"
  tar -xzf "$archive" --strip-components=1 -C "$work/$name"
}
fetch rime https://codeload.github.com/rime/librime/tar.gz/08dd95f5d9282346f0d4a3e8fc6b20811dc3d063 38457a69b9a52e6fbf4e3e94b69b7ee52ace0bd98f7b2e36af07a8a1437797a7
fetch plugin https://codeload.github.com/hchunhui/librime-lua/tar.gz/68f9c364a2d25a04c7d4794981d7c796b05ab627 3c4a60bacf8dd6389ca1b4b4889207b8f6c0c6a43e7b848cdac570d592a640b5
fetch opencc https://codeload.github.com/BYVoid/OpenCC/tar.gz/c3caa5f0221aeaf6ace45b37a608a236272a796c 6e00daf018da3dc4fc970af98b70ea8cd5523b5ec956795f289b07403d14adc5
fetch lua https://www.lua.org/ftp/lua-5.4.8.tar.gz 4f18ddae154e793e46eeab727c59ef1c0c0c2b744e7b94219710d76f530629ae

# librime 1.8.x exposes boost::optional, not the newer std::optional ABI.
printf '#include "lib/luatype_boost_optional.h"\nusing boost::optional;\n' > "$work/plugin/src/optional.h"
# Make the newer filesystem compatibility specialization dependent on T so
# headers from librime 1.8.x (which have no rime::path) remain valid C++17.
sed -i '' 's/static path to_path(const std::string \&file)/static auto to_path(const std::string \&file)/; s/return path(file);/return decltype(std::declval<T>().user_data_dir)(file);/' "$work/plugin/src/types.cc"
cat > "$work/generated/rime/build_config.h" <<'CONFIG'
#pragma once
#define RIME_BOOST_SIGNALS2
#define RIME_ENABLE_LOGGING
#define RIME_DATA_DIR "/usr/local/share/rime-data"
#define RIME_PLUGINS_DIR "/usr/local/lib/rime-plugins"
CONFIG
cp "$work/opencc/src/"*.hpp "$work/generated/opencc/"
printf '#pragma once\n#define OPENCC_ENABLE_DARTS\n' > "$work/generated/opencc/opencc_config.h"
# The shipped librime uses upstream Darts' 32-bit unit, not OpenCC's size_t fork.
cp "$work/opencc/deps/darts-clone/darts.h" "$work/generated/darts.h"
sed -i '' 's/typedef size_t id_type;/typedef unsigned int id_type;/' "$work/generated/darts.h"
cp "$root/scripts/native/RimeLua.CMakeLists.txt" "$work/CMakeLists.txt"
for sdk in iphoneos iphonesimulator; do
  cmake -S "$work" -B "$work/build-$sdk" \
    -DSOURCE_ROOT="$work" -DBOOST_INCLUDE_DIR="$boost" \
    -DGLOG_INCLUDE_DIR="$root/Packages/RimeKit/Sources/ObjC/Vendor" \
    -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT="$sdk" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 \
    -DCMAKE_BUILD_TYPE=Release
  cmake --build "$work/build-$sdk" -j "${RIME_LUA_BUILD_JOBS:-4}"
done
xcodebuild -create-xcframework \
  -library "$work/build-iphoneos/libGuruRimeLua.a" \
  -library "$work/build-iphonesimulator/libGuruRimeLua.a" -output "$output"
shasum -a 256 "$output"/*/*.a

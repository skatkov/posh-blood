#!/bin/sh
# Clang wrapper for Linux wgpu-native v29 builds outside system search paths.
# Usage: BLOOD_CC="$PWD/scripts/wgpu-cc.sh" blood build posh_blood.main -o posh-blood
prefix="${WGPU_NATIVE_PREFIX:-$HOME/.local/wgpu-native}"
exec clang -DUI_LINUX_HAS_WGPU=1 -I"$prefix/include" -L"$prefix/lib" -Wl,-rpath,"$prefix/lib" "$@"

#!/bin/sh
# Compile the Blood module and pack the game into dist/index.html.
# Needs Blood 0.0.26, Clang 19 or newer with the wasm32 target, wasm-ld and Python 3.
set -eu
cd "$(dirname "$0")"
PATH="$PATH:$HOME/.blood/bin:$HOME/.local/blood"
for d in /opt/homebrew/opt/lld/bin /usr/local/opt/lld/bin; do [ -d "$d" ] && PATH="$PATH:$d"; done
if [ -z "${BLOOD_CC:-}" ]; then
    # Apple's clang can't target WebAssembly, and Clang 18 is reported to miscompile it.
    for c in /opt/homebrew/opt/llvm/bin/clang /usr/local/opt/llvm/bin/clang clang-22 clang-21 clang-20 clang-19; do
        if command -v "$c" >/dev/null 2>&1; then BLOOD_CC=$c; export BLOOD_CC; break; fi
    done
fi
if [ -z "${BLOOD_WASM_LD:-}" ] && ! command -v wasm-ld >/dev/null 2>&1; then
    for l in wasm-ld-22 wasm-ld-21 wasm-ld-20 wasm-ld-19; do
        if command -v "$l" >/dev/null 2>&1; then BLOOD_WASM_LD=$l; export BLOOD_WASM_LD; break; fi
    done
fi
export PATH
mkdir -p build dist
blood build vitriol.version -o build/vitriol.wasm --emit cdylib --target wasm32-unknown-unknown --release
python3 tools/bundle.py build/vitriol.wasm dist/index.html

#!/usr/bin/env bash
# Alvo Linux do Recompendium: scripts/port-linux.sh <nome> <rom.gb|rom.gbc>
# Gera build/linux-<nome>/<nome>.tar.gz: executável nativo x86_64 (ROM embutida no código gerado, então o
# pacote é só da instância do dono). Roda em qualquer distro com glibc >= a do builder e SDL2 (Arch: sdl2-compat).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
[ $# -ge 2 ] || { echo "uso: $0 <nome> <rom>" >&2; exit 2; }
name="$1"; rom="$(realpath "$2")"
work="${RC_LINUX_WORK:-$root/games}/linux-$name"
out="$root/build/linux-$name"
[ -x "$root/build/bin/gbrecomp" ] || { echo "erro: rode scripts/setup.sh antes" >&2; exit 1; }

echo "== [1/2] gbrecomp"
rm -rf "$work"; mkdir -p "$work"
"$root/build/bin/gbrecomp" "$rom" --output "$work/src" > "$work/recompile.log" 2>&1 \
  || { tail -20 "$work/recompile.log" >&2; echo "erro: o recompilador falhou nesta ROM" >&2; exit 1; }
exe="$(sed -n 's/^project(\([A-Za-z0-9_]*\).*/\1/p' "$work/src/CMakeLists.txt" | head -1)"

echo "== [2/2] compilando o executável (x86_64)"
cmake -G Ninja -S "$work/src" -B "$work/build" -DCMAKE_BUILD_TYPE=Release > "$work/cmake.log" 2>&1 \
  && ninja -C "$work/build" "$exe" > "$work/ninja.log" 2>&1 \
  || { grep -E "error" -A3 "$work"/*.log | tail -30 >&2; echo "erro: falha no build nativo" >&2; exit 1; }

rm -rf "$out"; mkdir -p "$out/$name"
strip -o "$out/$name/$name" "$work/build/$exe"
tar -C "$out" -czf "$out/$name.tar.gz" "$name"
rm -rf "$work" "$out/$name"   # C gerado e objetos saem de novo a cada build
echo "== pronto: $out/$name.tar.gz"

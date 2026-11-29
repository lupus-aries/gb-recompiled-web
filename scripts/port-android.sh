#!/usr/bin/env bash
# Alvo Android do Recompendium: scripts/port-android.sh <nome> <rom.gb|rom.gbc> [id.do.app]
# Gera build/android-<nome>/<nome>.apk (ARM64, nativo, ROM embutida no código gerado):
# o APK é só da instância do dono, nunca publicar.
# Requer: ANDROID_HOME (SDK com NDK 27.1.12297006), JAVA_HOME (JDK 17), gradle 8.7+ no PATH.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
[ $# -ge 2 ] || { echo "uso: $0 <nome> <rom> [id.do.app]" >&2; exit 2; }
name="$1"; rom="$(realpath "$2")"
appid="${3:-dev.recompendium.gb.$(echo "$name" | tr -c 'a-zA-Z0-9\n' '_' | tr 'A-Z' 'a-z' | sed 's/^\([0-9]\)/g\1/')}"
work="$root/games/android-$name"
out="$root/build/android-$name"
[ -x "$root/build/bin/gbrecomp" ] || { echo "erro: rode scripts/setup.sh antes" >&2; exit 1; }
sdl="$root/tools/SDL2"
if [ ! -f "$sdl/CMakeLists.txt" ]; then
  rm -rf "$sdl"
  git -c advice.detachedHead=false clone -q --depth 1 -b release-2.30.9 https://github.com/libsdl-org/SDL.git "$sdl"
fi

echo "== [1/2] gbrecomp --android"
rm -rf "$work"; mkdir -p "$work"
# título: o nome do arquivo sem as tags "(USA, Europe)"
title="$(basename "$rom" | sed -E 's/\.[^.]+$//; s/ *[([].*$//')"
"$root/build/bin/gbrecomp" "$rom" --output "$work" --android \
  --android-package "$appid" --android-app-name "${title:-$name}" > "$work/recompile.log" 2>&1 \
  || { tail -20 "$work/recompile.log" >&2; echo "erro: o recompilador falhou nesta ROM" >&2; exit 1; }
gradle_app="$work/android/app/build.gradle"
# mesmo NDK do gbarecomp (um só na imagem do builder) e release assinado com a chave de debug da instância
sed -i 's/^    compileSdk 34$/    compileSdk 34\n    ndkVersion "27.1.12297006"/' "$gradle_app"
sed -i 's/^        release {$/        release {\n            signingConfig signingConfigs.debug/' "$gradle_app"
grep -q 'ndkVersion' "$gradle_app" && grep -q 'signingConfigs.debug' "$gradle_app" \
  || { echo "erro: não consegui ajustar o build.gradle gerado" >&2; exit 1; }
# gira com o aparelho (retrato ou paisagem); o SDL2 só segue se a dica de orientações deixar
manifest="$work/android/app/src/main/AndroidManifest.xml"
sed -i 's/android:screenOrientation="landscape"/android:screenOrientation="fullUser"/' "$manifest"
sed -i 's|<meta-data android:name="SDL_ENV.SDL_ANDROID_TRAP_BACK_BUTTON" android:value="1" />|&\n        <meta-data android:name="SDL_ENV.SDL_IOS_ORIENTATIONS" android:value="LandscapeLeft LandscapeRight Portrait" />|' "$manifest"
grep -q fullUser "$manifest" && grep -q SDL_IOS_ORIENTATIONS "$manifest" \
  || { echo "erro: não consegui liberar a rotação no AndroidManifest gerado" >&2; exit 1; }
echo "sdk.dir=$ANDROID_HOME" > "$work/android/local.properties"

echo "== [2/2] compilando o APK (arm64-v8a)"
SDL2_SOURCE_DIR="$sdl" gradle --no-daemon -q -p "$work/android" :app:assembleRelease > "$work/gradle.log" 2>&1 \
  || { grep -E "error|FAILED|What went wrong" -A3 "$work/gradle.log" | tail -30 >&2; echo "erro: falha no build do APK" >&2; exit 1; }

rm -rf "$out"; mkdir -p "$out"
cp "$work"/android/app/build/outputs/apk/release/*.apk "$out/$name.apk"
rm -rf "$work"   # C gerado e objetos nativos saem de novo a cada build
echo "== pronto: $out/$name.apk"

#!/bin/bash
# Build the GT-P1010 kernel for CM11: Samsung's 2.6.35.7 tree (complete P1010 support) plus the
# SGX 1.8 graphics driver and Android 4.x networking from the Galaxy SL ICS tree
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); W=${WORK:-$HERE/_work}; OUT=$HERE/out
BASE=zacqed/samsung-kernel-latona/tar.gz/8808954da8b1b3704564f257d3f3dea49bc3ba5e
ICS=dhiru1602/samsung-kernel-latona/tar.gz/4ec8151d6a2c87a7f4bac69f1290c4d6806256a8
TC_URL=https://android.googlesource.com/platform/prebuilts/gcc/linux-x86/arm/arm-eabi-4.8/+archive/refs/tags/android-6.0.1_r81.tar.gz
RELEASE=2.6.35.7-CL1161315
S=$W/src; I=$W/ics; O=$S; T=$W/tc; mkdir -p "$S" "$I" "$T" "$OUT"   # in-tree build: Samsung's .mk includes are relative
export ARCH=arm CROSS_COMPILE=$T/bin/arm-eabi- KBUILD_BUILD_USER=p1010 KBUILD_BUILD_HOST=cm11
curl -fsSL --retry 4 "$TC_URL" | tar xz -C "$T" &
p1=$!
curl -fsSL --retry 4 "https://codeload.github.com/$BASE" | tar xz -C "$S" --strip-components=1 &
p2=$!
curl -fsSL --retry 4 "https://codeload.github.com/$ICS" | tar xz -C "$I" --strip-components=1 &
p3=$!
wait $p1; wait $p2; wait $p3
rm -rf "$S/drivers/gpu/pvr"
while read -r f; do case "$f" in ''|\#*) continue;; esac
  mkdir -p "$S/$(dirname "$f")"; if [ -d "$I/$f" ]; then mkdir -p "$S/$f"; cp -r "$I/$f/." "$S/$f/"; else cp "$I/$f" "$S/$f"; fi
done < "$HERE/config/from-ics-tree.txt"
cd "$S"; for p in "$HERE"/patches/*.patch; do echo "== $(basename "$p")"; patch -p1 --forward < "$p"; done
[ ! -d "$HERE/overlay" ] || cp -r "$HERE/overlay/." "$S/"
cat "$HERE/config/stock-p1010.config" "$HERE/config/cm11.fragment" > "$O/.config"
(yes '' || true) | make -C "$S" oldconfig > "$OUT/oldconfig.log" 2>&1 || { tail -20 "$OUT/oldconfig.log"; exit 1; }
cp "$O/.config" "$OUT/config"
echo "== config check"
grep -E '^(CONFIG_|# CONFIG_.* is not set)' "$HERE/config/cm11.fragment" | while read -r l; do
  grep -qxF -- "$l" "$O/.config" || echo "NOT APPLIED: $l"; done
# These change struct layouts used by Samsung's binary-only FSR/RFS modules
for c in FS_POSIX_ACL QUOTA SMP SECURITY MODVERSIONS; do
  if grep -q "^CONFIG_$c=y" "$O/.config"; then echo "ABI BREAK: $c is on"; exit 1; fi; done
echo "== build"
rc=0; make -k -C "$S" KCFLAGS="-mno-unaligned-access" -j"$(nproc)" zImage > "$OUT/build.log" 2>&1 || rc=$?
grep -nE ' error: |Error [0-9]+$|undefined reference|No rule to make' "$OUT/build.log" | head -60 || true
[ $rc = 0 ] || { echo "BUILD FAILED"; tail -5 "$OUT/build.log"; exit 1; }
[ "$(cat "$O/include/config/kernel.release")" = "$RELEASE" ] || { echo "wrong release"; exit 1; }
cp "$O/arch/arm/boot/zImage" "$O/System.map" "$OUT/"
echo "== stage 1 module loader"
"${CROSS_COMPILE}gcc" -Os -marm -march=armv7-a -mfloat-abi=soft -ffreestanding -fno-builtin -fno-stack-protector \
  -nostdlib -static -Wall -Werror -o "$OUT/insmod" "$HERE/tools/insmod.c"
"${CROSS_COMPILE}strip" "$OUT/insmod"; "${CROSS_COMPILE}readelf" -hl "$OUT/insmod" | grep -E 'Type:|Machine|Entry|LOAD'
ls -l "$OUT"

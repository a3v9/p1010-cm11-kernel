#!/bin/bash
# Wi-Fi modules for CM11 from the same source as the Galaxy SL CM11 ROM (TI compat-wireless R5.SP7.01).
#   wifi.sh prepare <kernel tree> <work dir>   before the kernel build
#   wifi.sh build   <kernel tree> <work dir> <out dir>   after it
set -euo pipefail
S=$2; C=$3/ti/mac80211/compat_wl12xx; D=$C/drivers/net/wireless/wl12xx
TI=CyanogenMod/android_hardware_ti_wlan/tar.gz/c132fa84b2aa4d221d676e49dcde9d21aea21b23
case "$1" in
prepare)
  mkdir -p "$3/ti"; curl -fsSL --retry 4 "https://codeload.github.com/$TI" | tar xz -C "$3/ti" --strip-components=1
  # the kernel and the driver must agree on the chip settings struct
  cp "$C/include/linux/wl12xx.h" "$S/include/linux/wl12xx.h"
  K=$S/drivers/net/wireless/wl12xx; cp "$D/wl12xx_platform_data.c" "$K/"
  grep -q '^#obj-$(CONFIG_WL12XX_PLATFORM_DATA)' "$K/Makefile"
  sed -i 's/^#\(obj-$(CONFIG_WL12XX_PLATFORM_DATA)\)/\1/' "$K/Makefile"
  # it is built into the kernel, not into the modules; no SPI version; fixed version text instead of git's
  sed -i '/WL12XX_PLATFORM_DATA/d; /^define filechk_version/,/^\$(obj)\/main.c:/d' "$D/Makefile"
  sed -i '/^CONFIG_WL12XX_SPI=m/d' "$C/config.mk"
  printf 'static const char *wl12xx_timestamp = "p1010-cm11";\nstatic const char *wl12xx_git_head = "ol_R5.SP7.01";\n' > "$D/version.h"
  # current sed rejects [^:space:], which silently dropped every #ifdef from the generated header
  sed -i 's/\[^:space:\]/[^[:space:]]/g' "$C/scripts/gen-compat-autoconf.sh"
  # this kernel already has these (Android 4.x networking headers), so the driver must not add them again
  python3 - "$C" <<'PY'
import re, sys
C = sys.argv[1]
def edit(f, subs):
    t = open(f'{C}/{f}', encoding='latin1').read()
    for pat, rep, want in subs:
        t, n = re.subn(pat, rep, t); print(f'{f}: {n} x {pat[:50]!r}'); assert n == want, (f, pat, n, want)
    open(f'{C}/{f}', 'w', encoding='latin1').write(t)
edit('include/linux/compat-3.0.h', [
    (r'(?m)^int __must_check kstrto\w+_from_user\([^;]*;\n', '', 10),
    (r'(?m)^static inline int __must_check kstrto\w+_from_user\([^{]*\{[^}]*\}\n', '', 4)])
edit('compat/compat-3.0.c', [(r'(?m)^kstrto_from_user\([^;]*;\n', '', 10)])
edit('include/linux/compat-2.6.36.h', [
    (r'#include <pcmcia/\w+\.h>\n', '', 2),
    (r'(?m)^static inline int pcmcia_(?:read|write)_config_byte\([^{]*\{[^}]*\{[^}]*\}[^}]*\}\n', '', 2)])
edit('include/linux/compat-2.6.37.h', [(r'(?m)^#define netdev_refcnt_read\(.*\n', '', 1)])
PY
  cat "$D/Makefile";;
build)
  O=$4/wifi; mkdir -p "$O"; rc=0
  make -k -C "$C" KLIB="$S" KLIB_BUILD="$S" -j"$(nproc)" > "$4/wifi-build.log" 2>&1 || rc=$?
  grep -nE 'error:|Error [0-9]+$|undefined!|No rule to make|ERROR' "$4/wifi-build.log" | head -60 || true
  [ $rc = 0 ] || { echo "WIFI BUILD FAILED"; tail -5 "$4/wifi-build.log"; exit 1; }
  if grep -q 'undefined!' "$4/wifi-build.log"; then echo "missing symbols"; exit 1; fi
  find "$C" -name '*.ko'; cp $(find "$C" -name '*.ko') "$O/"
  for k in "$O"/*.ko; do "${CROSS_COMPILE}strip" -g "$k"; "${CROSS_COMPILE}objcopy" -O binary -j .modinfo "$k" /dev/stdout | tr '\0' '\n' | grep -E '^(vermagic|depends)=' | tr '\n' ' '; ls -l "$k" | cut -d' ' -f5-; done;;
esac

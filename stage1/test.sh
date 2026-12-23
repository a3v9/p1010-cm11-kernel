#!/bin/bash
# Run the real stage 1 script in a chroot (as root) with small stand-in ramdisks.
set -u; cd "$(dirname "$0")"; B=${BB:-$(command -v busybox)}; W=$(mktemp -d); fail=0
mk() { (cd "$1" && find . -mindepth 1 | sed 's#^\./##' | sort | cpio -o -H newc --quiet); }
mkdir -p $W/rec/sbin $W/rec/res/etc $W/and/sbin
for k in rec and; do printf '#!/sbin/sh\n' > $W/$k/init; chmod 750 $W/$k/init; done
echo rec > $W/rec/which; echo and > $W/and/which; echo rc > $W/and/init.rc; echo LPM > $W/and/lpm.rc; echo x > $W/and/init.p1wifi.rc; ln -s /res/etc $W/rec/etc; ln -s ../init $W/and/sbin/ueventd
mk $W/rec > $W/recovery.cpio; mk $W/and > $W/android.cpio
sysimg() { dd if=/dev/zero of=$W/s.img bs=1M count=8 status=none; mkfs.ext4 -q $W/s.img; mkdir -p $W/m; mount $W/s.img $W/m; [ "$1" = good ] && echo x > $W/m/build.prop; umount $W/m; }
run() { # name, cmdline, system image (good|empty|none), expected ramdisk, insmods expected
  R=$W/root; rm -rf $R; mkdir -p $R/stage1 $R/lib/modules/2.6/a $R/dev $R/next; cp $B $R/stage1/busybox; cp init $R/init; chmod 755 $R/init
  for m in fsr fsr_stl rfs_glue rfs_fat j4fs; do echo $m > $R/lib/modules/2.6/a/$m.ko; done
  printf '#!/stage1/busybox sh\n/stage1/busybox cat "$1" >> /insmods\n' > $R/stage1/insmod; chmod 755 $R/stage1/insmod
  cp $W/recovery.cpio $W/android.cpio $R/stage1/; echo "$2" > $R/cmd; cp $B $R/next/busybox
  printf '#!/next/busybox sh\necho reached > /reached\n' > $R/next/go; chmod 755 $R/next/go
  D=stlX; L=; if [ $3 != none ]; then sysimg $3; L=$(losetup -f --show $W/s.img); D=${L#/dev/}; fi
  P1010_CMDLINE=/cmd P1010_SYSDEV=$D P1010_NEXT=/next/go timeout 60 chroot $R /init 2> $W/err; rc=$?; [ -z "$L" ] || losetup -d $L
  got=$(cat $R/which 2>/dev/null); ins=$(cat $R/insmods 2>/dev/null | tr '\n' ' '); ok=PASS
  [ $rc = 0 ] && [ -f $R/reached ] && [ "$got" = $4 ] && [ "$ins" = "$5" ] && [ ! -e $R/stage1 ] && [ -x $R/init ] && [ "$(stat -c %a $R/init)" = 750 ] && ! grep -q " $R" /proc/mounts || ok=FAIL
  case "$1" in charger*) [ "$(cat $R/init.rc)" = LPM ] && [ ! -e $R/init.p1wifi.rc ] || ok=FAIL;; esac
  [ $ok = PASS ] || { fail=1; cat $W/err; grep " $R" /proc/mounts; }; echo "$ok $1: started '$got', exit $rc, modules: ${ins:-none}"
  grep -q " $R" /proc/mounts && exit 1; }
M="fsr fsr_stl rfs_glue rfs_fat j4fs "
run "recovery" "loglevel=4 androidboot.mode=reboot_recovery bootmode=2 x=1" none rec ""
run "CM11 installed" "loglevel=4 bootmode=0" good and "$M"
run "system has no CM11" "loglevel=4 bootmode=0" empty rec "$M"
run "system not ext4 or missing" "loglevel=4" none rec "$M"
run "charger" "loglevel=4 bootmode=5" none and "$M"
rm -rf "$W"; [ $fail = 0 ] && echo "stage 1: ALL PASSED"; exit $fail

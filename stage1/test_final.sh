#!/bin/bash
# The all-in-one zip's CM11 script against real ext4 images: what is kept, what is erased, what stops it
set -u; cd "$(dirname "$0")"; : "${BB:?}"; T=$(mktemp -d); : "${T:?}"; fail=0; mkdir -p $T/t $T/dev $T/system $T/m
# busybox umount would release the loop devices
printf '#!/bin/bash\nif [ "$1" = umount ]; then shift; exec umount "$@"; fi\nexec %s "$@"\n' "$BB" > $T/t/busybox
printf '#!/bin/bash\necho "$6" >> %s/made\nexec mke2fs -q -F -t ext4 "$7"\n' $T > $T/t/make_ext4fs; chmod +x $T/t/*
printf ' 137 7 7680 bml7\n 137 8 7680 bml8\n 138 9 355840 stl9\n 138 11 32000 stl11\n 179 2 1966080 mmcblk0p2\n' > $T/parts; printf '\text4\n' > $T/fs
sed "s#^D=/tmp/p1010;#D=$T/t;#; s#/tmp/p1010-old#$T/old#g; s#SM=/system#SM=$T/system#; s#B=/dev/block#B=$T/dev#; s#/proc/partitions#$T/parts#; s#/proc/filesystems#$T/fs#; s#/p1010-boot #$T/p1010-boot #" p1010.sh > $T/i.sh
(cd $T/t; echo a > a; md5sum a > md5); for i in $(seq 1100); do echo "$(echo $i | md5sum | cut -d' ' -f1)  f$i"; done > $T/t/system.md5
for d in stl9 stl11 mmcblk0p2; do truncate -s 24M $T/$d.img; ln -s "$(losetup -f --show $T/$d.img)" $T/dev/$d; done
run() { : > $T/made; o=$($BB sh $T/i.sh $1 2>&1); c=$?; made=$(tr '\n' ' ' < $T/made); }
ck() { local n=$1; shift; if "$@"; then echo "PASS $n"; else echo "FAIL $n (exit $c, made: $made): $o"; fail=1; fi; }
sys() { umount $T/system 2>/dev/null; if [ "$1" = none ]; then dd if=/dev/urandom of=$T/dev/stl9 bs=1M count=8 status=none; else mke2fs -q -F -t ext4 $T/dev/stl9; mount $T/dev/stl9 $T/m; echo "ro.product.device=$1" > $T/m/build.prop; umount $T/m; fi; }
data() { if [ "$1" = none ]; then dd if=/dev/urandom of=$T/dev/mmcblk0p2 bs=1M count=8 status=none; return; fi; mke2fs -q -F -t ext4 $T/dev/mmcblk0p2; [ "$1" = empty ] && return
  mount $T/dev/mmcblk0p2 $T/m; mkdir -p $T/m/{system,app,dalvik-cache,misc/bluedroid}; echo x > $T/m/system/packages.xml; echo mine > $T/m/app/my.apk; echo d > $T/m/dalvik-cache/a.dex; echo '<N>GT-I9003</N>' > $T/m/misc/bluedroid/bt_config.xml; chown 1002:1002 $T/m/misc/bluedroid/bt_config.xml; umount $T/m; }
look() { mount -o ro $T/dev/$1 $T/m; shift; ( cd $T/m; eval "$1" ); r=$?; umount $T/m; return $r; }
kept() { [ $c = 0 ] && [ "$made" = "/system /cache " ] && look mmcblk0p2 '[ "$(cat app/my.apk)" = mine ] && [ ! -e dalvik-cache ] && [ "$(cat misc/bluedroid/bt_config.xml)" = "<N>GT-P1010</N>" ] && [ "$(stat -c %u misc/bluedroid/bt_config.xml)" = 1002 ]'; }
erased() { [ $c = 0 ] && [ "$made" = "/system /cache /data " ] && look mmcblk0p2 '[ ! -e app ]'; }
up() { grep -q " $T/system ext4" /proc/mounts && [ ! -e $T/system/build.prop ] && ! grep -q " $T/old" /proc/mounts; }
run check; ck "check, old kernel" [ $c = 0 ]
run ready; ck "old kernel: stop after the kernel" [ $c = 1 ]
echo x > $T/p1010-boot; run ready; ck "our kernel: go on" [ $c = 0 ]
: > $T/fs; run ready; ck "no ext4: do not go on" [ $c = 1 ]; printf '\text4\n' > $T/fs
sys none; data none; run format; ck "from stock: all formatted" erased; ck "new system mounted" up
sys p1wifi; data full; run format; ck "update: apps and settings kept" kept; ck "new system mounted" up
umount $T/system; run format; ck "update again after an interruption: still kept" kept
for i in $(seq 1100); do echo $i > $T/system/f$i; done; echo bad > $T/system/f9; run verify; ck "bad copy found" [ "$c$(echo "$o" | grep -c 'bad copy: f9')" = 11 ]
echo 9 > $T/system/f9; run verify; ck "verify" [ $c = 0 ]; ck "nothing left mounted" bash -c "! grep -q ' $T/' /proc/mounts"; ck "update mark removed, apps still there" look mmcblk0p2 '[ ! -e .p1010-update ] && [ -e app/my.apk ]'
sys galaxysl; data full; run format; ck "from another ROM: all formatted" erased
sys p1wifi; data empty; run format; ck "after a factory reset: all formatted" erased
sys p1wifi; data none; run format; ck "data does not open: stop" [ "$c$made$(echo "$o" | grep -c 'Nothing was changed')" = 11 ]; ck "old system untouched" look stl9 '[ -f build.prop ]'
sed -i 's/355840 stl9/200000 stl9/' $T/parts; run check; ck "other tablet: stop" [ $c = 1 ]; sed -i 's/200000 stl9/355840 stl9/' $T/parts
echo b > $T/t/a; run check; ck "damaged zip: stop" [ $c = 1 ]
umount $T/system 2>/dev/null; for d in stl9 stl11 mmcblk0p2; do losetup -d "$(readlink $T/dev/$d)"; done; [ $fail = 0 ] && echo "all-in-one: ALL PASSED"; exit $fail

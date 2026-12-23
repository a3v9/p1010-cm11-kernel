#!/bin/bash
# The driver zip's script against a real ext4 image, with the ROM's kind of busybox
set -u; cd "$(dirname "$0")"; : "${BB:?}"; T=$(mktemp -d); fail=0
r() { if [ "$4" = "$5" ] && [[ "$2" == *"$3"* ]]; then echo "PASS $1"; else echo "FAIL $1 (exit $4): $2"; fail=1; fi; }
mkdir -p $T/d/system/lib/modules $T/m; cp $BB $T/d/busybox; for i in 1 2 3; do head -c 200000 /dev/urandom > $T/d/system/lib/modules/$i.ko; done
mkdir $T/d/system/bin; echo log > $T/d/system/bin/p1010-log.sh; (cd $T/d/system; md5sum bin/* lib/modules/* > ../system.md5); printf 'lib/modules/1.ko\nlib/modules/2.ko\nlib/modules/3.ko\n' > $T/d/remove.txt
sed "s#^D=/tmp/p1010d;#D=$T/d;#; s#DEV=/dev/block/stl9#DEV=$T/loop#; s#M=/tmp/p1010d-system#M=$T/mm#" drivers.sh > $T/d/drivers.sh; (cd $T/d; find . -type f ! -name md5 | xargs md5sum > md5)
img() { umount $T/m 2>/dev/null; rm -f $T/i; truncate -s ${1}M $T/i; mke2fs -q -F -t ext4 $T/i; mount -o loop $T/i $T/m; mkdir -p $T/m/bin $T/m/lib; echo old > $T/m/bin/p1010-log.sh; echo keep > $T/m/keep; echo "ro.product.device=$2" > $T/m/build.prop; umount $T/m; }
drop() { :; }
# busybox umount releases the loop device, so attach it again for every run
run() { L=$(losetup -f --show $T/i); ln -sfn $L $T/loop; $BB sh $T/d/drivers.sh "$1" 2>&1; rc=$?; losetup -d $L 2>/dev/null; return $rc; }
look() { mount -o loop,ro $T/i $T/m; "$@"; c=$?; umount $T/m; return $c; }
same() { (cd $T/m && md5sum --quiet -c $T/d/system.md5) && [ "$(stat -c %a $T/m/bin/p1010-log.sh)$(stat -c %a $T/m/lib/modules/1.ko)" = 755644 ] && [ -f $T/m/keep ] && [ ! -e $T/m/.p1010new ]; }
gone() { [ ! -e $T/m/lib/modules/1.ko ] && [ -f $T/m/keep ] && [ -f $T/m/bin/p1010-log.sh ]; }
old() { [ "$(cat $T/m/bin/p1010-log.sh)" = old ] && [ ! -e $T/m/lib/modules ] && [ ! -e $T/m/.p1010new ]; }
img 32 p1wifi; o=$(run add); c=$?; r "add" "$o" "4 files installed and verified" $c 0; look same || { echo "FAIL files after add"; fail=1; }
o=$(run add); c=$?; r "add twice" "$o" "4 files installed" $c 0; look same || fail=1
o=$(run remove); c=$?; r "undo" "$o" "removed" $c 0; look gone || { echo "FAIL files after undo"; fail=1; }; drop
img 32 galaxysl; o=$(run add); c=$?; r "other ROM" "$o" "not installed" $c 1; look old || { echo "FAIL other ROM changed"; fail=1; }; drop
img 4 p1wifi; o=$(run add); c=$?; r "full system" "$o" "not enough space" $c 1; look old || { echo "FAIL full system changed"; fail=1; }; drop
echo x >> $T/d/system/lib/modules/2.ko; img 32 p1wifi; o=$(run add); c=$?; r "damaged zip" "$o" "zip is damaged" $c 1; look old || fail=1; drop
umount $T/m 2>/dev/null; rm -rf $T; [ $fail = 0 ] && echo "driver zip: ALL PASSED"; exit $fail

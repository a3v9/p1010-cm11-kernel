#!/bin/bash
# Run the installer's trial run (as root) on stand-in boot images, good and broken ones.
cd "$(dirname "$0")"; W=$(mktemp -d); D=/tmp/p1010k; fail=0; mkdir -p $D; cp "${BB:-$(command -v busybox)}" $D/busybox; gcc -static -o $W/insmod -x c - <<<'int main(){return 2;}'; cp $W/insmod $W/insmod.ok
mk() { (cd "$1" && find . -mindepth 1 | sed 's#^\./##' | sort | cpio -o -H newc --quiet); }
mkdir -p $W/rec/sbin $W/and/sbin; for k in rec and; do printf '#!/x\n' > $W/$k/init; chmod 750 $W/$k/init; echo a > $W/$k/default.prop; echo a > $W/$k/sbin/adbd; done
echo a > $W/rec/sbin/recovery; echo a > $W/rec/recovery.rc; ln -s recovery $W/rec/sbin/flash_image
for f in init.rc init.usb.rc charger lpm.rc init.p1wifi.rc; do echo a > $W/and/$f; done; ln -s ../init $W/and/sbin/ueventd
NR=$(cd $W/rec && find . -mindepth 1 | wc -l); NA=$(cd $W/and && find . -mindepth 1 | wc -l)
sed "s/@CWM@/$NR/; s/@CM11@/$NA/; s#/sys/block/stl9/dev#/sys/block/loop0/dev#" ${TRIAL:-trial.sh} > $W/trial.in
image() { # build boot.img from the current $W parts
  O=$W/outer; rm -rf $O; mkdir -p $O/stage1 $O/lib/modules $O/proc $O/sys; cp ${1:-init} $O/init; chmod 755 $O/init; cp $D/busybox $O/stage1/busybox; cp $W/insmod $O/stage1/insmod; chmod 755 $O/stage1/insmod
  mk $W/rec > $O/stage1/recovery.cpio; mk $W/and > $O/stage1/android.cpio; head -c 1500000 /dev/urandom > $O/lib/modules/fill
  mk $O | gzip -9 > $W/rd; head -c 1234567 /dev/urandom > $W/k
  python3 - $W $D/boot.img <<'P'
import sys,struct
w=sys.argv[1]; k,r=[open(f'{w}/{n}','rb').read() for n in('k','rd')]; p=lambda b:b+b'\0'*(-len(b)%4096)
open(sys.argv[2],'wb').write((p(struct.pack('<8s10I',b'ANDROID!',len(k),0,len(r),0,0,0,0,4096,0,0))+p(k)+p(r)).ljust(7864320,b'\xff'))
P
  sed "s/@SKIP@/$((1 + ($(stat -c %s $W/k) + 4095) / 4096))/; s/@SIZE@/$(stat -c %s $W/rd)/" $W/trial.in > $W/trial.sh
}
t() { out=$(timeout 60 $D/busybox sh $W/trial.sh 2>$W/err); rc=$?; last=$(echo "$out" | tail -1); ok=PASS
  [ $rc = $2 ] && [[ "$last" == *"$3"* ]] && ! grep -q p1010trial /proc/mounts || { ok=FAIL; fail=1; tail -5 $W/err; }; echo "$ok $1: exit $rc, $last"; $D/busybox rm -rf /tmp/p1010trial; }
image; t "good image" 0 "trial run passed"
t "same image again" 0 "trial run passed"
sed 's#^exec .*#exit 3#' init > $W/i; image $W/i; t "startup never starts init" 1 "startup did not finish"
sed 's#cpio -iu < /stage1/recovery.cpio#true#' init > $W/i; image $W/i; t "CWM not unpacked" 1 "CWM startup left the wrong files"
rm $W/and/charger; image; t "CM11 part incomplete" 1 "CM11 part has"; echo a > $W/and/charger
printf 'not a program' > $W/insmod; image; t "module loader cannot run" 1 "module loader does not run"
cp $W/insmod.ok $W/insmod; image; dd if=/dev/zero of=$D/boot.img bs=4096 count=20 seek=310 conv=notrunc status=none; t "damaged image" 1 "did not unpack"
rm -rf $W; [ $fail = 0 ] && echo "trial run: ALL PASSED"; exit $fail

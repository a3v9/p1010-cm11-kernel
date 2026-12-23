#!/tmp/p1010k/busybox sh
# Unpack the new boot image into memory and run its real stage 1 there, in a chroot, once as CWM and once as
# CM11's charger mode. Writes nothing to flash. The last line printed is the reason for a failure.
D=/tmp/p1010k; BB=$D/busybox; IMG=$D/boot.img; T=/tmp/p1010trial
NCWM=@CWM@; NCM11=@CM11@
bad() { echo "$1"; exit 1; }
num() { $BB od -An -tu4 -j$1 -N4 $IMG | $BB tr -d ' '; }
clean() {
	for m in system sys proc; do $BB grep -q " $T/$m " /proc/mounts && $BB umount $T/$m; done
	$BB grep -q " $T" /proc/mounts && bad "could not clean up"
	$BB rm -rf $T
}
K=$(num 8); R=$(num 16); [ "$K" -gt 1000000 ] && [ "$R" -gt 1000000 ] || bad "cannot read the image"
SKIP=$((1 + (K + 4095) / 4096))
unpack() {
	clean; $BB mkdir -p $T && cd $T || bad "no space"
	$BB dd if=$IMG bs=4096 skip=$SKIP 2>/dev/null | $BB head -c $R | $BB gunzip -c | $BB cpio -iu 2>/dev/null
	[ -x init ] && [ -x stage1/busybox ] && [ -x stage1/insmod ] && [ -s stage1/recovery.cpio ] && [ -s stage1/android.cpio ] || bad "startup files did not unpack"
	printf '#!/busybox sh\necho ok > /reached\n' > go; $BB cp $BB busybox; $BB chmod 755 go busybox; echo "$1" > cmd
}
run() { # name, command line, program that must exist afterwards
	unpack "$2"
	[ "$1" = CWM ] || { rm -f stage1/insmod; printf '#!/busybox sh\nexit 0\n' > stage1/insmod; $BB chmod 755 stage1/insmod; }  # modules are already loaded
	P1010_CMDLINE=/cmd P1010_NEXT=/go $BB chroot $T /init; RC=$?
	[ $RC = 0 ] && [ -f reached ] || bad "$1 startup did not finish ($RC)"
	[ -x init ] && [ ! -e stage1 ] || bad "$1 startup left the wrong files"
	for f in $3; do [ -s $f ] || [ -L $f ] || bad "$1 is missing $f"; done
	echo "$1: ok"
}
# the module loader must run on this kernel: a file that is not a module is refused, not loaded
unpack x; echo junk > junk; $BB chroot $T /stage1/insmod /junk; [ $? = 2 ] || bad "module loader does not run"
[ -e /sys/block/stl9/dev ] || bad "no stl9 in sysfs"
CMP=$($BB cpio -t < stage1/recovery.cpio 2>/dev/null | $BB wc -l); [ "$CMP" = $NCWM ] || bad "CWM part has $CMP of $NCWM files"
CMP=$($BB cpio -t < stage1/android.cpio 2>/dev/null | $BB wc -l); [ "$CMP" = $NCM11 ] || bad "CM11 part has $CMP of $NCM11 files"
run CWM "bootmode=2" "sbin/recovery sbin/adbd recovery.rc default.prop sbin/flash_image"
run CM11 "bootmode=5" "sbin/adbd sbin/ueventd init.rc init.usb.rc charger default.prop"
cd /; clean
echo "trial run passed"
exit 0

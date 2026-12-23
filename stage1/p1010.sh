#!/tmp/p1010/busybox sh
# CM11 installer for the GT-P1010. Usage: p1010.sh check|format|verify
# Writes only system (stl9), cache (stl11) and data (mmcblk0p2).
# It never writes a boot image: that is installed with Odin.
D=/tmp/p1010; BB=$D/busybox
SYS=stl9; CACHE=stl11; DATA=mmcblk0p2; B=/dev/block
OUTFD=$($BB tr '\0' '\n' < /proc/$PPID/cmdline | $BB sed -n 3p)
say() {
	if [ -n "$OUTFD" ] && [ "$OUTFD" -eq "$OUTFD" ] 2>/dev/null; then
		echo "ui_print $1" >&$OUTFD; echo "ui_print" >&$OUTFD
	fi
	echo "$1"
}
# Samsung's driver reports a size only after the partition has been opened once
kb() {
	$BB dd if=$B/$1 of=/dev/null bs=4096 count=1 2>/dev/null
	$BB awk -v n="$1" '$4==n {print $3}' /proc/partitions
}
fail() { say "STOPPED: $1"; [ "$2" ] || say "Nothing was changed."; exit 1; }
between() { [ "$1" -ge "$2" ] 2>/dev/null && [ "$1" -le "$3" ]; }
umount_dev() {
	$BB grep "^$B/$1 " /proc/mounts | while read d m r; do $BB umount "$m"; done
	! $BB grep -q "^$B/$1 " /proc/mounts
}
mkfs() {
	S=$(kb $1); [ -n "$S" ] || fail "lost sight of $1" x
	$D/make_ext4fs -b 4096 -l $((S * 1024)) -a $2 $B/$1 || fail "could not format $2" x
}

case "$1" in
check)
	S7=$(kb bml7); [ "$S7" = 7680 ] || fail "boot partition is '$S7' KB, expected 7680. Not a GT-P1010?"
	SS=$(kb $SYS); between "$SS" 340000 366080 || fail "system partition is '$SS' KB. Not a GT-P1010?"
	SC=$(kb $CACHE); between "$SC" 20000 35840 || fail "cache partition is '$SC' KB. Not a GT-P1010?"
	SD=$(kb $DATA); between "$SD" 1000000 2000000 || fail "data partition is '$SD' KB. Not a GT-P1010?"
	$BB grep -qw ext4 /proc/filesystems && [ -f /p1010-boot ] || fail "flash p1010-boot-test5.zip first, then reboot recovery"
	( cd $D && $BB md5sum -c md5 >/dev/null 2>&1 ) || fail "zip is damaged, copy it again"
	say "GT-P1010 confirmed"
	;;
format)
	for p in $SYS $CACHE $DATA; do umount_dev $p || fail "$p is busy. Reboot recovery and try again"; done
	say "Formatting system, cache and data..."
	mkfs $SYS /system; mkfs $CACHE /cache; mkfs $DATA /data
	$BB mkdir -p /system
	$BB mount -t ext4 -o rw,noatime $B/$SYS /system || fail "could not mount the new system" x
	;;
verify)
	( cd /system && $BB md5sum -c $D/system.md5 2>/dev/null | $BB grep -v ': OK$' > $D/bad )
	N=$($BB wc -l < $D/system.md5); G=$(cd /system && $BB md5sum -c $D/system.md5 2>/dev/null | $BB grep -c ': OK$')
	[ -s $D/bad ] && fail "bad copy: $($BB head -n 1 $D/bad)" x
	[ "$N" -gt 1000 ] && [ "$G" = "$N" ] || fail "only $G of $N system files are correct" x
	say "All $N system files verified"
	$BB sync; umount_dev $SYS
	;;
*)	exit 1 ;;
esac
exit 0

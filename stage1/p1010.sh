#!/tmp/p1010/busybox sh
# CM11 installer for the GT-P1010. Usage: p1010.sh check|ready|format|verify
# Writes only system (stl9), cache (stl11) and data (mmcblk0p2). The kernel is written by kernel.sh.
D=/tmp/p1010; BB=$D/busybox; SM=/system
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
# what is on the tablet now is looked at here, never in its usual place
look() { $BB mkdir -p /tmp/p1010-old; $BB mount -t ext4 -o $2,noatime $B/$1 /tmp/p1010-old 2>/dev/null; }

case "$1" in
check)
	S7=$(kb bml7); [ "$S7" = 7680 ] || fail "boot partition is '$S7' KB, expected 7680. Not a GT-P1010?"
	SS=$(kb $SYS); between "$SS" 340000 366080 || fail "system partition is '$SS' KB. Not a GT-P1010?"
	SC=$(kb $CACHE); between "$SC" 20000 35840 || fail "cache partition is '$SC' KB. Not a GT-P1010?"
	SD=$(kb $DATA); between "$SD" 1000000 2000000 || fail "data partition is '$SD' KB. Not a GT-P1010?"
	( cd $D && $BB md5sum -c md5 >/dev/null 2>&1 ) || fail "zip is damaged, copy it again"
	say "GT-P1010 confirmed"
	;;
ready)	# CM11 can only be written while this ROM's kernel is running
	$BB grep -qw ext4 /proc/filesystems && [ -f /p1010-boot ] || exit 1
	;;
format)
	for p in $SYS $CACHE $DATA; do umount_dev $p || fail "$p is busy. Reboot recovery and try again"; done
	# Apps and settings stay only if this ROM is already installed, or an update of it was interrupted
	OURS=; KEEP=
	if look $SYS ro; then
		$BB grep -q '^ro.product.device=p1wifi$' /tmp/p1010-old/build.prop 2>/dev/null && OURS=1
		$BB umount /tmp/p1010-old || fail "system is busy. Reboot recovery and try again"
	fi
	if look $DATA rw; then
		[ -f /tmp/p1010-old/.p1010-update ] && OURS=1
		if [ "$OURS" ] && [ -s /tmp/p1010-old/system/packages.xml ]; then
			KEEP=1; echo 1 > /tmp/p1010-old/.p1010-update || fail "data is full or read-only"
			$BB rm -rf /tmp/p1010-old/dalvik-cache   # made again at the next start
			# the old default Bluetooth name was the Galaxy SL's
			for f in /tmp/p1010-old/misc/bluedroid/bt_config.*; do
				$BB grep -q GT-I9003 $f 2>/dev/null && $BB sed 's/GT-I9003/GT-P1010/g' $f > $D/bt && [ -s $D/bt ] && $BB cat $D/bt > $f
			done
			$BB sync
		fi
		$BB umount /tmp/p1010-old || fail "data is busy. Reboot recovery and try again"
	elif [ "$OURS" ]; then
		fail "your data does not open. To erase it, choose wipe data/factory reset first"
	fi
	if [ "$KEEP" ]; then say "Keeping your apps and settings"; say "Formatting system and cache..."
	else say "Formatting system, cache and data..."; fi
	mkfs $SYS /system; mkfs $CACHE /cache; [ "$KEEP" ] || mkfs $DATA /data
	$BB mkdir -p $SM
	$BB mount -t ext4 -o rw,noatime $B/$SYS $SM || fail "could not mount the new system" x
	;;
verify)
	( cd $SM && $BB md5sum -c $D/system.md5 2>/dev/null | $BB grep -v ': OK$' > $D/bad )
	N=$($BB wc -l < $D/system.md5); G=$(cd $SM && $BB md5sum -c $D/system.md5 2>/dev/null | $BB grep -c ': OK$')
	[ -s $D/bad ] && fail "bad copy: $($BB head -n 1 $D/bad)" x
	[ "$N" -gt 1000 ] && [ "$G" = "$N" ] || fail "only $G of $N system files are correct" x
	say "All $N system files verified"
	$BB sync; umount_dev $SYS
	look $DATA rw && { $BB rm -f /tmp/p1010-old/.p1010-update; $BB umount /tmp/p1010-old; }
	;;
*)	exit 1 ;;
esac
exit 0

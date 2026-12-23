#!/tmp/p1010d/busybox sh
# Adds driver files to an installed CM11 (GT-P1010). Usage: drivers.sh add|remove
# Writes only inside /system (stl9). Nothing is formatted, data is not touched.
D=/tmp/p1010d; BB=$D/busybox; DEV=/dev/block/stl9; M=/tmp/p1010d-system
OUTFD=$($BB tr '\0' '\n' < /proc/$PPID/cmdline | $BB sed -n 3p)
say() {
	if [ -n "$OUTFD" ] && [ "$OUTFD" -eq "$OUTFD" ] 2>/dev/null; then
		echo "ui_print $1" >&$OUTFD; echo "ui_print" >&$OUTFD
	fi
	echo "$1"
}
done_with() { $BB sync; $BB umount $M 2>/dev/null; }
fail() { $BB rm -rf $M/.p1010new 2>/dev/null; done_with; say "STOPPED: $1"; say "${2:-Nothing was changed.}"; exit 1; }
( cd $D && $BB md5sum -c md5 >/dev/null 2>&1 ) || { say "STOPPED: zip is damaged, copy it again"; say "Nothing was changed."; exit 1; }
$BB grep "^$DEV " /proc/mounts | while read d m r; do $BB umount "$m"; done
$BB mkdir -p $M; $BB mount -t ext4 -o rw,noatime $DEV $M || fail "cannot open the system partition"
$BB grep -q '^ro.product.device=p1wifi$' $M/build.prop 2>/dev/null || fail "CM11 for GT-P1010 is not installed"
case "$1" in
add)
	NEED=$($BB du -sk $D/system | $BB awk '{print $1}'); FREE=$($BB df -k $M | $BB awk 'END {print $(NF-2)}')
	[ "$FREE" -gt $((NEED + 4096)) ] 2>/dev/null || fail "not enough space in system ($FREE KB free)"
	# copy next to the old files and check, then switch them over
	$BB rm -rf $M/.p1010new; $BB mkdir $M/.p1010new && $BB cp -r $D/system/. $M/.p1010new/ && $BB sync || fail "copy failed"
	( cd $M/.p1010new && $BB md5sum -c $D/system.md5 >/dev/null 2>&1 ) || fail "bad copy"
	while read sum f; do
		$BB mkdir -p "$M/${f%/*}" && $BB chown 0:0 "$M/.p1010new/$f" && $BB chmod 0644 "$M/.p1010new/$f" &&
		$BB mv -f "$M/.p1010new/$f" "$M/$f" || fail "could not place $f" "Install this zip again."
	done < $D/system.md5
	$BB chmod 0755 $M/bin/p1010-log.sh; $BB chown 0:2000 $M/bin/p1010-log.sh
	$BB rm -rf $M/.p1010new; $BB sync
	( cd $M && $BB md5sum -c $D/system.md5 >/dev/null 2>&1 ) || fail "final check failed" "Install this zip again."
	done_with; say "$($BB wc -l < $D/system.md5) files installed and verified" ;;
remove)
	while read f; do $BB rm -f "$M/$f"; done < $D/remove.txt
	done_with; say "Test drivers removed" ;;
*)	fail "wrong use" ;;
esac
exit 0

#!/tmp/p1010k/busybox sh
# Writes the kernel + CWM image to the P1010 boot partition (bml7) and nothing else,
# with CWM's own flash_image. Never use "flash_image recovery": that also writes bml8.
D=/tmp/p1010k; BB=$D/busybox; IMG=$D/boot.img; SIZE=7864320
BML=/dev/block/bml7; FLASH=/sbin/flash_image; BAK=/sdcard/p1010-kernel-before-@NAME@.img
OUTFD=$($BB tr '\0' '\n' < /proc/$PPID/cmdline | $BB sed -n 3p)
say() {
	if [ -n "$OUTFD" ] && [ "$OUTFD" -eq "$OUTFD" ] 2>/dev/null; then
		echo "ui_print $1" >&$OUTFD; echo "ui_print" >&$OUTFD
	fi
	echo "$1"
}
stop() { say "STOPPED: $1"; say "Nothing was changed."; exit 1; }
kb() {
	$BB dd if=/dev/block/$1 of=/dev/null bs=4096 count=1 2>/dev/null
	$BB awk -v n="$1" '$4==n {print $3}' /proc/partitions
}
sum() { $BB md5sum < "$1" | $BB cut -d' ' -f1; }
# read the flash itself, not the copy kept in memory
flashsum() { $BB sync; echo 3 > /proc/sys/vm/drop_caches; $BB dd if=$BML bs=4096 2>/dev/null | $BB md5sum | $BB cut -d' ' -f1; }

say "Checking the tablet..."
S=$(kb bml7); [ "$S" = 7680 ] || stop "boot partition is '$S' KB, expected 7680. Not a GT-P1010?"
S=$(kb bml8); [ "$S" = 7680 ] || stop "recovery partition is '$S' KB, expected 7680. Not a GT-P1010?"
S=$(kb stl9); [ "$S" = 355840 ] || stop "system partition is '$S' KB, expected 355840. Not a GT-P1010?"
[ -x $FLASH ] || stop "this recovery has no flash_image. Use the Odin file"
NEW=$(sum $IMG); [ "$NEW" = "$(cat $D/boot.md5)" ] || stop "zip is damaged, copy it again"
$BB grep -q ' /sdcard ' /proc/mounts || stop "the SD storage is not mounted"
OLD=$(flashsum); [ -n "$OLD" ] || stop "cannot read the current kernel"
[ "$OLD" = "$NEW" ] && { say "This kernel is already installed."; exit 0; }

if [ -f $D/trial.sh ]; then
	say "Trial run of the new startup, in memory..."
	$BB sh $D/trial.sh > $D/trial.log 2>&1 || { $BB cp $D/trial.log /sdcard/p1010-trial.log; stop "trial run failed: $($BB tail -n 1 $D/trial.log)"; }
fi

say "Saving the current kernel..."
$BB dd if=$BML of=$BAK bs=4096 2>/dev/null; $BB sync
[ "$($BB wc -c < $BAK)" = $SIZE ] && [ "$(sum $BAK)" = "$OLD" ] || stop "could not save the current kernel. Is the SD storage full?"

say "Writing the new kernel. Do not turn it off..."
$FLASH boot $IMG
[ "$(flashsum)" = "$NEW" ] && { say "Written and verified."; exit 0; }

say "The new kernel was not written correctly. Putting the old one back..."
for i in 1 2 3; do
	$FLASH boot $BAK
	[ "$(flashsum)" = "$OLD" ] && { say "STOPPED: the old kernel is back. Safe to reboot."; exit 1; }
done
say "STOPPED: the boot partition is damaged."
say "DO NOT REBOOT OR TURN OFF. Use Odin to fix it."
exit 1

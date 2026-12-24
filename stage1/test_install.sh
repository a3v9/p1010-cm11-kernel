#!/bin/bash
# Run the kernel installer with the tablet's busybox version.
cd "$(dirname "$0")"; T=$(mktemp -d); fail=0; mkdir -p $T/t $T/k $T/dev $T/sd $T/system; cp "$BB" $T/t/busybox; cp "$BB" $T/k/busybox
r() { echo "$2" | grep -q "$3" && [ $4 = $5 ] && echo "PASS $1" || { echo "FAIL $1: $4 $2"; fail=1; }; }
parts() { printf 'major minor #blocks name\n\n 137 7 %s bml7\n 137 8 7680 bml8\n 138 9 355840 stl9\n 138 11 32000 stl11\n 179 2 1966080 mmcblk0p2\n' $1 > $T/parts; }
S="s#/proc/partitions#$T/parts#; s#/proc/filesystems#$T/fs#; s#/dev/block#$T/dev#g; s#/proc/mounts#$T/mounts#g; s#/sdcard/p1010#$T/sd/p1010#g; s#cd /system#cd $T/system#g; s#/p1010-boot #$T/p1010-boot #; s#/sbin/flash_image#$T/flash#"
sed "s#^D=/tmp/p1010k#D=$T/k#; s#@NAME@#x#; $S" kernel.sh > $T/k.sh
sh() { $BB sh "$@" 2>&1; }
parts 7680
echo "x /sdcard vfat" > $T/mounts; head -c 7864320 /dev/urandom > $T/dev/bml7; cp $T/dev/bml7 $T/old; head -c 7864320 /dev/urandom > $T/k/boot.img; md5sum < $T/k/boot.img | cut -d' ' -f1 > $T/k/boot.md5
printf '#!/bin/bash\ndd if="$2" of=%s/dev/bml7 conv=notrunc status=none\n' $T > $T/flash; chmod +x $T/flash
echo 'echo why; exit 1' > $T/k/trial.sh; o=$(sh $T/k.sh); c=$?; r "kernel, trial fails" "$o" "trial run failed: why" $c 1; cmp -s $T/dev/bml7 $T/old || { echo "FAIL kernel changed"; fail=1; }
echo 'exit 0' > $T/k/trial.sh; o=$(sh $T/k.sh); c=$?; r "kernel install" "$o" "Written and verified" $c 0; cmp $T/dev/bml7 $T/k/boot.img && cmp $T/sd/p1010-kernel-before-x.img $T/old || fail=1
rm -rf $T; [ $fail = 0 ] && echo "installers: ALL PASSED"; exit $fail

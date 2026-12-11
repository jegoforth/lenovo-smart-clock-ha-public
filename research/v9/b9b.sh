#!/bin/bash
set -e
B="/mnt/c/Users/<user>/Claude projects/lenovo-smart-clock-backup"; O=/root/v4; W=/mnt/c/Users/<user>/AppData/Local/Temp/claude/s/715181691742/scratchpad/v4
cp "$B/system_a-v8-diag.bin" $O/sys8.img
cp $W/clockdiag-v9b.sh $O/clockdiag8.sh
cd $O
debugfs -w sys8.img <<DBG
cd /system/etc
rm clockdiag.sh
write clockdiag8.sh clockdiag.sh
sif clockdiag.sh mode 0100755
sif clockdiag.sh uid 0
sif clockdiag.sh gid 2000
ea_set clockdiag.sh security.selinux "u:object_r:system_file:s0\000"
DBG
debugfs -R "stat /system/etc/clockdiag.sh" sys8.img 2>/dev/null | grep -E "Mode|selinux"
debugfs -R "cat /system/etc/clockdiag.sh" sys8.img 2>/dev/null | grep -c -e netcat -e "ava()" || true
e2fsck -fn sys8.img | tail -1
cp sys8.img $W/sys9b-fs.img

#!/bin/sh
# Fast watch (20/s) of the candidate pins and the PMIC key interrupts for $1 seconds.
D=/sys/devices/platform/soc/1000b000.pinctrl/mt_gpio
O=/run/btn2; rm -rf $O; mkdir -p $O
cat /dev/input/event0 > $O/ev0.bin & CP=$!
prev=""; end=$(( $(date +%s) + $1 ))
while [ $(date +%s) -lt $end ]; do
  cur="$(grep -E '^ +(23|40|41|42|43|44|45|46):' $D | awk '{printf "%s=%s ", $1, substr($2,4,1)}') $(grep pmic-keys /proc/interrupts | awk '{printf "%s ", $2+$3}')"
  [ "$cur" != "$prev" ] && echo "$(cut -d' ' -f1 /proc/uptime) $cur" >> $O/log.txt; prev="$cur"
  usleep 50000
done
kill $CP; echo done > $O/finished

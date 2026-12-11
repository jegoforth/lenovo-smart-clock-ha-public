#!/system/bin/sh
# clockdiag v9: collects logs into /data/clockdiag, starts the Ava voice satellite app after boot
# (and restarts it if it dies), and brings Wi-Fi up by hand if the framework has not done it.
# v9 change: the unauthenticated root shell on TCP 2323 is removed.
D=/data/clockdiag
mkdir -p $D $D/wpa
chmod 0777 $D
echo "boot $(date) enforce=$(getenforce 2>&1)" >> $D/runs.txt


snap() {
  dmesg > $D/dmesg.txt 2>&1
  logcat -d -b all -v time > $D/logcat.txt 2>&1
  getprop > $D/props.txt 2>&1
  ps -A > $D/ps.txt 2>&1
  ip addr > $D/ip.txt 2>&1
  { cat /proc/mounts; echo; ls -la /data/misc/wifi; echo; ls /sys/class/net; ls -la /dev/wmtWifi; echo; ls -la /dev/block; } > $D/misc.txt 2>&1
  chmod 0666 $D/*.txt
}

# Copy everything to a FAT USB stick in the clock's USB-A port, if one is present.
# If the stick has clockcmd.sh at its root and no clockdiag/cmd_out.txt yet, run it and save the output there.
usbcopy() {
  M=/data/clockdiag/usbmnt
  mkdir -p $M
  for dev in /dev/block/sda1 /dev/block/sdb1 /dev/block/sda /dev/block/sdb; do
    [ -b $dev ] || continue
    mount -t vfat -o rw,noatime $dev $M 2>>$D/usb.txt || continue
    mkdir -p $M/clockdiag
    if [ -f $M/clockcmd.sh ] && [ ! -f $M/clockdiag/cmd_out.txt ]; then
      /system/bin/sh $M/clockcmd.sh > $M/clockdiag/cmd_out.txt 2>&1
    fi
    cp $D/*.txt $M/clockdiag/ 2>>$D/usb.txt
    [ -f $D/wpa.conf ] && sed -e 's/psk=.*/psk=(hidden)/' $D/wpa.conf > $M/clockdiag/wpa.conf.txt
    echo "copied $(date) from $dev loop=$i" > $M/clockdiag/stamp.txt
    sync
    umount $M
    echo "$(date) copied to $dev" >> $D/usb.txt
    return
  done
}

wifi_up() {
  if ip -4 addr show wlan0 2>/dev/null | grep -q "inet "; then
    echo "$(date) wifi already has an address, not touching it" >> $D/runs.txt
    return
  fi
  X=/data/misc/wifi/WifiConfigStore.xml
  dec() { sed -e 's/&quot;/"/g' -e "s/&apos;/'/g" -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&amp;/\&/g'; }
  SSID=$(grep -m1 'name="SSID"' $X | sed -e 's/.*name="SSID">//' -e 's/<\/string>.*//' | dec)
  PSK=$(grep -m1 'name="PreSharedKey"' $X | sed -e 's/.*name="PreSharedKey">//' -e 's/<\/string>.*//' | dec)
  echo "$(date) manual wifi: ssid=$SSID psk_len=${#PSK}" >> $D/runs.txt
  [ -z "$SSID" ] && { echo "no SSID found in $X" >> $D/runs.txt; ls -la /data/misc/wifi >> $D/runs.txt 2>&1; return; }
  {
    echo "ctrl_interface=DIR=$D/wpa"
    echo "network={"
    echo "  ssid=$SSID"
    if [ -n "$PSK" ]; then echo "  psk=$PSK"; echo "  key_mgmt=WPA-PSK"; else echo "  key_mgmt=NONE"; fi
    echo "}"
  } > $D/wpa.conf
  chmod 0600 $D/wpa.conf
  [ -e /dev/wmtWifi ] && echo 1 > /dev/wmtWifi
  sleep 3
  ip link set wlan0 up >> $D/runs.txt 2>&1
  /vendor/bin/hw/wpa_supplicant -iwlan0 -Dnl80211 -c$D/wpa.conf -B -P$D/wpa.pid >> $D/runs.txt 2>&1
  sleep 20
  ip addr add <clock-ip>/24 dev wlan0 >> $D/runs.txt 2>&1
  ip route add default via <gateway-ip> dev wlan0 >> $D/runs.txt 2>&1
  ip rule add from all lookup main pref 99 >> $D/runs.txt 2>&1
  iptables -I INPUT -i wlan0 -j ACCEPT >> $D/runs.txt 2>&1
  iptables -I OUTPUT -o wlan0 -j ACCEPT >> $D/runs.txt 2>&1
  setprop service.adb.tcp.port 5555
  stop adbd; start adbd
  echo "$(date) manual wifi done" >> $D/runs.txt
}

# Start Ava (com.example.ava) once Android has booted, and again if its process goes away.
# Ava's own "Autostart service" setting then starts the satellite service.
ava() {
  [ "$(getprop sys.boot_completed)" = "1" ] || return
  pm list packages com.example.ava 2>/dev/null | grep -q com.example.ava || return
  if [ -z "$(pidof com.example.ava)" ]; then
    am start -n com.example.ava/.MainActivity >> $D/runs.txt 2>&1
    echo "$(date) started ava" >> $D/runs.txt
  fi
}

i=0
while true; do
  i=$((i+1))
  # Full log snapshots for the first 10 minutes, then every 5 minutes (less flash wear).
  if [ $i -le 40 ] || [ $((i % 20)) -eq 0 ]; then snap; fi
  [ $i -ge 4 ] && ava
  [ $i -eq 12 ] && wifi_up
  usbcopy
  sleep 15
done

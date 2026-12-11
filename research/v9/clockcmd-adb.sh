# Run once by clockdiag from the USB stick: turn on adb over Wi-Fi (port 5555), persistently.
echo "== $(date) enabling adb over Wi-Fi"
setprop persist.adb.tcp.port 5555
setprop service.adb.tcp.port 5555
stop adbd; sleep 1; start adbd; sleep 3
getprop persist.adb.tcp.port; getprop service.adb.tcp.port
netstat -tln | grep 5555
ls -la /data/misc/adb/adb_keys

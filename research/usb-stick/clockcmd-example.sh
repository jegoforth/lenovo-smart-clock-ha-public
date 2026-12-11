# clockcmd-example.sh: first-time setup for a Lenovo Smart Clock (gen 1) running this project's
# diagnostic system image (v8 or later). Save it as clockcmd.sh at the root of a FAT32 USB stick.
# When the stick is in the clock's USB-A port, the image's clockdiag service runs it once, as root,
# and saves its output to clockdiag/cmd_out.txt on the stick. Delete (or move) that file to run it again.
#
# Put these next to it on the stick:
#   clockwifi.txt  line 1: your Wi-Fi network name (<SSID>), line 2: its password (<PSK>)
#   adbkey.pub     your computer's adb public key (<ADB_PUBKEY>), from ~/.android/adbkey.pub
#
# What it does:
#   1. stops the Cast app that crash-loops on an unlocked clock
#   2. trusts your computer's adb key and turns on adb over Wi-Fi (port 5555), persistently
#   3. adds your Wi-Fi network to Android's saved networks and restarts the framework, so it joins
#      with DHCP like a normally set-up device
# The output never contains the password (only its length).

M=/data/clockdiag/usbmnt; D=/data/clockdiag; X=/data/misc/wifi/WifiConfigStore.xml
echo "== info"; id; cat /proc/uptime; getprop sys.boot_completed

# 1. The Cast receiver fails "factory credentials" on an unlocked device and restarts forever.
pm disable com.google.android.apps.mediashell 2>&1

# 2. adb: trust the key from the stick, listen on TCP 5555 from now on.
if [ -f $M/adbkey.pub ]; then
  mkdir -p /data/misc/adb
  tr -d '\r' < $M/adbkey.pub >> /data/misc/adb/adb_keys
  chown system:shell /data/misc/adb/adb_keys; chmod 0640 /data/misc/adb/adb_keys
  chcon u:object_r:adb_keys_file:s0 /data/misc/adb/adb_keys
  echo "adb key added ($(wc -l < /data/misc/adb/adb_keys) key(s) trusted)"
fi
setprop persist.adb.tcp.port 5555
setprop service.adb.tcp.port 5555
stop adbd; sleep 1; start adbd

# 3. Wi-Fi.
if [ ! -f $M/clockwifi.txt ]; then echo "no clockwifi.txt on stick, stopping here"; exit 0; fi
esc() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g' -e "s/'/\&apos;/g"; }
SSID=$(sed -n 1p $M/clockwifi.txt | tr -d '\r' | esc)    # <SSID>
PSK=$(sed -n 2p $M/clockwifi.txt | tr -d '\r' | esc)     # <PSK>
echo "ssid=[$SSID] psk_len=${#PSK}"
[ -f $X ] && cp $X $D/WifiConfigStore.xml.before
cat > $D/wcs.new <<XML
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<WifiConfigStoreData>
<int name="Version" value="1" />
<NetworkList>
<Network>
<WifiConfiguration>
<string name="ConfigKey">&quot;$SSID&quot;WPA_PSK</string>
<string name="SSID">&quot;$SSID&quot;</string>
<null name="BSSID" />
<string name="PreSharedKey">&quot;$PSK&quot;</string>
<int name="WEPTxKeyIndex" value="0" />
<boolean name="HiddenSSID" value="false" />
<boolean name="RequirePMF" value="false" />
<byte-array name="AllowedKeyMgmt" num="1">02</byte-array>
<byte-array name="AllowedProtocols" num="1">03</byte-array>
<byte-array name="AllowedAuthAlgos" num="1">01</byte-array>
<byte-array name="AllowedGroupCiphers" num="1">0f</byte-array>
<byte-array name="AllowedPairwiseCiphers" num="1">06</byte-array>
<boolean name="Shared" value="true" />
<int name="Status" value="2" />
<int name="CreatorUid" value="1000" />
</WifiConfiguration>
<NetworkStatus>
<string name="SelectionStatus">NETWORK_SELECTION_ENABLED</string>
<string name="DisableReason">NETWORK_SELECTION_ENABLE</string>
<null name="ConnectChoice" />
<long name="ConnectChoiceTimeStamp" value="-1" />
<boolean name="HasEverConnected" value="false" />
</NetworkStatus>
<IpConfiguration>
<string name="IpAssignment">DHCP</string>
<string name="ProxySettings">NONE</string>
</IpConfiguration>
</Network>
</NetworkList>
<PasspointConfigData>
<long name="ProviderIndex" value="0" />
</PasspointConfigData>
</WifiConfigStoreData>
XML
cp $D/wcs.new $X
rm $D/wcs.new
chown system:system $X; chmod 0600 $X; chcon u:object_r:wifi_data_file:s0 $X
ls -lZ $X
setprop ctl.restart zygote          # Android re-reads WifiConfigStore.xml and joins the network
echo "framework restarted at $(cat /proc/uptime)"
sleep 90
echo "== result"; ip -4 addr show wlan0
GW=$(ip route show table all | grep -m1 '^default via' | cut -d' ' -f3)
[ -n "$GW" ] && ping -c 2 -W 2 $GW
logcat -d -b all -v time | grep -iE "WifiConfigManager|WifiStateMachine|Dhcp" | tail -40

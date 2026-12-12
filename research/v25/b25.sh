#!/bin/bash
# Builds the v25 system_a filesystem: v24 plus the Wi-Fi band keeper (TECHO5 t5_wifi_prefer5, pinning by BSSID for the MT7668 driver).
set -e
B="${BACKUP:-/path/to/backup}"; W=${SCRATCH:-/path/to/scratch}/v25b
O=/root/v25; R=$O/rootfs; REL=https://dl-cdn.alpinelinux.org/alpine/v3.25
rm -rf $O; mkdir -p $O $R; cd $O
curl -sSfO $REL/releases/armv7/alpine-minirootfs-3.25.0-armv7.tar.gz
echo "0bfc1d72e51e9549422457c6af82d9372bf9eb843da3750a81b74af71b05cc8f  alpine-minirootfs-3.25.0-armv7.tar.gz" | sha256sum -c
tar xzf alpine-minirootfs-3.25.0-armv7.tar.gz -C $R
curl -sSfO $REL/main/x86_64/apk-tools-static-3.0.12-r0.apk
mkdir apkst && tar xzf apk-tools-static-3.0.12-r0.apk -C apkst 2>/dev/null || true
APK=$(find apkst -name 'apk.static' | head -1)
# Signatures are checked against the keys shipped in the minirootfs.
$APK --arch armv7 --root $R --keys-dir $R/etc/apk/keys -X $REL/main -X $REL/community -U --no-scripts \
  add dropbear wpa_supplicant iw busybox-extras webrtc-audio-processing-1
cp $W/init $R/init; chmod 755 $R/init
mkdir -p $R/usr/local/lib; cp $W/wifi-keeper.sh $R/usr/local/lib/wifi-keeper.sh; chmod 644 $R/usr/local/lib/wifi-keeper.sh
mkdir -p $R/root/.ssh; cp $W/authorized_keys $R/root/.ssh/authorized_keys; chmod 700 $R/root/.ssh; chmod 600 $R/root/.ssh/authorized_keys
arm-linux-gnueabihf-gcc -static -O2 -o $R/sbin/rebootto $W/rebootto.c
arm-linux-gnueabihf-gcc -static -O2 -o $R/usr/sbin/i2cseq $W/i2cseq.c
mkdir -p $R/data $R/usr/local/bin; cp /root/build/echod-sparrow-v22 $R/usr/local/bin/echod; cp /root/aecsdk/build/techo5-aec $R/usr/local/bin/techo5-aec; chmod 755 $R/usr/local/bin/techo5-aec; touch $R/etc/echod.yaml; mkdir -p $R/usr/share/udhcpc; cp $W/sparrow.script $R/usr/share/udhcpc/sparrow.script; chmod 755 $R/usr/share/udhcpc/sparrow.script; mkdir -p $R/usr/share/v17; cp $W/*.bin $R/usr/share/v17/
python3 -c "import wave;w=wave.open('$R/usr/share/v17/silence.wav','wb');w.setnchannels(2);w.setsampwidth(2);w.setframerate(48000);w.writeframes(bytes(48000*4*8));w.close()"
# Vendor Wi-Fi/BT modules from the stock system image, firmware from the stock vendor image.
debugfs -R "dump /system/lib/modules/4.4.95+/kernel/drivers/misc/mediatek/connectivity/wlan/gen4-mt7668/wlan_drv_gen4_mt7668.ko $O/wlan.ko" "$B/system_a.bin"
debugfs -R "dump /system/lib/modules/4.4.95+/kernel/drivers/misc/mediatek/connectivity/bt/mt76xx/sdio/btmtksdio.ko $O/bt.ko" "$B/system_a.bin"
mkdir -p $R/lib/modules/4.4.95+ $R/lib/firmware $R/vendor
cp $O/wlan.ko $R/lib/modules/4.4.95+/wlan_drv_gen4_mt7668.ko; cp $O/bt.ko $R/lib/modules/4.4.95+/btmtksdio.ko
for f in $(debugfs -R "ls /firmware" "$B/vendor_a.bin" 2>/dev/null | tr -s ' ' '\n' | grep -E '\.(bin|dat|cfg)$|fw'); do
  debugfs -R "dump /firmware/$f $R/lib/firmware/$f" "$B/vendor_a.bin" 2>/dev/null
done
# tinyalsa 1.1.1 (static) and the test tone for the chime.
mkdir -p $R/usr/share/v11
cp ${SCRATCH:-/path/to/scratch}/v4/old_tinyplay $R/usr/bin/tinyplay
cp ${SCRATCH:-/path/to/scratch}/v4/old_tinymix $R/usr/bin/tinymix
chmod 755 $R/usr/bin/tinyplay $R/usr/bin/tinymix
python3 -c "import wave,struct,math;w=wave.open('$R/usr/share/v11/tone.wav','wb');w.setnchannels(2);w.setsampwidth(2);w.setframerate(48000);w.writeframes(b''.join(struct.pack('<hh',v,v) for v in (int(1500*math.sin(2*math.pi*880*i/48000)*min(1,(9600-i)/2400,i/480)) for i in range(9600))));w.close()"
ls -la $R/lib/firmware $R/lib/modules/4.4.95+
mkdir -p $R/etc; ln -sf /lib/firmware $R/etc/firmware
ln -sf /bin/busybox $R/sbin/mdev 2>/dev/null || true
echo "clock-linux" > $R/etc/hostname
# Root is read-only: point the files these tools write at tmpfs.
rm -rf $R/etc/dropbear; ln -s /run/dropbear $R/etc/dropbear
rm -f $R/etc/resolv.conf; ln -s /run/resolv.conf $R/etc/resolv.conf
# The time zone Home Assistant gives echod lives on userdata (feature/timezone).
rm -f $R/etc/localtime $R/etc/timezone; ln -s /data/misc/techo5/localtime $R/etc/localtime; ln -s /data/misc/techo5/timezone $R/etc/timezone
# Filesystem with exactly system_a's geometry; no ext4 features newer than kernel 4.4 can mount.
truncate -s 528314368 fs.img
mkfs.ext4 -q -F -b 4096 -m 0 -L system -O ^orphan_file,^metadata_csum_seed,^metadata_csum -d $R fs.img 128983
e2fsck -fn fs.img | tail -1
du -sh $R
# Splice into a copy of the v9b partition image (keeps its tail layout), then the hash tree is rebuilt on the PC side.
cp "$B/system_a-v9b-diag.bin" sys25.img
dd if=fs.img of=sys25.img conv=notrunc bs=4M status=none
cp sys25.img $W/sys25-fs.img

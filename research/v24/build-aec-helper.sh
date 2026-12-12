set -e
SDK=/root/aecsdk; REL=https://dl-cdn.alpinelinux.org/alpine/v3.25; APK=$(find /root/v23/apkst -name apk.static | head -1)
rm -rf $SDK; mkdir -p $SDK; tar xzf /root/v23/alpine-minirootfs-3.25.0-armv7.tar.gz -C $SDK
cp /etc/resolv.conf $SDK/etc/resolv.conf
$APK --arch armv7 --root $SDK --keys-dir $SDK/etc/apk/keys -X $REL/main -X $REL/community -U add build-base webrtc-audio-processing-1-dev pkgconf 2>&1 | tail -3
mkdir -p $SDK/build; cp /root/techo5/tools/aec/techo5-aec.cpp $SDK/build/
chroot $SDK /bin/sh -c 'cd /build && g++ -O2 -std=c++17 -o techo5-aec techo5-aec.cpp $(pkg-config --cflags --libs webrtc-audio-processing-1) && strip techo5-aec && ls -la techo5-aec' 2>&1 | tail -5
chroot $SDK /bin/sh -c 'apk info -v 2>/dev/null | grep -i webrtc; ldd /build/techo5-aec' 2>&1 | tail -12

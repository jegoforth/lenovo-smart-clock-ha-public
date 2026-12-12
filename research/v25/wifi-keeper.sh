# Wi-Fi band keeper for the Lenovo Smart Clock image: TECHO5's t5_wifi_prefer5, t5_wifi_unpin and
# t5_wifi_joined from TECHO5 tools/linux/techo5-lib.sh (the keeper the Echo Show images run each minute),
# with log() writing where this image's /init logs, and one change for the clock's MT7668 driver: it
# ignores the supplicant's bssid_hint and freq_hint and joins the strongest radio of the network by name,
# so a freq_list pin alone never leaves 2.4 GHz (the supplicant then times out on the radio it asked
# for). A move therefore also pins the chosen radio by BSSID, and every unpin clears it ("bssid any").
# Sourced by /init.
log() { echo "clock-wifi: $*" > /dev/kmsg 2>/dev/null; echo "$(cut -d' ' -f1 /proc/uptime) $*" >> /run/log.txt 2>/dev/null; }

t5_wifi_joined() { wpa_cli -p /run/wpa -i wlan0 status 2>/dev/null | grep -q '^wpa_state=COMPLETED'; }

# t5_wifi_unpin: take off the channel pin t5_wifi_prefer5 made, for the keeper once Prefer 5 GHz is off
# (echod, feature/wifiband): the supplicant looks on every band again. Taking it off the network in use
# does not drop the link.
t5_wifi_unpin() {
	pin=/run/techo5/prefer5-pin
	[ -s $pin ] || return 0
	wpa_cli -p /run/wpa -i wlan0 set_network "$(cut -d' ' -f1 $pin)" freq_list "" >/dev/null 2>&1
	wpa_cli -p /run/wpa -i wlan0 set_network "$(cut -d' ' -f1 $pin)" bssid any >/dev/null 2>&1
	rm -f $pin $pin.miss
}

# t5_wifi_prefer5: keep the link on the network's strongest worthwhile radio, 5 GHz first.
#
# The supplicant picks a radio at connect time and often takes 2.4 GHz, where the Bluetooth half of the
# same chip shares its antenna and spectrum: on the bench that was 1-4 MB/s against 3-12 MB/s on 5 GHz
# with earbuds connected (2026-09-16). It can also take a far 5 GHz radio: the bench once booted onto one
# at -70 dBm, took 70 s to get a lease and ran at 20-40 Mbit/s, next to a -34 dBm 2.4 GHz radio.
#
# Called by the keeper every minute. A 5 GHz radio at T5_5G_MIN dBm or better is strong: the link moves
# to the strongest one when it is on 2.4 GHz or on a weak 5 GHz radio, and from a strong one to another
# on another channel that is T5_STEP dB (8) stronger still. On a network with no strong 5 GHz radio, a
# 2.4 GHz link moves to the network's strongest 2.4 GHz radio on another channel when that is T5_STEP
# dB stronger. Only by channel: a stronger radio on the link's own channel is left to the supplicant. With no strong 5 GHz radio, a
# weak 5 GHz link moves to 2.4 GHz when that is T5_2G_GAIN dB stronger and at T5_2G_MIN or better. Until
# the link is on a strong 5 GHz radio it keeps scanning, every five minutes, so a 5 GHz radio that comes
# back (or was never listed: a connected supplicant stops scanning) is found. A move pins the running
# supplicant to the chosen channel, nothing is saved; if it does not associate there within 30 s it
# goes back to every band and leaves it for 30 minutes.
#
# A pin outlives the channel it was made for: a router on automatic channels moves its 5 GHz radio
# (radar on a DFS channel, a channel scan), and a supplicant pinned to the old channel never finds it
# again (#111). So once the link has been gone at two checks in a row, the pin comes off and the
# supplicant looks on every band again. A link on another channel than the pin's is one the pin no
# longer holds: a network joined or forgotten since reloads the supplicant without it.
t5_wifi_prefer5() {
	w="wpa_cli -p /run/wpa -i wlan0"
	pin=/run/techo5/prefer5-pin
	if [ -s $pin ]; then
		if t5_wifi_joined; then
			rm -f $pin.miss
			on=$(iw dev wlan0 link 2>/dev/null | sed -n 's/.*freq: \([0-9]*\).*/\1/p')
			# Cleared on its network as well, in case the supplicant went to another saved network
			# on its own, with no reload: the pinned one would keep only the old channel until a
			# reboot. Clearing it on the network in use does not drop the link.
			if [ -n "$on" ] && [ "${on%%.*}" != "$(cut -d' ' -f2 $pin)" ]; then
				$w set_network "$(cut -d' ' -f1 $pin)" freq_list "" >/dev/null 2>&1
				$w set_network "$(cut -d' ' -f1 $pin)" bssid any >/dev/null 2>&1
				rm -f $pin
			fi
		elif [ -e $pin.miss ]; then
			log "wifi: not associated while pinned to $(cut -d' ' -f2 $pin) MHz; back to every band"
			$w set_network "$(cut -d' ' -f1 $pin)" freq_list "" >/dev/null 2>&1
			$w set_network "$(cut -d' ' -f1 $pin)" bssid any >/dev/null 2>&1
			$w reassociate >/dev/null 2>&1
			rm -f $pin $pin.miss
			return 0
		else
			: > $pin.miss
		fi
	fi
	# Never while the sign-in hotspot runs (feature/portal: its leases are there only then): where the
	# hotspot shares the link's channel (the Spot, the Show 8 2nd gen), a move would take it down.
	[ -e /run/techo5/portal/leases ] && return 0
	link=$(iw dev wlan0 link 2>/dev/null)
	freq=$(echo "$link" | sed -n 's/.*freq: \([0-9]*\).*/\1/p'); freq=${freq%%.*}
	sig=$(echo "$link" | sed -n 's/.*signal: \(-*[0-9]*\).*/\1/p')
	[ -n "$freq" ] && [ -n "$sig" ] || return 0
	strong=${T5_5G_MIN:--65}
	step=${T5_STEP:-8}
	onstrong=0
	[ "$freq" -gt 4000 ] && [ "$sig" -ge "$strong" ] && onstrong=1
	now=$(cut -d. -f1 /proc/uptime)
	mkdir -p /run/techo5
	[ "$now" -ge "$(cat /run/techo5/prefer5-after 2>/dev/null || echo 0)" ] || return 0
	id=$($w list_networks 2>/dev/null | awk -F'\t' 'NR>1 && $4 ~ /CURRENT/ {print $1}')
	ssid=$($w status 2>/dev/null | sed -n 's/^ssid=//p')
	[ -n "$id" ] && [ -n "$ssid" ] || return 0

	# The strongest radio of this network on each band, as "signal freq".
	best5=$($w scan_results 2>/dev/null | awk -F'\t' -v s="$ssid" 'NR>1 && $5 == s && $2 > 4000 {print $3, $2}' | sort -n | tail -1)
	best2=$($w scan_results 2>/dev/null | awk -F'\t' -v s="$ssid" 'NR>1 && $5 == s && $2 < 4000 {print $3, $2}' | sort -n | tail -1)
	sig5=${best5%% *}; f5=${best5##* }
	sig2=${best2%% *}; f2=${best2##* }

	# Keep looking: the list ages out, and radios come and go. Not on a strong 5 GHz radio, where a scan
	# would cost the link for nothing most of the time; what the list still has is looked at all the same.
	if [ $onstrong = 0 ] && [ "$now" -ge "$(cat /run/techo5/prefer5-scan 2>/dev/null || echo 0)" ]; then
		$w scan >/dev/null 2>&1
		echo $((now + 300)) > /run/techo5/prefer5-scan
	fi

	target=
	if [ -n "$sig5" ] && [ "$sig5" -ge "$strong" ] && [ "$f5" != "$freq" ] &&
		{ [ $onstrong = 0 ] || [ $((sig5 - sig)) -ge "$step" ]; }; then
		target=$f5
		log "wifi: on $freq MHz at $sig dBm while '$ssid' has 5 GHz at $sig5 dBm; moving to $f5 MHz"
	elif [ $onstrong = 0 ] && [ "$freq" -gt 4000 ] && [ -n "$sig2" ] && [ "$sig2" -ge "${T5_2G_MIN:--60}" ] &&
		[ $((sig2 - sig)) -ge "${T5_2G_GAIN:-20}" ]; then
		target=$f2
		log "wifi: on a weak 5 GHz radio ($sig dBm) while '$ssid' has 2.4 GHz at $sig2 dBm; moving to $f2 MHz"
	elif [ "$freq" -lt 4000 ] && [ -n "$sig2" ] && [ "$f2" != "$freq" ] && [ $((sig2 - sig)) -ge "$step" ]; then
		# A network on 2.4 GHz alone (a hotel's or guest network often is): the strongest of its radios
		# there, when it is clearly stronger. The supplicant took one 8 dB weaker beside it, an outdoor
		# radio that heard the device at -86 dBm while the device heard it at -50 (2026-11-30).
		target=$f2
		log "wifi: on $freq MHz at $sig dBm while '$ssid' has $f2 MHz at $sig2 dBm; moving to $f2 MHz"
	fi
	[ -n "$target" ] || return 0

	$w set_network "$id" freq_list "$target" >/dev/null 2>&1
	# Clock: the strongest radio of this network on that channel, by BSSID (see the top of this file).
	bss=$($w scan_results 2>/dev/null | awk -F'\t' -v s="$ssid" -v f="$target" 'NR>1 && $5 == s && $2 == f {print $3, $1}' | sort -n | tail -1)
	[ -n "$bss" ] && $w set_network "$id" bssid "${bss##* }" >/dev/null 2>&1
	$w reassociate >/dev/null 2>&1
	n=0
	while [ $n -lt 30 ]; do
		sleep 2; n=$((n+2))
		f=$(iw dev wlan0 link 2>/dev/null | sed -n 's/.*freq: \([0-9]*\).*/\1/p')
		if [ "${f%%.*}" = "$target" ] && t5_wifi_joined; then
			log "wifi: on $target MHz"
			echo "$id $target" > $pin
			rm -f $pin.miss
			return 0
		fi
	done
	log "wifi: no association on $target MHz in 30 s; back to every band for 30 minutes"
	$w set_network "$id" freq_list "" >/dev/null 2>&1
	$w set_network "$id" bssid any >/dev/null 2>&1
	$w reassociate >/dev/null 2>&1
	rm -f $pin $pin.miss
	echo $((now + 1800)) > /run/techo5/prefer5-after
}

# 24. Speaker amp and mic ADC: set up by Lenovo's OEM app, not the kernel (2026-12-11)

## Why Linux was silent
v15/v16 played cleanly through the ASoC path (DL1 → I2S, no DPCM errors) but nothing came out of
the speaker, with or without GPIO 411 (pin EINT24) driven high.

The kernel never touches the amplifier. Lenovo's Android Things OEM app
(`/oem/app/com.google.android.things.sparrow.oem/app.apk`, class `...sparrow.oemcustom.Lenovo`)
does it from user space through Peripheral I/O:

| Part | Bus / address | What the app does |
|---|---|---|
| **TI TAS5805M** class-D amp | `I2C2`, 0x2c | `enableAmplifier`: start a looping silent MediaPlayer (I2S clocks running), write `AMPLIFIER_HIZ_STATE` (11 pairs), wait 500 ms, write `AMP_INIT` (1666 register/value pairs, book/page selects and DSP coefficients, ends in play state 0x03=0x03), stop the silence. `turnonAmplifier` switches between `AMPLIFIER_PLAY_STATE` (0x03=0x03) and `AMPLIFIER_DEEP_SLEEP_STATE` (0x03=0x00); `AMP_MUTE` exists too. |
| **TI TLV320** mic ADC | `I2C1`, 0x1b | `enableMicrophone`: reset pulse on `GPIO24` (Linux gpio 411: out-high, input, 20 ms, out-high), then `MIC_ADC_INIT` (46 pairs). |

So GPIO 411 is the **mic ADC reset/enable**, not the amp. The amp has no enable GPIO. Each table
entry is written as a plain 2-byte I2C write (`writeI2cCommands`). Neither chip has a kernel driver,
so neither appears in `/sys/bus/i2c/devices` (that's why the hardware survey found "no amp on I2C").

## Getting the tables
The tables are Lenovo's data, so they are not in this repo.
[research/v17/extract-oem-i2c-tables.py](../research/v17/extract-oem-i2c-tables.py) pulls them out
of your own clock's OEM app:
`adb pull /oem/app/com.google.android.things.sparrow.oem/app.apk`, unzip `classes.dex`,
`dexdump -d classes.dex`, keep the `...oemcustom/Lenovo;` class, then run the script on it.

## v17 (built, not yet tested)
[research/v17/init](../research/v17/init) applies the mixer, starts silence on hw:0,4, runs
[i2cseq](../research/v17/i2cseq.c) (a static 2-byte-write tool) with the HiZ and init tables on
`/dev/i2c-2` 0x2c, then does the mic ADC reset and init on `/dev/i2c-1` 0x1b, then plays the test notes.
Open question: that Android Things' `I2C1`/`I2C2` are Linux `/dev/i2c-1`/`-2` (bus 2 holds the
backlight at 0x36, so it is plausible).

Hashes: `system_a-v17-linuxtest.bin` sha256 `ba5ada1a9e6ea563e3e721928496d744cb8bf268b5ccb5c6e564460ff8c47f57`,
`vbmeta_a-v17.bin` `e6cd513038ba0acd2cc3c623d58310327d920cc73e22896484cdfe939221c747`.

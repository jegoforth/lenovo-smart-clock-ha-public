// als578: probe and read the Lenovo Smart Clock's LTR-578ALS ambient light sensor from user space.
// Usage: als578 probe            -> part id at 0x53 on /dev/i2c-0..2
//        als578 read BUS [N]     -> enable ALS (gain 18x, 18-bit... as Lenovo's app) and print N readings
package main

import (
	"fmt"
	"os"
	"strconv"
	"syscall"
	"time"
)

const i2cSlave = 0x0703
const addr = 0x53

func open(bus int) (*os.File, error) {
	f, err := os.OpenFile(fmt.Sprintf("/dev/i2c-%d", bus), os.O_RDWR, 0)
	if err != nil {
		return nil, err
	}
	if _, _, e := syscall.Syscall(syscall.SYS_IOCTL, f.Fd(), i2cSlave, addr); e != 0 {
		f.Close()
		return nil, e
	}
	return f, nil
}

func rd(f *os.File, reg byte) (byte, error) {
	if _, err := f.Write([]byte{reg}); err != nil {
		return 0, err
	}
	b := make([]byte, 1)
	_, err := f.Read(b)
	return b[0], err
}

func wr(f *os.File, reg, v byte) error {
	_, err := f.Write([]byte{reg, v})
	return err
}


func main() {
	if len(os.Args) < 2 {
		fmt.Println("usage: als578 probe | read BUS [N]")
		os.Exit(2)
	}
	switch os.Args[1] {
	case "probe":
		for bus := 0; bus <= 2; bus++ {
			f, err := open(bus)
			if err != nil {
				fmt.Printf("i2c-%d: open: %v\n", bus, err)
				continue
			}
			id, err := rd(f, 0x06)
			if err != nil {
				fmt.Printf("i2c-%d 0x53: no answer (%v)\n", bus, err)
			} else {
				fmt.Printf("i2c-%d 0x53: part id 0x%02x (LTR-578 is 0xb1)\n", bus, id)
			}
			f.Close()
		}
	case "read":
		bus, _ := strconv.Atoi(os.Args[2])
		n := 5
		if len(os.Args) > 3 {
			n, _ = strconv.Atoi(os.Args[3])
		}
		f, err := open(bus)
		if err != nil {
			fmt.Println(err)
			os.Exit(1)
		}
		defer f.Close()
		// As Lenovo's OEM app does: gain 18x (reg 5 = 4), measure rate reg 4 = 0x03?? see docs; ALS on (MAIN_CTRL bit 1).
		must(wr(f, 0x05, 0x04))
		must(wr(f, 0x04, 0x03)) // 20-bit, 500 ms, as Lenovo
		ctrl, _ := rd(f, 0x00)
		must(wr(f, 0x00, ctrl|0x02))
		for i := 0; i < n; i++ {
			time.Sleep(600 * time.Millisecond)
			st, _ := rd(f, 0x07)
			d0, _ := rd(f, 0x0d)
			d1, _ := rd(f, 0x0e)
			d2, _ := rd(f, 0x0f)
			raw := int(d0) | int(d1)<<8 | int(d2&0x0f)<<16
			lux := 0.0
			if raw > 3 {
				lux = float64(raw) / 3
			}
			fmt.Printf("status 0x%02x raw %d lux %.1f\n", st, raw, lux)
		}
	}
}

func must(err error) {
	if err != nil {
		fmt.Println(err)
		os.Exit(1)
	}
}

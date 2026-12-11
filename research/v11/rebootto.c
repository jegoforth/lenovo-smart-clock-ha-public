/* rebootto: reboot with a reason string, e.g. "rebootto bootloader" to land in fastboot. */
#include <unistd.h>
#include <sys/syscall.h>
#include <linux/reboot.h>
#include <stdio.h>
int main(int argc, char **argv) {
  sync();
  if (argc < 2) { fprintf(stderr, "usage: rebootto <reason>\n"); return 1; }
  return syscall(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART2, argv[1]);
}

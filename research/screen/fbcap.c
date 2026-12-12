// fbcap: ask mtkfb for what OVL composes (MTKFB_CAPTURE_FRAMEBUFFER) and print a few pixels per band.
#include <fcntl.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <unistd.h>
#define CAP _IOW('O', 3, unsigned long)
int main(void){
  int fd=open("/dev/fb0",O_RDWR); if(fd<0){perror("open");return 1;}
  uint8_t *b=calloc(480*800*4,1); unsigned long p=(unsigned long)b;
  if(ioctl(fd,CAP,&p)){perror("capture");return 1;}
  for(int y=50;y<800;y+=200){uint8_t*q=b+(y*480+240)*4; printf("y=%d %02x %02x %02x %02x\n",y,q[0],q[1],q[2],q[3]);}
  return 0;}

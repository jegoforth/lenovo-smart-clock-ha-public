#include <fcntl.h>
#include <stdio.h>
#include <linux/fb.h>
#include <sys/ioctl.h>
int main(void){int fd=open("/dev/fb0",O_RDWR);struct fb_fix_screeninfo f;struct fb_var_screeninfo v;ioctl(fd,FBIOGET_FSCREENINFO,&f);ioctl(fd,FBIOGET_VSCREENINFO,&v);
printf("id=%s smem_start=0x%lx len=%u mmio=0x%lx yoff=%u\n",f.id,f.smem_start,f.smem_len,f.mmio_start,v.yoffset);return 0;}

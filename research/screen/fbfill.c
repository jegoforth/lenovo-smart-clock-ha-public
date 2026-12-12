// fbfill: paint fb0 with color bands and pan so the MTK display takes the frame.
#include <fcntl.h>
#include <linux/fb.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>
int main(int argc,char**argv){
  int fd=open("/dev/fb0",O_RDWR); if(fd<0){perror("open");return 1;}
  struct fb_var_screeninfo v; struct fb_fix_screeninfo f;
  if(ioctl(fd,FBIOGET_VSCREENINFO,&v)||ioctl(fd,FBIOGET_FSCREENINFO,&f)){perror("ioctl");return 1;}
  printf("res %ux%u virt %ux%u bpp %u line %u off r%u g%u b%u a%u smem %u\n",v.xres,v.yres,v.xres_virtual,v.yres_virtual,v.bits_per_pixel,f.line_length,v.red.offset,v.green.offset,v.blue.offset,v.transp.offset,f.smem_len);
  unsigned char*p=mmap(0,f.smem_len,PROT_READ|PROT_WRITE,MAP_SHARED,fd,0); if(p==MAP_FAILED){perror("mmap");return 1;}
  unsigned cols[4][3]={{255,0,0},{0,255,0},{0,0,255},{255,255,255}};
  for(unsigned buf=0;buf*v.yres<v.yres_virtual;buf++)
   for(unsigned y=0;y<v.yres;y++) for(unsigned x=0;x<v.xres;x++){
    unsigned one[3]; unsigned *c=cols[(y*4)/v.yres]; if(argc>1){unsigned h=strtoul(argv[1],0,16); one[0]=h>>16&255; one[1]=h>>8&255; one[2]=h&255; c=one;} unsigned char*px=p+(buf*v.yres+y)*f.line_length+x*4;
    unsigned val=(c[0]<<v.red.offset)|(c[1]<<v.green.offset)|(c[2]<<v.blue.offset)|(0xffu<<v.transp.offset);
    memcpy(px,&val,4);}
  v.yoffset=0; v.activate=FB_ACTIVATE_NOW|FB_ACTIVATE_FORCE;
  if(ioctl(fd,FBIOPUT_VSCREENINFO,&v)) perror("put");
  if(ioctl(fd,FBIOPAN_DISPLAY,&v)) perror("pan");
  printf("painted\n"); return 0;}

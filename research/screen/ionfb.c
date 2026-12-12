// ionfb: allocate a display buffer from the MediaTek multimedia ION heap, get its IOMMU
// address for DISP_OVL0, paint test bands into it, and print the address. Stays alive
// (the buffer is freed on exit). 64-bit build (native ioctl structs).
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>
typedef int ion_user_handle_t;
struct ion_allocation_data { size_t len, align; unsigned heap_id_mask, flags; ion_user_handle_t handle; };
struct ion_fd_data { ion_user_handle_t handle; int fd; };
struct ion_custom_data { unsigned cmd; unsigned long arg; };
#define ION_IOC_ALLOC _IOWR('I', 0, struct ion_allocation_data)
#define ION_IOC_SHARE _IOWR('I', 4, struct ion_fd_data)
#define ION_IOC_CUSTOM _IOWR('I', 6, struct ion_custom_data)
struct mm_cfg { int mm_cmd; union { struct { union { ion_user_handle_t h; void *kh; }; int module_id; unsigned security, coherent, rs, re; } c; char pad[128]; }; };
struct sys_phys { int sys_cmd; union { struct { union { ion_user_handle_t h; void *kh; }; unsigned phy_addr; unsigned long len; } p; char pad[256]; }; };
int main(int argc, char **argv){
  int W=480,H=800; size_t sz=W*H*4;
  int ion=open("/dev/ion",O_RDWR); if(ion<0){perror("ion");return 1;}
  struct ion_allocation_data a={sz,0x1000,1u<<10,0,0};
  if(ioctl(ion,ION_IOC_ALLOC,&a)){perror("alloc");return 1;}
  struct mm_cfg m; memset(&m,0,sizeof m); m.mm_cmd=0; m.c.h=a.handle; m.c.module_id=0; m.c.coherent=1;
  struct ion_custom_data cd={1,(unsigned long)&m}; if(ioctl(ion,ION_IOC_CUSTOM,&cd)) perror("config");
  struct sys_phys s; memset(&s,0,sizeof s); s.sys_cmd=1; s.p.h=a.handle;
  cd.cmd=0; cd.arg=(unsigned long)&s; if(ioctl(ion,ION_IOC_CUSTOM,&cd)){perror("getphys");return 1;}
  struct ion_fd_data fdd={a.handle,-1}; if(ioctl(ion,ION_IOC_SHARE,&fdd)){perror("share");return 1;}
  uint8_t *p=mmap(0,sz,PROT_READ|PROT_WRITE,MAP_SHARED,fdd.fd,0); if(p==MAP_FAILED){perror("mmap");return 1;}
  unsigned cols[4][3]={{255,0,0},{0,255,0},{0,0,255},{255,255,255}};
  for(int y=0;y<H;y++){unsigned*c=cols[y*4/H]; for(int x=0;x<W;x++){uint8_t*q=p+(y*W+x)*4; q[0]=c[0];q[1]=c[1];q[2]=c[2];q[3]=255;}}
  msync(p,sz,MS_SYNC);
  printf("mva=0x%08x len=%lu fd=%d\n",s.p.phy_addr,s.p.len,fdd.fd); fflush(stdout);
  if(argc>1) pause();
  return 0;}

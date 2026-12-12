// dispmode: set the MediaTek primary display session mode (1 direct link, 2 decouple) through
// /dev/mtk_disp_mgr, and read it back. Struct as compat_disp_session_config in Lenovo's kernel.
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <sys/ioctl.h>
#include <unistd.h>
struct cfg { uint32_t type, device_id, mode, session_id, user, present_fence_idx, dc_type; int32_t need_merge, tigger_mode; };
#define SET_MODE _IOW('O', 209, struct cfg)
#define GET_MODE _IOW('O', 210, struct cfg)
int main(int argc, char **argv){
  int fd=open("/dev/mtk_disp_mgr",O_RDWR); if(fd<0){perror("open");return 1;}
  struct cfg c={0}; c.type=1; c.session_id=0x10000;
  if(ioctl(fd,GET_MODE,&c)) perror("get"); else printf("mode before: %u\n",c.mode);
  if(argc>1){ c.mode=atoi(argv[1]); c.session_id=0x10000; c.type=1; if(argc>2) c.user=atoi(argv[2]);
    if(ioctl(fd,SET_MODE,&c)) perror("set"); else printf("set mode %s\n",argv[1]);
    struct cfg d={0}; d.type=1; d.session_id=0x10000; if(!ioctl(fd,GET_MODE,&d)) printf("mode after: %u\n",d.mode);}
  return 0;}

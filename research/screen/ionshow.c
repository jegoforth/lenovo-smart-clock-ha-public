// ionshow: show a 480x800 RGBA picture on the Lenovo Smart Clock (MT8167, Lenovo 4.4 kernel)
// the way Android's HWC does: ION multimedia buffer -> DISP_IOCTL_SET_INPUT_BUFFER -> TRIGGER.
// ionshow [file.rgba]   (no file: colour bands). 64-bit build. Holds the buffer until killed.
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
struct sess { unsigned type, device_id, mode, session_id, user, present_fence_idx, dc_type; int need_merge, tigger_mode; };
struct in_cfg {
  void *src_base_addr, *src_phy_addr; unsigned buffer_source, security, src_fmt, src_alpha, dst_alpha, yuv_range;
  unsigned layer_rotation, layer_type, video_rotation; uint32_t next_buff_idx; int src_fence_fd; void *src_fence_struct;
  uint32_t src_color_key, frm_sequence; void *dirty_roi_addr; uint16_t dirty_roi_num;
  uint16_t src_pitch, src_offset_x, src_offset_y, src_width, src_height, tgt_offset_x, tgt_offset_y, tgt_width, tgt_height;
  uint8_t alpha_enable, alpha, sur_aen, src_use_color_key, layer_id, layer_enable, src_direct_link, isTdshp, identity, connected_type; int8_t ext_sel_layer; };
struct ccorr { _Bool is_dirty; int mode; int m[16]; };
struct sin { unsigned setter, session_id, config_layer_num; struct in_cfg config[12]; struct ccorr cc; };
#define SET_MODE _IOW('O', 209, struct sess)
#define TRIGGER _IOW('O', 203, struct sess)
#define SET_INPUT _IOW('O', 206, struct sin)
#define FMT_RGBA8888 ((6<<8)|4)
int main(int argc, char **argv){
  const int W=480,H=800; size_t sz=W*H*4;
  int ion=open("/dev/ion",O_RDWR), dm=open("/dev/mtk_disp_mgr",O_RDWR); if(ion<0||dm<0){perror("open");return 1;}
  struct ion_allocation_data a={sz,0x1000,1u<<10,0,0}; if(ioctl(ion,ION_IOC_ALLOC,&a)){perror("alloc");return 1;}
  struct mm_cfg m; memset(&m,0,sizeof m); m.c.h=a.handle; m.c.module_id=0; m.c.coherent=1;
  struct ion_custom_data cd={1,(unsigned long)&m}; if(ioctl(ion,ION_IOC_CUSTOM,&cd)) perror("config");
  struct sys_phys s; memset(&s,0,sizeof s); s.sys_cmd=1; s.p.h=a.handle; cd.cmd=0; cd.arg=(unsigned long)&s;
  if(ioctl(ion,ION_IOC_CUSTOM,&cd)){perror("getphys");return 1;}
  struct ion_fd_data f={a.handle,-1}; if(ioctl(ion,ION_IOC_SHARE,&f)){perror("share");return 1;}
  uint8_t *p=mmap(0,sz,PROT_READ|PROT_WRITE,MAP_SHARED,f.fd,0); if(p==MAP_FAILED){perror("mmap");return 1;}
  if(argc>1){FILE*in=fopen(argv[1],"rb"); if(!in||fread(p,1,sz,in)!=sz){fprintf(stderr,"short image\n");return 1;} fclose(in);}
  else{unsigned cols[4][3]={{255,0,0},{0,255,0},{0,0,255},{255,255,255}};
    for(int y=0;y<H;y++){unsigned*c=cols[y*4/H];for(int x=0;x<W;x++){uint8_t*q=p+(y*W+x)*4;q[0]=c[0];q[1]=c[1];q[2]=c[2];q[3]=255;}}}
  msync(p,sz,MS_SYNC);
  struct sess sc={1,0,1,0x10000,1,0,0,0,0}; if(ioctl(dm,SET_MODE,&sc)) perror("direct link");
  static struct sin in; memset(&in,0,sizeof in); in.setter=0; in.session_id=0x10000; in.config_layer_num=1;
  struct in_cfg *l=&in.config[0]; l->src_phy_addr=(void*)(uintptr_t)s.p.phy_addr; l->buffer_source=2; l->src_fmt=FMT_RGBA8888;
  l->src_fence_fd=-1; l->src_pitch=W; l->src_width=l->tgt_width=W; l->src_height=l->tgt_height=H; l->alpha=0xff; l->layer_id=0; l->layer_enable=1;
  if(ioctl(dm,SET_INPUT,&in)){perror("set input");return 1;}
  struct sess t={1,0,1,0x10000,0,0,0,0,0}; if(ioctl(dm,TRIGGER,&t)){perror("trigger");return 1;}
  printf("shown mva=0x%08x\n",s.p.phy_addr); fflush(stdout);
  pause(); return 0;}

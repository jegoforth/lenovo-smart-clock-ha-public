// dispreg: read/write MediaTek display registers by physical address through the PQ register
// ioctls on /dev/mtk_disp_mgr (DISP_IOCTL_READ_REG / WRITE_REG, magic 'x').
// dispreg r PA [count]   |   dispreg w PA VAL [MASK]
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
struct rw { unsigned reg, val, mask; };
#define WR _IOW('x', 1, struct rw)
#define RD _IOWR('x', 2, struct rw)
int main(int c, char **v){
  if(c<3){fprintf(stderr,"usage\n");return 2;}
  int fd=open("/dev/mtk_disp_mgr",O_RDWR); if(fd<0){perror("open");return 1;}
  unsigned pa=strtoul(v[2],0,0);
  if(v[1][0]=='r'){int n=c>3?atoi(v[3]):1; for(int i=0;i<n;i++){struct rw r={pa+4*i,0,0xffffffff}; if(ioctl(fd,RD,&r)){perror("read");return 1;} printf("0x%08x = 0x%08x\n",pa+4*i,r.val);} }
  else {struct rw w={pa,strtoul(v[3],0,0),c>4?strtoul(v[4],0,0):0xffffffff}; if(ioctl(fd,WR,&w)){perror("write");return 1;} struct rw r={pa,0,0xffffffff}; ioctl(fd,RD,&r); printf("0x%08x <- 0x%08x, now 0x%08x\n",pa,w.val,r.val);}
  return 0;}

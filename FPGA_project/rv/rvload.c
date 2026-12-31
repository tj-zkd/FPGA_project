/* ARM Linux GP0 loader. Invoke only on this build. No SD writes. */
#define _FILE_OFFSET_BITS 64
#include <stdint.h>
#include <stdio.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>
#include <string.h>
#include <stdlib.h>
typedef uint32_t U;
static U buf[8192],head[4];
static U crc(unsigned char *p,U n){
 U x=~0u;
 while(n--){x^=*p++;for(int k=0;k<8;k++)x=(x>>1)^((0u-(x&1))&0xedb88320u);}
 return ~x;
}
int main(int argc,char **argv){
 if(argc!=2){fprintf(stderr,"usage: rvload rules.rv | alternate.rv | status | legacy\n");return 1;}
 int status=!strcmp(argv[1],"status"),legacy=!strcmp(argv[1],"legacy");
 if(!status&&!legacy){
   FILE *f=fopen(argv[1],"rb");
   if(!f){perror("image");return 2;}
   if(fread(head,4,4,f)!=4 || head[0]!=0x31305652 || head[1]!=1 || head[2]<4 ||
      head[2]>sizeof buf || (head[2]&3) || fread(buf,1,head[2],f)!=head[2] ||
      fgetc(f)!=EOF || crc((unsigned char*)buf,head[2])!=head[3]){
      fprintf(stderr,"invalid RV01 image\n");return 3;
   }
   fclose(f);
 }
 int fd=open("/dev/mem",O_RDWR|O_SYNC);
 if(fd<0){perror("open");return 4;}
 volatile U *r=mmap(NULL,65536,PROT_READ|PROT_WRITE,MAP_SHARED,fd,0x42000000);
 if(r==MAP_FAILED){perror("mmap");return 5;}
 volatile U *c=r+0xf000/4;
 if((c[0]>>16)!=0x5256){fprintf(stderr,"wrong hardware\n");return 6;}
 if(legacy)c[0]=0x52560002;
 else if(!status){
   c[0]=0x52560001;__sync_synchronize();
   if(!(c[0]&1))return 7;
   for(int i=0;i<8192;i++)r[i]=buf[i];
   __sync_synchronize();
   for(int i=0;i<8192;i++)if(r[i]!=buf[i]){
     fprintf(stderr,"readback failed, CPU held, legacy active\n");return 8;
   }
   c[0]=0x52560000;__sync_synchronize();
   for(int i=0;i<100 && !((c[0]&8)&&c[3]);i++)usleep(1000);
   if(!(c[0]&8)||!c[3]){c[0]=0x52560002;fprintf(stderr,"timeout, legacy selected\n");return 9;}
 }
 printf("status=%08x snapshot=%08x cmd=%08x commits=%u fallback=%u bursts=%u\n",c[0],c[1],c[2],c[3],c[4],c[5]);
 return 0;
}

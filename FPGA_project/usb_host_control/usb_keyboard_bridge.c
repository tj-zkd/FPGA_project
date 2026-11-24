/* Linux USB evdev -> Zynq GPIO EMIO. Runs independently of the PC. */
#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <fcntl.h>
#include <glob.h>
#include <linux/gpio.h>
#include <linux/input.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>
#include "keyboard_map.h"
_Static_assert(GK_W==KEY_W && GK_S==KEY_S && GK_A==KEY_A && GK_D==KEY_D &&
 GK_UP==KEY_UP && GK_DOWN==KEY_DOWN && GK_LEFT==KEY_LEFT && GK_RIGHT==KEY_RIGHT &&
 GK_ENTER==KEY_ENTER && GK_KPENTER==KEY_KPENTER && GK_P==KEY_P && GK_LSHIFT==KEY_LEFTSHIFT && GK_RSHIFT==KEY_RIGHTSHIFT,"evdev key mapping");
static volatile sig_atomic_t running=1;
static void stop(int sig){(void)sig;running=0;}
static int open_gpio(void){
 char path[64];
 for(unsigned n=0;n<32;n++){
  snprintf(path,sizeof path,"/dev/gpiochip%u",n);
  int fd=open(path,O_RDONLY|O_CLOEXEC);if(fd<0)continue;
  struct gpiochip_info info;
  if(ioctl(fd,GPIO_GET_CHIPINFO_IOCTL,&info)<0){close(fd);continue;}
  if(info.lines<61 || (!strstr(info.label,"zynq")&&!strstr(info.label,"e000a000"))){close(fd);continue;}
  struct gpiohandle_request req={0};
  req.flags=GPIOHANDLE_REQUEST_OUTPUT;req.lines=7;
  strcpy(req.consumer_label,"touhou-usb-keyboard");
  for(unsigned i=0;i<7;i++)req.lineoffsets[i]=54+i;
  int ok=ioctl(fd,GPIO_GET_LINEHANDLE_IOCTL,&req);close(fd);
  if(ok<0){perror("request PS EMIO GPIO lines");return -1;}
  printf("Using %s (%s), EMIO0..6\n",path,info.label);return req.fd;
 }
 fprintf(stderr,"Zynq GPIO character device not found.\n");return -1;
}
static int open_keyboard(void){
 glob_t paths={0};int result=-1;
 if(glob("/dev/input/event*",0,NULL,&paths)!=0){globfree(&paths);return -1;}
 for(size_t i=0;i<paths.gl_pathc;i++){
  int fd=open(paths.gl_pathv[i],O_RDONLY|O_NONBLOCK|O_CLOEXEC);if(fd<0)continue;
  struct input_id id={0};uint32_t caps[GK_WORDS]={0};
  if(ioctl(fd,EVIOCGID,&id)<0 || id.bustype!=BUS_USB ||
     ioctl(fd,EVIOCGBIT(EV_KEY,sizeof caps),caps)<0 ||
     !held(caps,KEY_ENTER) || !(held(caps,KEY_W)||held(caps,KEY_UP))){close(fd);continue;}
  char name[256]={0};(void)ioctl(fd,EVIOCGNAME(sizeof name),name);
  printf("USB keyboard: %s [%s]\n",paths.gl_pathv[i],name);
  if(ioctl(fd,EVIOCGRAB,1)<0)perror("exclusive keyboard grab (continuing)");
  result=fd;break;
 }
 globfree(&paths);return result;
}
static int publish(int fd,unsigned mask,unsigned *heartbeat){
 struct gpiohandle_data d={0};*heartbeat^=1;
 for(unsigned i=0;i<5;i++)d.values[i]=(mask>>i)&1;
 d.values[5]=*heartbeat;
 d.values[6]=(mask>>5)&1;
 return ioctl(fd,GPIOHANDLE_SET_LINE_VALUES_IOCTL,&d);
}
int main(void){
 setvbuf(stdout,NULL,_IOLBF,0);
 signal(SIGINT,stop);signal(SIGTERM,stop);
 int gpio=open_gpio();if(gpio<0)return 1;
 int keyboard=-1;unsigned heartbeat=0,tick=0,previous=~0u;
 struct timespec deadline;clock_gettime(CLOCK_MONOTONIC,&deadline);
 puts("Touhou USB keyboard: WASD/arrows move; Shift focuses; Enter/P starts, pauses or restarts.");
 puts("Waiting for a USB keyboard on J3 HOST (J5/J6 fitted)...");
 while(running){
  if(keyboard<0 && tick%25==0)keyboard=open_keyboard();
  uint32_t bits[GK_WORDS]={0};unsigned mask=0;
  if(keyboard>=0){
   /* Snapshot authoritative state, so SYN_DROPPED/repeats cannot stick keys. */
   if(ioctl(keyboard,EVIOCGKEY(sizeof bits),bits)<0){
    puts("Keyboard disconnected; releasing keys.");close(keyboard);keyboard=-1;
   }else{
    mask=game_mask(bits);
    struct input_event events[64];
    /* Drain a bounded batch; state above remains the source of truth. */
    (void)read(keyboard,events,sizeof events);
   }
  }
  if(mask!=previous){printf("keys=0x%02x\n",mask);previous=mask;}
  if(publish(gpio,mask,&heartbeat)<0){perror("GPIO publish");running=0;break;}
  deadline.tv_nsec+=20000000L;
  if(deadline.tv_nsec>=1000000000L){deadline.tv_sec++;deadline.tv_nsec-=1000000000L;}
  int rc;
  do{rc=clock_nanosleep(CLOCK_MONOTONIC,TIMER_ABSTIME,&deadline,NULL);}while(rc==EINTR&&running);
  if(rc && rc!=EINTR){fprintf(stderr,"clock_nanosleep: %s\n",strerror(rc));running=0;}
  /* Recover scheduling deadlines after suspension instead of flooding heartbeats. */
  struct timespec now;clock_gettime(CLOCK_MONOTONIC,&now);
  if(now.tv_sec>deadline.tv_sec+1)deadline=now;
  tick++;
 }
 (void)publish(gpio,0,&heartbeat);
 if(keyboard>=0){(void)ioctl(keyboard,EVIOCGRAB,0);close(keyboard);}
 close(gpio);return 0;
}

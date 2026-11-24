#include "Rng.hpp"
#include "AnmVisualState.hpp"
#include <cmath>
#include <cstdio>
using namespace th15;
int main(){const float pi=3.1415927410125732421875f,half=1.57079637050628662109375f;for(int i=0;i<8;i++){int xarr[]={224,120,330,224,224,224,170,280};int yarr[]={144,144,144,140,148,144,144,144};int parr[]={224,224,224,224,224,400,150,300};Rng r;r.seed=0x1234+i*7919;float x=xarr[i]-224,y=yarr[i]-16,px=parr[i]-224,angle;if(-70>x)angle=r.signed_unit()*pi/3;else if(x>70)angle=normalize_angle(r.signed_unit()*pi/3+pi);else{angle=r.signed_unit()*pi*.25f;auto w=r.next16();if(px>x?w%3==0:w%3!=0)angle+=pi;}if(126>y)angle=fabs(angle);else if(y>130)angle=-fabs(angle);if(fabs(angle+half)<.05f)angle=angle< -half?-1.6207963228225708f:-1.5207964181900024f;else if(fabs(angle-half)<.05f)angle=angle<half?1.5207964181900024f:1.6207963228225708f;printf("%d %u %.9f\n",i,r.seed,angle);}}

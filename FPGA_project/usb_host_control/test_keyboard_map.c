#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "keyboard_map.h"
static void set(uint32_t *b,unsigned key){b[key/32]|=1u<<(key%32);}
int main(void){uint32_t b[GK_WORDS]={0};
for(unsigned m=0;m<64;m++){
 memset(b,0,sizeof b);
 const unsigned k[]={GK_W,GK_S,GK_A,GK_D,GK_ENTER,GK_LSHIFT};
 for(unsigned i=0;i<6;i++)if(m&(1u<<i))set(b,k[i]);
 unsigned expected=m;if((m&3)==3)expected&=~3u;if((m&12)==12)expected&=~12u;
 assert(game_mask(b)==expected);
}
memset(b,0,sizeof b);set(b,GK_UP);set(b,GK_RIGHT);set(b,GK_P);assert(game_mask(b)==25);
set(b,GK_DOWN);assert(game_mask(b)==24);
memset(b,0,sizeof b);set(b,GK_KPENTER);assert(game_mask(b)==16);
memset(b,0,sizeof b);set(b,GK_RSHIFT);assert(game_mask(b)==32);
memset(b,0,sizeof b);assert(game_mask(b)==0);
puts("PASS: all held-key combinations, opposite cancellation, arrows, P, keypad Enter, release");}

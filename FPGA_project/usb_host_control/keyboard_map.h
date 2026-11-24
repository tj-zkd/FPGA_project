#ifndef KEYBOARD_MAP_H
#define KEYBOARD_MAP_H
#include <stdint.h>
/* Linux evdev key codes; assertions in bridge validate against target UAPI. */
enum { GK_W=17,GK_S=31,GK_A=30,GK_D=32,GK_UP=103,GK_DOWN=108,
 GK_LEFT=105,GK_RIGHT=106,GK_ENTER=28,GK_KPENTER=96,GK_P=25,GK_LSHIFT=42,GK_RSHIFT=54 };
#define WORD_BITS 32u
#define GK_WORDS 24u
static inline int held(const uint32_t *b,unsigned k){return (b[k/WORD_BITS]>>(k%WORD_BITS))&1;}
static inline uint8_t game_mask(const uint32_t *b){
 unsigned up=held(b,GK_W)||held(b,GK_UP),down=held(b,GK_S)||held(b,GK_DOWN);
 unsigned left=held(b,GK_A)||held(b,GK_LEFT),right=held(b,GK_D)||held(b,GK_RIGHT);
 unsigned start=held(b,GK_ENTER)||held(b,GK_KPENTER)||held(b,GK_P);
 unsigned slow=held(b,GK_LSHIFT)||held(b,GK_RSHIFT);
 return (up&&!down)|((down&&!up)<<1)|((left&&!right)<<2)|((right&&!left)<<3)|(start<<4)|(slow<<5);
}
#endif

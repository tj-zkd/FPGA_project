#ifndef PARSER_H
#define PARSER_H
#include <stdint.h>
typedef struct { uint8_t state, mask; } Parser;
static inline int parse_byte(Parser *p, uint8_t b, uint8_t *mask) {
 if(b==0xA5){p->state=1;return 0;}
 if(p->state==1){if(b<=63){p->mask=b;p->state=2;}else p->state=0;return 0;}
 if(p->state==2){p->state=0;if((uint8_t)(p->mask^b)==255){*mask=p->mask;return 1;}}
 return 0;
}
#endif

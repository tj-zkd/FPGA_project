#include <assert.h>
#include <stdio.h>
#include "parser.h"
int main(void){Parser p={0,0};uint8_t m=0;
for(unsigned x=0;x<64;x++){assert(!parse_byte(&p,0xa5,&m));assert(!parse_byte(&p,x,&m));assert(parse_byte(&p,x^255,&m));assert(m==x);}
assert(!parse_byte(&p,0xa5,&m));assert(!parse_byte(&p,2,&m));assert(!parse_byte(&p,0,&m));
assert(!parse_byte(&p,0xa5,&m));assert(!parse_byte(&p,0xa5,&m));assert(!parse_byte(&p,16,&m));assert(parse_byte(&p,239,&m)&&m==16);
assert(!parse_byte(&p,0xa5,&m));assert(!parse_byte(&p,64,&m));assert(!parse_byte(&p,191,&m));
puts("PASS: all masks, checksum rejection, header resync, invalid mask rejection");}

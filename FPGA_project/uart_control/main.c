/* Zynq-7000 UART1 (MIO48/49) -> GPIO EMIO[6:0]. No OS, DDR or BSP. */
#include <stdint.h>
#include "parser.h"
#define REG(a) (*(volatile uint32_t *)(a))
#define UART 0xE0001000u
#define GPIO 0xE000A000u
#define SLCR 0xF8000000u
/* Must match the actual UART reference clock exported by the hardware. */
#include "uart_clock.h"
static void uart_init(void) {
 unsigned best=0xffffffffu,gen=1,div=4;
 for(unsigned d=4;d<256;d++) {
  unsigned g=(UART_CLOCK_HZ+115200u*(d+1)/2)/(115200u*(d+1));
  if(!g || g>65535) continue;
  unsigned baud=UART_CLOCK_HZ/(g*(d+1));
  unsigned err=baud>115200?baud-115200:115200-baud;
  if(err<best){best=err;gen=g;div=d;}
 }
 REG(UART+0x00)=0x28; /* disable TX/RX */
 REG(UART+0x0c)=0x1fff; /* disable interrupts */
 REG(UART+0x04)=0x20; /* 8 data bits, no parity, one stop */
 REG(UART+0x18)=gen;REG(UART+0x34)=div;
 REG(UART+0x00)=3; /* reset FIFOs */
 while(REG(UART)&3){}
 REG(UART+0x14)=0x1fff;
 REG(UART+0x00)=0x14; /* enable TX/RX */
}
static void text(const char *s){while(*s){while(REG(UART+0x2c)&0x10){} REG(UART+0x30)=(unsigned char)*s++;}}
int main(void) {
 Parser parser={0,0};uint8_t mask=0;uint32_t toggle=0;
 /* GPIO bank 2 corresponds to EMIO[31:0]. */
 REG(GPIO+0x48)=0;REG(GPIO+0x284)=0x7f;REG(GPIO+0x288)=0x7f;
 uart_init();text("AX7020 UART keyboard ready: 115200 8N1\r\n");
 for(;;) {
  /* On UART framing/parity/overrun errors, discard partial packets. */
  uint32_t errors=REG(UART+0x14)&0xe0;
  if(errors){REG(UART+0x14)=errors;parser.state=0;}
  if(!(REG(UART+0x2c)&2)) {
   uint8_t b=(uint8_t)REG(UART+0x30);
   if(parse_byte(&parser,b,&mask)) {
    toggle^=0x20;REG(GPIO+0x48)=toggle|(mask&0x1f)|((mask&0x20)<<1);
    __asm__ volatile("dsb sy" ::: "memory");
   }
  }
 }
}

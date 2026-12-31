typedef unsigned int u32;
#define IO ((volatile u32 *)0x10000)
#ifndef SECOND
#define SECOND 29
#endif
// Firmware owns scheduling. Geometry and normalization remain in hardware.
__attribute__((section(".start"),naked)) void _start(void) {
    __asm__ volatile("lui sp, 12\ncall run\n1: j 1b");
}
void run(void) {
    u32 last = ~0u;
    for (;;) {
        u32 s=IO[0];
        if(s==last) continue;
        last=s;
        u32 t=s&511, left=s&512, right=s&1024;
        u32 n=0;
        if ((left && t==20) || (right && t==50)) n=20;
        else if (left ? (t==23 || t==SECOND) : (right && (t==53 || t==SECOND+30))) n=5;
        IO[1]=(s<<8)|n;
        IO[2]=SECOND;
    }
}

.syntax unified
.cpu cortex-a9
.arm
.global _start
.section .text.start,"ax"
_start:
 cpsid if
 cps #0x13
 /* Cold-reset JTAG boot: turn off translation/caches before zImage entry. */
 dsb sy
 mrc p15,0,r0,c1,c0,0
 bic r0,r0,#1
 bic r0,r0,#4
 bic r0,r0,#0x1000
 mcr p15,0,r0,c1,c0,0
 isb
 mov r0,#0
 mcr p15,0,r0,c7,c5,0
 mcr p15,0,r0,c8,c7,0
 dsb sy
 isb
 /* Running from DDR now. Move low OCM high before Linux decompression. */
 ldr r4,=0xf8000000
 ldr r5,=0xdf0d
 str r5,[r4,#8]
 ldr r5,[r4,#0x910]
 orr r5,r5,#15
 str r5,[r4,#0x910]
 ldr r5,=0x767b
 str r5,[r4,#4]
 ldr r4,=0xf8f00040
 mov r0,#0
 str r0,[r4]
 dsb sy
 isb
 mvn r1,#0
 ldr r2,=0x08000000
 ldr r3,=0x04000000
 bx r3

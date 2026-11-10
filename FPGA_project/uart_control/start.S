.syntax unified
.cpu cortex-a9
.arm
.global _start
.section .text.start,"ax"
_start:
 cpsid if
 cps #0x13
 /* The JTAG launcher cold-resets the processor before reaching this code. */
 mrc p15,0,r0,c1,c0,0
 bic r0,r0,#1
 bic r0,r0,#4
 bic r0,r0,#0x1000
 mcr p15,0,r0,c1,c0,0
 isb
 ldr sp, =0x0002fff0
 ldr r0, =__bss_start
 ldr r1, =__bss_end
 mov r2, #0
1: cmp r0,r1
 strlo r2,[r0],#4
 blo 1b
 bl main
2: b 2b

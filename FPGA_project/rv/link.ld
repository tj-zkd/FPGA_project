ENTRY(_start)
SECTIONS {
 . = 0;
 .text : { *(.start) *(.text*) }
 .rodata : { *(.rodata*) }
 . = 0x8000;
 .data : { *(.data*) *(.sdata*) }
 .bss : { *(.bss*) *(.sbss*) }
}

ENTRY(_start)
MEMORY { OCM (rwx) : ORIGIN = 0x00010000, LENGTH = 0x00010000 }
SECTIONS {
 .text : { KEEP(*(.text.start)) *(.text*) *(.rodata*) } > OCM
 .data : { *(.data*) } > OCM
 .bss (NOLOAD) : { . = ALIGN(4); __bss_start = .; *(.bss*) *(COMMON) . = ALIGN(4); __bss_end = .; } > OCM
 /DISCARD/ : { *(.comment*) *(.ARM.exidx*) *(.ARM.extab*) }
}

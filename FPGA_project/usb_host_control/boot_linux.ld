ENTRY(_start)
SECTIONS { . = 0x01000000; .text : { KEEP(*(.text.start)) *(.text*) } }

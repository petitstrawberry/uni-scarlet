OUTPUT_ARCH("riscv")
OUTPUT_FORMAT(elf64-littleriscv)
EXTERN(_sbi_start)

/* The kernel's virtual address, and where QEMU loads the image: clear of
 * OpenSBI at the start of RAM. The kernel's Linux boot entry starts there,
 * moves the image to a 2 MiB boundary if it is not at one, and maps it at the
 * virtual address. */
KERNEL_VIRTUAL_BASE = 0xffffffff80000000;
KERNEL_PHYSICAL_BASE = 0x84000000;
KERNEL_OFFSET = KERNEL_VIRTUAL_BASE - KERNEL_PHYSICAL_BASE;
__SBI_PHYSICAL_ENTRY = _sbi_start - KERNEL_OFFSET;
ENTRY(__SBI_PHYSICAL_ENTRY)

PHDRS {
  text PT_LOAD FLAGS(5);
  trampoline PT_LOAD FLAGS(7);
  rodata PT_LOAD FLAGS(4);
  data PT_LOAD FLAGS(6);
    tls PT_TLS FLAGS(4);
}

SECTIONS {
    /* Sections must not name a MEMORY region: region cursors ignore the page
     * alignment assigned to `.`. */
    . = KERNEL_VIRTUAL_BASE;
    __KERNEL_SPACE_START = .;

    PROVIDE(__SCARLET_KSYMS_START = 0);
    PROVIDE(__SCARLET_KSYMS_END = 0);

    .init : AT(ADDR(.init) - KERNEL_OFFSET) { KEEP(*(.init.sbi_entry)) KEEP(*(.init .init.*)) } :text

    .text : AT(ADDR(.text) - KERNEL_OFFSET) { *(.text .text.*) } :text

    . = ALIGN(0x1000);
    .trampoline : AT(ADDR(.trampoline) - KERNEL_OFFSET) {
      __TRAMPOLINE_START = .;
      KEEP(*(.trampoline .trampoline.*))
      . = ALIGN(0x1000);
      __TRAMPOLINE_END = .;
    } :trampoline

    . = ALIGN(0x1000);
    .rodata : AT(ADDR(.rodata) - KERNEL_OFFSET) { *(.rodata .rodata.*) *(.srodata .srodata.*) } :rodata

    . = ALIGN(8);
    .initcall : AT(ADDR(.initcall) - KERNEL_OFFSET) {
      __INITCALL_START = .;
      __INITCALL_EARLY_START = .;
      KEEP(*(.initcall.early))
      __INITCALL_EARLY_END = .;
      __INITCALL_DRIVER_START = .;
      KEEP(*(.initcall.driver))
      __INITCALL_DRIVER_END = .;
      __INITCALL_LATE_START = .;
      KEEP(*(.initcall.late))
      __INITCALL_END = .;
    } :rodata

    .scarlet_ksyms : AT(ADDR(.scarlet_ksyms) - KERNEL_OFFSET) {
      __SCARLET_KSYMS_START = .;
      KEEP(*(.scarlet_ksyms))
      __SCARLET_KSYMS_END = .;
    } :rodata

    .lsm_symbols : AT(ADDR(.lsm_symbols) - KERNEL_OFFSET) { KEEP(*(.lsm_symbols)) } :rodata

    . = ALIGN(0x1000);
    /* musl copies this template to the application's thread-local block.
     * TLS_ALIGN in start.c must match the alignment. */
    .tdata : AT(ADDR(.tdata) - KERNEL_OFFSET) ALIGN(16) {
        __TLS_START = .;
        *(.tdata .tdata.*)
        __TLS_DATA_END = .;
    } :data :tls
    .tbss : AT(ADDR(.tbss) - KERNEL_OFFSET) {
        *(.tbss .tbss.*)
        __TLS_END = .;
    } :data :tls
    ASSERT(ALIGNOF(.tdata) == 16 && ALIGNOF(.tbss) <= 16, "TLS needs more than 16-byte alignment")
    .init_array : AT(ADDR(.init_array) - KERNEL_OFFSET) {
        __init_array_start = .;
        KEEP(*(SORT_BY_INIT_PRIORITY(.init_array.*) .init_array))
        __init_array_end = .;
    } :data
    .fini_array : AT(ADDR(.fini_array) - KERNEL_OFFSET) {
        __fini_array_start = .;
        KEEP(*(SORT_BY_INIT_PRIORITY(.fini_array.*) .fini_array))
        __fini_array_end = .;
    } :data
    /* musl reaches its weak symbols through the GOT, which must lie inside
     * the kernel image range. */
    .got : AT(ADDR(.got) - KERNEL_OFFSET) { *(.got .got.plt) } :data
    .data : AT(ADDR(.data) - KERNEL_OFFSET) { *(.data .data.*) *(.sdata .sdata.*) } :data

    .bss (NOLOAD) : AT(ADDR(.bss) - KERNEL_OFFSET) {
      __BSS_START = .;
      *(.bss .bss.* .sbss .sbss.* COMMON)
      . = ALIGN(0x1000);
      __BSS_END = .;
    } :data

    .fdt_reserved (NOLOAD) : AT(ADDR(.fdt_reserved) - KERNEL_OFFSET) {
      . = ALIGN(0x1000);
      __FDT_RESERVED_START = .;
      . += 256K;
      __FDT_RESERVED_END = .;
    } :data

    /* The stack of the program's initial thread. The kernel's handlers run on
     * it too, so it is no smaller than a task's kernel stack (64 KiB). */
    .application_stack (NOLOAD) : AT(ADDR(.application_stack) - KERNEL_OFFSET) {
      . = ALIGN(0x1000);
      __APPLICATION_STACK_START = .;
      . += DEFINED(APPLICATION_STACK_SIZE) ? APPLICATION_STACK_SIZE : 1M;
      __APPLICATION_STACK_END = .;
    } :data
    /* Page tables the entry uses before it clears .bss. */
    .boot_stub_tables (NOLOAD) : AT(ADDR(.boot_stub_tables) - KERNEL_OFFSET) ALIGN(0x1000) { *(.boot_stub_tables) } :data
    __KERNEL_SPACE_END = .;
    /* Keeps the loader from using the memory the image may move into. */
    .move_room (NOLOAD) : AT(ADDR(.move_room) - KERNEL_OFFSET) { . += 2M; } :data

    ASSERT(__IMAGE_MOVE_END <= __KERNEL_SPACE_START + 0x1000, "The code that moves the image must be in its first page")

    /DISCARD/ : {
      *(.eh_frame*)
      *(.note .note.*)
      *(.interp)
    }
}

OUTPUT_ARCH("aarch64")
ENTRY(_head)

PHDRS {
    text PT_LOAD FLAGS(5);
    trampoline PT_LOAD FLAGS(7);
    rodata PT_LOAD FLAGS(4);
    data PT_LOAD FLAGS(6);
    tls PT_TLS FLAGS(4);
}

SECTIONS {
    /*
     * The kernel's virtual address. QEMU virt loads the Image at 0x40200000,
     * the RAM base plus the header's text_offset; the kernel's Linux boot entry
     * moves it to a 2 MiB boundary if it is not at one, and maps it here. The
     * Image header must be the first bytes of the file.
     */
    . = 0xffffffff80000000;
    __KERNEL_SPACE_START = .;
    .head : {
        KEEP(*(.head.text.header))
        *(.head.text.entry .head.text.entry.*)
    } :text
    .init : { *(.init .init.*) } :text
    .text : { *(.text .text.*) } :text
    . = ALIGN(0x1000);
    .trampoline : {
        __TRAMPOLINE_START = .;
        *(.trampoline .trampoline.*)
        . = ALIGN(0x1000);
        __TRAMPOLINE_END = .;
    } :trampoline
    . = ALIGN(0x1000);
    .rodata : { *(.rodata .rodata.*) } :rodata
    . = ALIGN(8);
    .initcall : {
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
    .scarlet_ksyms : {
        __SCARLET_KSYMS_START = .;
        KEEP(*(.scarlet_ksyms))
        __SCARLET_KSYMS_END = .;
    } :rodata
    .lsm_symbols : { KEEP(*(.lsm_symbols)) } :rodata
    . = ALIGN(0x1000);
    /* musl copies this template to the application's thread-local block.
     * TLS_ALIGN in start.c must match the alignment. */
    .tdata : ALIGN(16) {
        __TLS_START = .;
        *(.tdata .tdata.*)
        __TLS_DATA_END = .;
    } :data :tls
    .tbss : {
        *(.tbss .tbss.*)
        __TLS_END = .;
    } :data :tls
    ASSERT(ALIGNOF(.tdata) == 16 && ALIGNOF(.tbss) <= 16, "TLS needs more than 16-byte alignment")
    .init_array : {
        __init_array_start = .;
        KEEP(*(SORT_BY_INIT_PRIORITY(.init_array.*) .init_array))
        __init_array_end = .;
    } :data
    .fini_array : {
        __fini_array_start = .;
        KEEP(*(SORT_BY_INIT_PRIORITY(.fini_array.*) .fini_array))
        __fini_array_end = .;
    } :data
    /* musl reaches its weak symbols through the GOT, which must lie inside
     * the kernel image range. */
    .got : { *(.got .got.plt) } :data
    .data : { *(.data .data.*) } :data
    .bss (NOLOAD) : {
        __BSS_START = .;
        *(.bss .bss.* COMMON)
        . = ALIGN(0x1000);
        __BSS_END = .;
    } :data
    /* The Linux boot entry copies the FDT here; QEMU's is over 256 KiB. */
    .fdt_reserved (NOLOAD) : {
        __FDT_RESERVED_START = .;
        . += 2M;
        __FDT_RESERVED_END = .;
    } :data
    /* The stack of the program's initial thread. The kernel's handlers run on
     * it too, so it is no smaller than a task's kernel stack (64 KiB). */
    .application_stack (NOLOAD) : {
        . = ALIGN(0x1000);
        __APPLICATION_STACK_START = .;
        . += DEFINED(APPLICATION_STACK_SIZE) ? APPLICATION_STACK_SIZE : 1M;
        __APPLICATION_STACK_END = .;
    } :data
    /* Page tables the entry uses before it clears .bss. */
    .boot_stub_tables (NOLOAD) : ALIGN(0x1000) { *(.boot_stub_tables) } :data
    __KERNEL_SPACE_END = .;
    __KERNEL_IMAGE_SIZE = __KERNEL_SPACE_END - __KERNEL_SPACE_START;
    ASSERT(_head == __KERNEL_SPACE_START, "Image header must be first")
    ASSERT(__IMAGE_MOVE_END <= __KERNEL_SPACE_START + 0x1000, "The code that moves the image must be in its first page")
    /* QEMU loads the FDT (and an initramfs) from 0x48000000 for a 1 GiB guest. */
    ASSERT(__KERNEL_IMAGE_SIZE + 0x200000 <= 0x48000000 - 0x40200000, "Kernel overlaps the QEMU FDT placement")
    /DISCARD/ : {
        *(.eh_frame*)
        *(.note .note.*)
        *(.interp)
    }
}

//! Builds musl and this project's C application, and links both with the
//! kernel. The logic is the shared driver in `shim/build-driver.rs`; this
//! file only declares what this project is. The program sources are the
//! AArch64 hello project's, shared through the `@` prefix.
//!
//! HELLO_CHECKS replaces hello.c with the checks of the libc API and of
//! the kernel's entries; HELLO_THREADS, HELLO_FILES and HELLO_SOCKETS add
//! checks to those. They are separate because each needs a kernel
//! component.

fn config() -> Config {
    Config {
        arch: "riscv64",
        target: "riscv64-unknown-none-elf",
        musl: true,
        recipes: &[],
        sources: &[
            ("start", "shim/musl/start.c", &[]),
            (
                "hello",
                "@../../aarch64-qemu-virt-unikernel-hello/bsp/app/hello.c",
                &["!HELLO_CHECKS|HELLO_THREADS|HELLO_FILES|HELLO_SOCKETS"],
            ),
            (
                "checks",
                "@../../aarch64-qemu-virt-unikernel-hello/bsp/app/checks.c",
                &["HELLO_CHECKS|HELLO_THREADS|HELLO_FILES|HELLO_SOCKETS"],
            ),
            (
                "entries",
                "@../../aarch64-qemu-virt-unikernel-hello/bsp/app/entries.c",
                &["HELLO_CHECKS|HELLO_THREADS|HELLO_FILES|HELLO_SOCKETS"],
            ),
            (
                "threads",
                "@../../aarch64-qemu-virt-unikernel-hello/bsp/app/threads.c",
                &["HELLO_THREADS"],
            ),
            (
                "files",
                "@../../aarch64-qemu-virt-unikernel-hello/bsp/app/files.c",
                &["HELLO_FILES"],
            ),
            (
                "sockets",
                "@../../aarch64-qemu-virt-unikernel-hello/bsp/app/sockets.c",
                &["HELLO_SOCKETS"],
            ),
        ],
        includes: &[],
        whole: &[],
        link: &[],
        env: &["SCARLET_MUSL_TARBALL"],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

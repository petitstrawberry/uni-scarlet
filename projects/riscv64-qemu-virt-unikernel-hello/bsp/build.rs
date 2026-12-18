//! Builds musl and this project's C application, and links both with the
//! kernel. The logic is the shared driver in `shim/build-driver.rs`; this
//! file only declares what this project is. The program sources live in
//! this project's `app/`: they are copies of the AArch64 hello project's
//! (the two projects share the checks), kept here because a BSP is built
//! on its own — cargo-scarlet stages only this directory, so a path that
//! reaches into a sibling project does not survive staging.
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
                "app/hello.c",
                &["!HELLO_CHECKS|HELLO_THREADS|HELLO_FILES|HELLO_SOCKETS"],
            ),
            (
                "checks",
                "app/checks.c",
                &["HELLO_CHECKS|HELLO_THREADS|HELLO_FILES|HELLO_SOCKETS"],
            ),
            (
                "entries",
                "app/entries.c",
                &["HELLO_CHECKS|HELLO_THREADS|HELLO_FILES|HELLO_SOCKETS"],
            ),
            (
                "threads",
                "app/threads.c",
                &["HELLO_THREADS"],
            ),
            (
                "files",
                "app/files.c",
                &["HELLO_FILES"],
            ),
            (
                "sockets",
                "app/sockets.c",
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

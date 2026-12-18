//! Builds musl and this project's C application, and links both with the
//! kernel. The logic is the shared driver in `shim/build-driver.rs`; this
//! file only declares what this project is.
//!
//! HELLO_CHECKS replaces hello.c with the checks of the libc API and of
//! the kernel's entries; HELLO_THREADS, HELLO_FILES and HELLO_SOCKETS add
//! checks to those. They are separate because each needs a kernel
//! component. The activation strings select the sources: a set variable
//! also becomes a `-D` on every compile.

fn config() -> Config {
    Config {
        arch: "aarch64",
        target: "aarch64-unknown-none-elf",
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
            ("threads", "app/threads.c", &["HELLO_THREADS"]),
            ("files", "app/files.c", &["HELLO_FILES"]),
            ("sockets", "app/sockets.c", &["HELLO_SOCKETS"]),
        ],
        includes: &[],
        whole: &[],
        link: &[],
        env: &["SCARLET_MUSL_TARBALL"],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

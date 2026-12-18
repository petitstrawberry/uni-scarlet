//! Builds this project's C program and links it with the kernel. There is
//! no C library. The logic is the shared driver in `shim/build-driver.rs`;
//! this file only declares what this project is.

fn config() -> Config {
    Config {
        arch: "riscv64",
        target: "riscv64-unknown-none-elf",
        musl: false,
        recipes: &[],
        sources: &[("hello", "app/hello.c", &[])],
        includes: &[],
        whole: &[],
        link: &[],
        env: &[],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

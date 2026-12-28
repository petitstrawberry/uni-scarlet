//! Links an application `uk-cc` has linked (`UNI_SCARLET_APP`) with the kernel.
//! `uk build` sets what the image needs; the logic is the shared driver in
//! `shim/build-driver.rs`.

fn config() -> Config {
    Config {
        arch: "riscv64",
        target: "riscv64-unknown-none-elf",
        musl: false,
        recipes: &[],
        sources: &[],
        includes: &[],
        whole: &[],
        link: &[],
        env: &[],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

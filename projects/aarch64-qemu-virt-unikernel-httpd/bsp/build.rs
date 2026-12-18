//! Builds musl and this project's HTTP server, and links both with the
//! kernel. The logic is the shared driver in `shim/build-driver.rs`; this
//! file only declares what this project is.

fn config() -> Config {
    Config {
        arch: "aarch64",
        target: "aarch64-unknown-none-elf",
        musl: true,
        recipes: &[],
        sources: &[
            ("start", "shim/musl/start.c", &[]),
            ("httpd", "app/httpd.c", &[]),
        ],
        includes: &[],
        whole: &[],
        link: &[],
        env: &["SCARLET_MUSL_TARBALL"],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

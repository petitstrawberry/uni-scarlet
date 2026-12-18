//! Builds musl, nginx and the C entry point, and links them with the
//! kernel. The logic is the shared driver in `shim/build-driver.rs`; this
//! file only declares what this project is.
//!
//! nginx's own objects are linked individually. The TF-mode
//! (`long double`) helpers from libgcc are linked with them; `libc.a`
//! stays a lazy archive, so only the libc functions nginx reaches are
//! linked. The recipe output directory is named after the script:
//! `build-nginx` under OUT_DIR.

fn config() -> Config {
    Config {
        arch: "aarch64",
        target: "aarch64-unknown-none-elf",
        musl: true,
        recipes: &[(
            "build-nginx.sh",
            &["<arch>", "<musl>", "<out>"],
            &["TARGET_CC", "SCARLET_NGINX_TARBALL", "SCARLET_LIBGCC_A"],
        )],
        sources: &[("start", "shim/musl/start.c", &[])],
        includes: &[],
        whole: &[],
        link: &["build-nginx/nginx/*", "build-nginx/quad/*"],
        env: &["SCARLET_MUSL_TARBALL", "SCARLET_NGINX_TARBALL", "SCARLET_LIBGCC_A"],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

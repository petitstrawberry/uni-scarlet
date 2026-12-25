//! Builds nginx with `uk-cc` and links it with the kernel. The logic is
//! the shared driver in `shim/build-driver.rs`; this file only declares what
//! this project is.
//!
//! `uk-cc` has linked it with musl already, so the recipe's result is the
//! one object the image needs. The recipe output directory is named after the
//! script: `build-nginx` under OUT_DIR.

fn config() -> Config {
    Config {
        arch: "aarch64",
        target: "aarch64-unknown-none-elf",
        musl: false,
        recipes: &[(
            "build-nginx.sh",
            &["<arch>", "<sysroot>", "<out>"],
            &["TARGET_CC", "SCARLET_NGINX_TARBALL"],
        )],
        sources: &[],
        includes: &[],
        whole: &[],
        link: &["build-nginx/nginx"],
        env: &["SCARLET_MUSL_TARBALL", "SCARLET_NGINX_TARBALL"],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

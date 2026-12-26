//! Builds memcached and libevent with `uk-cc` and links it with the kernel. The logic is
//! the shared driver in `shim/build-driver.rs`; this file only declares what
//! this project is.
//!
//! `uk-cc` has linked them with musl already, so the recipe's result is the
//! one object the image needs. The recipe output directory is named after the
//! script: `build-memcached` under OUT_DIR.

fn config() -> Config {
    Config {
        arch: "aarch64",
        target: "aarch64-unknown-none-elf",
        musl: false,
        recipes: &[(
            "build-memcached.sh",
            &["<sysroot>", "<out>"],
            &["TARGET_CC", "SCARLET_MEMCACHED_TARBALL", "SCARLET_LIBEVENT_TARBALL"],
        )],
        sources: &[],
        includes: &[],
        whole: &[],
        link: &["build-memcached/memcached"],
        env: &["SCARLET_MUSL_TARBALL", "SCARLET_MEMCACHED_TARBALL", "SCARLET_LIBEVENT_TARBALL"],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

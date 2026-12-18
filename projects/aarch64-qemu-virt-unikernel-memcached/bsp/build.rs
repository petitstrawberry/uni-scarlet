//! Builds musl, memcached (with libevent) and the C entry point, and links
//! them with the kernel. The logic is the shared driver in
//! `shim/build-driver.rs`; this file only declares what this project is.
//!
//! memcached's own objects are linked individually. The libevent archive
//! is linked wholesale (`--whole-archive`), so the event backends libevent
//! registers are in the image even where nothing references them directly;
//! `libc.a` stays a lazy archive, so only the libc functions memcached
//! reaches are linked. The recipe output directory is named after the
//! script: `build-memcached` under OUT_DIR.

fn config() -> Config {
    Config {
        arch: "aarch64",
        target: "aarch64-unknown-none-elf",
        musl: true,
        recipes: &[(
            "build-memcached.sh",
            &["<arch>", "<musl>", "<out>"],
            &["TARGET_CC", "SCARLET_LIBGCC_A"],
        )],
        sources: &[("start", "shim/musl/start.c", &[])],
        includes: &[],
        whole: &["build-memcached/libevent/libevent.a"],
        link: &["build-memcached/memcached/*", "build-memcached/quad/*"],
        env: &[
            "SCARLET_MUSL_TARBALL",
            "SCARLET_MEMCACHED_TARBALL",
            "SCARLET_LIBEVENT_TARBALL",
            "SCARLET_LIBGCC_A",
        ],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

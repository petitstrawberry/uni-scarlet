//! Builds musl, Redis and the C entry point, and links them with the
//! kernel. The logic is the shared driver in `shim/build-driver.rs`; this
//! file only declares what this project is.
//!
//! Redis's own objects are linked individually. Its dependency archives
//! are linked wholesale (`--whole-archive`), so every command Redis
//! registers and every Lua library function is in the image; `libc.a`
//! stays a lazy archive, so only the libc functions Redis reaches are
//! linked. The recipe output directory is named after the script:
//! `build-redis` under OUT_DIR.

fn config() -> Config {
    Config {
        arch: "aarch64",
        target: "aarch64-unknown-none-elf",
        musl: true,
        recipes: &[(
            "build-redis.sh",
            &["<arch>", "<musl>", "<out>"],
            &["TARGET_CC", "SCARLET_LIBGCC_A"],
        )],
        sources: &[("start", "shim/musl/start.c", &[])],
        includes: &[],
        whole: &[
            "build-redis/deps/libhiredis.a",
            "build-redis/deps/liblua.a",
            "build-redis/deps/libhdrhistogram.a",
            "build-redis/deps/libfpconv.a",
        ],
        link: &["build-redis/redis/*", "build-redis/quad/*"],
        env: &[
            "SCARLET_MUSL_TARBALL",
            "SCARLET_REDIS_TARBALL",
            "SCARLET_LIBGCC_A",
        ],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

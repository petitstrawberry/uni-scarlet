//! Builds musl, Lua and the C entry point, and links them with the
//! kernel. The logic is the shared driver in `shim/build-driver.rs`; this
//! file only declares what this project is.
//!
//! Lua's library is linked wholesale (`--whole-archive`), so every
//! standard library function the interpreter registers at startup is in
//! the image; `libc.a` stays a lazy archive, so only the libc functions
//! Lua reaches are linked. The interpreter object (`lua.o`, with `main`)
//! is linked individually. The recipe output directory is named after
//! the script: `build-lua` under OUT_DIR.

fn config() -> Config {
    Config {
        arch: "aarch64",
        target: "aarch64-unknown-none-elf",
        musl: true,
        recipes: &[(
            "build-lua.sh",
            &["<arch>", "<musl>", "<out>"],
            &["TARGET_CC", "SCARLET_LUA_TARBALL", "SCARLET_LIBGCC_A"],
        )],
        sources: &[("start", "shim/musl/start.c", &[])],
        includes: &[],
        whole: &["build-lua/liblua.a"],
        link: &["build-lua/lua.o", "build-lua/quad/*"],
        env: &["SCARLET_MUSL_TARBALL", "SCARLET_LUA_TARBALL", "SCARLET_LIBGCC_A"],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

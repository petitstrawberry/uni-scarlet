//! Builds musl, SQLite and this project's C application, and links them
//! with the kernel. The logic is the shared driver in
//! `shim/build-driver.rs`; this file only declares what this project is.

fn config() -> Config {
    Config {
        arch: "aarch64",
        target: "aarch64-unknown-none-elf",
        musl: true,
        recipes: &[(
            "build-sqlite.sh",
            &["<arch>", "<musl>", "<out>"],
            &["TARGET_CC", "SCARLET_SQLITE_TARBALL"],
        )],
        sources: &[
            ("start", "shim/musl/start.c", &[]),
            ("demo", "app/demo.c", &[]),
        ],
        includes: &["out/build-sqlite/include"],
        whole: &[],
        link: &["build-sqlite/sqlite3.o"],
        env: &["SCARLET_MUSL_TARBALL", "SCARLET_SQLITE_TARBALL"],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

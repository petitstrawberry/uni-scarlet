//! Builds musl, Dropbear and the C entry point, and links them with the
//! kernel. The logic is the shared driver in `shim/build-driver.rs`; this
//! file only declares what this project is.
//!
//! Dropbear's own objects are linked individually, its bundled
//! libtomcrypt and libtommath archives wholesale, and the TF-mode
//! (`long double`) helpers from libgcc with them; `libc.a` stays a lazy
//! archive, so only the libc functions Dropbear reaches are linked. The
//! recipe output directory is named after the script: `build-dropbear`
//! under OUT_DIR.

fn config() -> Config {
    Config {
        arch: "aarch64",
        target: "aarch64-unknown-none-elf",
        musl: true,
        recipes: &[(
            "build-dropbear.sh",
            &["<arch>", "<musl>", "<out>"],
            &["TARGET_CC", "SCARLET_DROPBEAR_TARBALL", "SCARLET_LIBGCC_A"],
        )],
        sources: &[("start", "shim/musl/start.c", &[])],
        includes: &[],
        whole: &[
            "build-dropbear/libtomcrypt.a",
            "build-dropbear/libtommath.a",
        ],
        link: &["build-dropbear/dropbear/*", "build-dropbear/quad/*"],
        env: &["SCARLET_MUSL_TARBALL", "SCARLET_DROPBEAR_TARBALL", "SCARLET_LIBGCC_A"],
    }
}

include!(concat!(env!("UNI_SCARLET_SHIM"), "/build-driver.rs"));

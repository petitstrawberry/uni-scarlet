// The shared BSP build driver. Every project's `build.rs` declares a
// config and ends with `include!` of this file; the driver builds musl,
// runs the project's recipe scripts, compiles the project's C sources and
// links everything (plus the kernel) into one image. Keeping the build in
// one place is what keeps seven near-identical build scripts from drifting
// apart.
//
// The including file sets `config()` before the include. Paths in the
// config are relative to the manifest directory, or start with `shim/`
// (the toolchain), `out/` (under OUT_DIR), or `@` (the manifest directory
// itself, for sibling projects whose sources are shared).

use std::path::{Path, PathBuf};
use std::process::Command;

struct Config {
    /// "aarch64" or "riscv64": the musl `build.sh` argument, and the prefix
    /// of the linker script (`lds/<arch>_qemu_virt.ld`).
    arch: &'static str,
    /// The clang `--target=` triple.
    target: &'static str,
    /// Link musl at all: false for the nolibc projects.
    musl: bool,
    /// Recipe scripts run before compiling, each `(script, args, env)`.
    /// `<musl>`, `<sysroot>` and `<out>` expand in the arguments. `<out>` is
    /// a directory named after the script under OUT_DIR. `<sysroot>` is the
    /// toolchain's sysroot (`shim/sysroot.sh`), made when a recipe names it.
    recipes: &'static [(&'static str, &'static [&'static str], &'static [&'static str])],
    /// C sources to compile, `(object name, source, activation)`. Each
    /// activation entry gates the source on the environment: `NAME` when
    /// `NAME` is set, `!NAME` when it is not, `A|B|C` when any of them is,
    /// `!A|B|C` when none of them is. All entries must hold; an empty
    /// activation always builds. Every set variable named in any activation
    /// is passed as `-DNAME` to every compile, like the hello checks
    /// expect.
    sources: &'static [(&'static str, &'static str, &'static [&'static str])],
    /// Headers to put on the include path (`shim/`, `out/` or `@` prefixes).
    includes: &'static [&'static str],
    /// Archives linked with `--whole-archive`, relative to OUT_DIR.
    whole: &'static [&'static str],
    /// Extra objects/archives to link, relative to OUT_DIR. A trailing `/*`
    /// links every file in that directory.
    link: &'static [&'static str],
    /// Environment variables the build depends on (rerun-if-env-changed),
    /// besides the ones the sources' activations name.
    env: &'static [&'static str],
}

fn run(command: &mut Command) {
    let status = command
        .status()
        .unwrap_or_else(|error| panic!("cannot run {command:?}: {error}"));
    assert!(status.success(), "{command:?} failed");
}

fn env_set(name: &str) -> bool {
    std::env::var_os(name).is_some()
}

/// Whether a source's activation holds in the current environment.
fn active(activation: &[&str]) -> bool {
    activation.iter().all(|entry| {
        if let Some(names) = entry.strip_prefix('!') {
            names.split('|').all(|name| !env_set(name))
        } else {
            entry.split('|').any(env_set)
        }
    })
}

/// The variable names an activation mentions.
fn variables<'a>(activation: &'a [&'a str]) -> Vec<&'a str> {
    activation
        .iter()
        .flat_map(|entry| entry.trim_start_matches('!').split('|'))
        .collect()
}

fn main() {
    let config = config();
    let manifest = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let out = PathBuf::from(std::env::var("OUT_DIR").unwrap());
    // Where the shim is when the BSP is built away from this repository,
    // as the Nix build does.
    let shim = std::env::var_os("UNI_SCARLET_SHIM")
        .map(PathBuf::from)
        .unwrap_or_else(|| manifest.join("../../../shim"));
    println!("cargo:rerun-if-env-changed=UNI_SCARLET_SHIM");
    println!(
        "cargo:rerun-if-changed={}",
        shim.join("build-driver.rs").display()
    );
    let cc = std::env::var("TARGET_CC").unwrap_or_else(|_| "clang".into());
    let musl = out.join("musl");
    let sysroot = out.join("sysroot");

    // The arch flags the musl build and the applications share.
    let arch_flags: &[&str] = match config.arch {
        "aarch64" => &[],
        _ => &["-march=rv64imac", "-mabi=lp64", "-mcmodel=medany"],
    };

    // musl, with its system calls turned into calls of the kernel's entries.
    if config.musl {
        run(Command::new(shim.join("musl/build.sh"))
            .arg(config.arch)
            .arg(&musl));
    }

    // An application `uk-cc` has linked already, as the Nix build does in a
    // derivation of its own. It stands for the recipe and what it leaves.
    println!("cargo:rerun-if-env-changed=UNI_SCARLET_APP");
    let app = std::env::var("UNI_SCARLET_APP").ok();

    // What `uk build` says about the image: its kernel features, which
    // `src/main.rs` reads as `cfg(kernel = "...")` to choose drivers, and the
    // size of the initial thread's stack, which `lds/*.ld` reads.
    println!("cargo:rustc-check-cfg=cfg(kernel, values(any()))");
    println!("cargo:rerun-if-env-changed=UNI_SCARLET_FEATURES");
    for feature in std::env::var("UNI_SCARLET_FEATURES")
        .unwrap_or_default()
        .split_whitespace()
    {
        println!("cargo:rustc-cfg=kernel=\"{feature}\"");
    }
    println!("cargo:rerun-if-env-changed=UNI_SCARLET_STACK_KIB");
    if let Ok(size) = std::env::var("UNI_SCARLET_STACK_KIB") {
        println!("cargo:rustc-link-arg=--defsym=APPLICATION_STACK_SIZE={size}K");
    }

    // The sysroot with `uk-cc`, for recipes that link their application
    // themselves. It has its own musl and entry point, so such a project sets
    // `musl` to false and only links the recipe's result.
    if app.is_none()
        && config
            .recipes
            .iter()
            .any(|(_, args, _)| args.iter().any(|arg| arg.contains("<sysroot>")))
    {
        run(Command::new(shim.join("sysroot.sh"))
            .arg(config.arch)
            .arg(&sysroot));
        println!("cargo:rerun-if-env-changed=SCARLET_LIBGCC_A");
        for tool in ["sysroot.sh", "uk-cc", "uk-ld"] {
            println!("cargo:rerun-if-changed={}", shim.join(tool).display());
        }
    }

    // The project's recipe steps (SQLite, Redis, ...).
    let recipes = if app.is_none() { config.recipes } else { &[] };
    for (script, args, vars) in recipes.iter().copied() {
        let recipe_out = out.join(script.trim_end_matches(".sh"));
        let mut command = Command::new(manifest.join(script));
        for arg in args {
            command.arg(
                arg.replace("<arch>", config.arch)
                    .replace("<musl>", &musl.display().to_string())
                    .replace("<sysroot>", &sysroot.display().to_string())
                    .replace("<out>", &recipe_out.display().to_string()),
            );
        }
        for var in vars.iter().copied() {
            if let Some(value) = std::env::var_os(var) {
                command.env(var, value);
            }
        }
        run(&mut command);
        println!(
            "cargo:rerun-if-changed={}",
            manifest.join(script).display()
        );
    }

    // The variables that gate any source, and the defines they produce:
    // every set one becomes -DNAME on every compile.
    let mut gated: Vec<&str> = vec![];
    for (_, _, activation) in config.sources.iter().copied() {
        for name in variables(activation) {
            if !gated.contains(&name) {
                gated.push(name);
            }
        }
    }
    for name in &gated {
        println!("cargo:rerun-if-env-changed={name}");
    }
    let defines: Vec<String> = gated
        .iter()
        .filter(|name| env_set(name))
        .map(|name| format!("-D{name}"))
        .collect();

    // The project's C sources. start.c is the toolchain's entry point; the
    // rest are the project's own, under app/.
    for (name, source, activation) in config.sources.iter().copied() {
        if !active(activation) {
            continue;
        }
        let object = out.join(format!("{name}.o"));
        let mut command = Command::new(&cc);
        command
            .arg(format!("--target={}", config.target))
            .args(arch_flags)
            .args([
                "-nostdinc",
                "-ffreestanding",
                "-fno-stack-protector",
                "-fno-pic",
                "-O2",
                "-Wall",
                "-c",
            ]);
        if config.musl {
            command.arg("-isystem").arg(musl.join("include"));
        }
        for include in config.includes {
            command
                .arg("-isystem")
                .arg(resolve(include, &manifest, &shim, &out));
        }
        command
            .arg("-I")
            .arg(shim.join("c"))
            .args(&defines)
            .arg(resolve(source, &manifest, &shim, &out))
            .arg("-o")
            .arg(&object);
        run(&mut command);
        println!("cargo:rustc-link-arg={}", object.display());
    }

    // Archives linked wholesale, so registration-style code is not dropped.
    if !config.whole.is_empty() {
        println!("cargo:rustc-link-arg=--whole-archive");
        for archive in config.whole {
            for path in expand_glob(archive, &out) {
                println!("cargo:rustc-link-arg={path}");
            }
        }
        println!("cargo:rustc-link-arg=--no-whole-archive");
    }

    // Extra objects and archives.
    if let Some(app) = &app {
        println!("cargo:rustc-link-arg={app}");
        println!("cargo:rerun-if-changed={app}");
    }
    let link = if app.is_none() { config.link } else { &[] };
    for link in link {
        for path in expand_glob(link, &out) {
            println!("cargo:rustc-link-arg={path}");
        }
    }

    // The floating-point boundary on AArch64 (shim/musl/README.md,
    // "Floating point"): the kernel is soft-float and never touches the
    // FP/SIMD registers, the C side is hard-float. Every function C calls
    // with floating point must be a hard-float one, and Rust's
    // compiler_builtins, linked first, defines many of them soft-float: the
    // math library (weakly) and the TF-mode `long double` helpers. musl's
    // math objects are taken whole and the helpers come from libgcc as
    // objects, so those win. memcpy and the other integer-only functions
    // stay compiler_builtins', which the kernel shares with the application.
    if config.musl && config.arch == "aarch64" {
        println!("cargo:rustc-link-arg=--whole-archive");
        println!(
            "cargo:rustc-link-arg={}",
            musl.join("lib/libm.a").display()
        );
        println!("cargo:rustc-link-arg=--no-whole-archive");
        for object in libgcc_float_helpers(&out) {
            println!("cargo:rustc-link-arg={}", object.display());
        }
    }

    if config.musl {
        println!(
            "cargo:rustc-link-arg={}",
            musl.join("lib/libc.a").display()
        );
    }

    for input in ["musl", "c"] {
        println!("cargo:rerun-if-changed={}", shim.join(input).display());
    }
    if manifest.join("app").is_dir() {
        println!(
            "cargo:rerun-if-changed={}",
            manifest.join("app").display()
        );
    }
    // Sources may live in a sibling project (`@` paths); watch their
    // directories too, or an edit there would leave a stale image.
    let mut watched: Vec<PathBuf> = vec![];
    for (_, source, _) in config.sources.iter().copied() {
        if let Some(parent) = resolve(source, &manifest, &shim, &out).parent() {
            if !watched.contains(&parent.to_path_buf()) {
                watched.push(parent.to_path_buf());
            }
        }
    }
    for dir in watched {
        println!("cargo:rerun-if-changed={}", dir.display());
    }
    println!("cargo:rerun-if-env-changed=TARGET_CC");
    for var in config.env {
        println!("cargo:rerun-if-env-changed={var}");
    }
    let ld = manifest.join(format!("lds/{}_qemu_virt.ld", config.arch));
    println!("cargo:rustc-link-arg=-T{}", ld.display());
    println!("cargo:rerun-if-changed={}", ld.display());
}

/// Extracts libgcc's hard-float helpers for what has no FP/SIMD instruction:
/// `long double` (TF mode) arithmetic and conversions, complex
/// multiplication and division, and bfloat16 truncation, with the
/// exception support they call. None of them is one the soft-float kernel
/// calls, so taking them from libgcc changes nothing on the kernel's side.
fn libgcc_float_helpers(out: &Path) -> Vec<PathBuf> {
    println!("cargo:rerun-if-env-changed=SCARLET_LIBGCC_A");
    let libgcc = std::env::var("SCARLET_LIBGCC_A").expect(
        "SCARLET_LIBGCC_A must name an AArch64 libgcc.a: the hard-float \
         application needs its floating-point helpers (the dev shell and \
         the Nix build set it)",
    );
    println!("cargo:rerun-if-changed={libgcc}");
    let listing = Command::new("llvm-ar")
        .arg("t")
        .arg(&libgcc)
        .output()
        .unwrap_or_else(|error| panic!("cannot run llvm-ar t {libgcc}: {error}"));
    assert!(listing.status.success(), "llvm-ar t {libgcc} failed");
    let members: Vec<String> = String::from_utf8_lossy(&listing.stdout)
        .lines()
        .filter(|member| {
            let stem = member.trim_end_matches(".o").trim_start_matches('_');
            (stem.contains("tf") && stem != "eprintf")
                || stem.ends_with("c3")
                || stem.ends_with("bf2")
                || stem == "sfp-exceptions"
        })
        .map(str::to_string)
        .collect();
    assert!(
        members.iter().any(|member| member == "addtf3.o"),
        "{libgcc} has no TF-mode helpers; is it an AArch64 libgcc.a?"
    );
    let dir = out.join("libgcc-float");
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    run(Command::new("llvm-ar")
        .current_dir(&dir)
        .arg("x")
        .arg(&libgcc)
        .args(&members));
    members.iter().map(|member| dir.join(member)).collect()
}

/// Resolves a config path: `shim/...` is the toolchain, `out/...` is under
/// OUT_DIR, `@...` is the manifest directory, anything else is relative to
/// the manifest.
fn resolve(path: &str, manifest: &Path, shim: &Path, out: &Path) -> PathBuf {
    if let Some(rest) = path.strip_prefix("shim/") {
        shim.join(rest)
    } else if let Some(rest) = path.strip_prefix("out/") {
        out.join(rest)
    } else if let Some(rest) = path.strip_prefix('@') {
        manifest.join(rest)
    } else {
        manifest.join(path)
    }
}

/// Expands a trailing `/*` to every entry of that directory, sorted; any
/// other path is itself.
fn expand_glob(pattern: &str, out: &Path) -> Vec<String> {
    match pattern.strip_suffix("/*") {
        Some(dir) => {
            let mut found: Vec<_> = std::fs::read_dir(out.join(dir))
                .map(|entries| {
                    entries
                        .filter_map(|entry| entry.ok())
                        .map(|entry| entry.path())
                        .collect()
                })
                .unwrap_or_default();
            found.sort();
            found.iter().map(|p| p.display().to_string()).collect()
        }
        None => vec![out.join(pattern).display().to_string()],
    }
}

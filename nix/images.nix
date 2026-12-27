# Images built by Nix, one derivation each, so their build trees stay in the
# Nix sandbox and their results in the store instead of in every project's
# `.scarlet/` and `bsp/target/`.
#
# The kernel is the Scarlet revision `scarlet.toml` pins, from the vendored
# sources of the BSP's `Cargo.lock`. `cargo-scarlet kernel build` selects the
# kernel components from what the image links, as `cargo scarlet build` does.
{
  pkgs,
  scarlet-sdk,
  # scarlet-rust-nix: the Rust toolchain and its Cargo vendoring.
  rustNix,
  sdk,
  musl-tarball,
  sqlite-tarball,
  redis-tarball,
  lua-tarball,
  nginx-tarball,
  memcached-tarball,
  libevent-tarball,
  dropbear-tarball,
  libgcc-aarch64,
}:
let
  inherit (pkgs) lib;
  inherit (pkgs.stdenv.hostPlatform) system;
  toolchain = rustNix.packages.${system}.scarlet-rust-toolchain;
  root = ../.;

  # What building C for the images takes.
  cTools = [
    pkgs.llvmPackages.clang-unwrapped
    pkgs.llvmPackages.llvm
    pkgs.lld
    pkgs.gnumake
    pkgs.gawk
    pkgs.gnused
    pkgs.gnutar
    pkgs.gzip
    pkgs.patch
    pkgs.which
    pkgs.getconf
  ];
  # The unwrapped clang by absolute path: the wrapper's injected hardening
  # flags (e.g. -mmacos-version-min) break -Werror builds such as Redis's
  # dependencies, and PATH order is not reliable here.
  clang = "${pkgs.llvmPackages.clang-unwrapped}/bin/clang";

  # The sysroot `uk-cc` runs from.
  sysroot =
    arch:
    pkgs.runCommand "uni-scarlet-sysroot-${arch}"
      {
        nativeBuildInputs = cTools;
        TARGET_CC = clang;
        SCARLET_MUSL_TARBALL = "${musl-tarball}";
        SCARLET_LIBGCC_A = "${libgcc-aarch64}";
      }
      ''
        ${lib.fileset.toSource {
          inherit root;
          fileset = root + "/shim";
        }}/shim/sysroot.sh ${arch} $out
        rm -r $out/musl/src
      '';

  # An application linked by `uk-cc`, without the kernel. Its recipe is the
  # project's bsp/build-<name>.sh, which leaves <name>.
  application =
    project:
    { name, tarballs }:
    pkgs.runCommand "uni-scarlet-${name}"
      (
        {
          nativeBuildInputs = cTools ++ [ pkgs.python3 ];
          TARGET_CC = clang;
        }
        // tarballs
      )
      ''
        sh ${root + "/projects/${project}/bsp/build-${name}.sh"} \
          ${sysroot (lib.head (lib.splitString "-" project))} $PWD/build
        install -D build/${name} $out/app
      '';

  # A project with what its BSP reads: the shim and the target specifications.
  # Its runner (tools/) is left out, so editing how it runs rebuilds nothing.
  source =
    project: features: app:
    let
      tree = lib.fileset.toSource {
      inherit root;
      fileset = lib.fileset.unions [
        (lib.fileset.difference (root + "/projects/${project}") (
          lib.fileset.unions [
            (lib.fileset.maybeMissing (root + "/projects/${project}/tools"))
            (lib.fileset.maybeMissing (root + "/projects/${project}/README.md"))
          ]
        ))
        (root + "/shim")
        (root + "/targets")
      ];
    };
    in
    # The kernel features the image links, which `cargo scarlet build` adds by
    # itself and the frozen Nix build only reports. An application linked by
    # `uk-cc` says which they are; for the others the project lists them.
    if app != null then
      pkgs.runCommand "uni-scarlet-${project}-source" { nativeBuildInputs = cTools; } ''
        cp -r ${tree} $out
        chmod -R u+w $out
        manifest=$out/projects/${project}/scarlet.toml
        for feature in $(sh ${root + "/shim/kernel-features.sh"} ${app}/app \
            ${lib.head (lib.attrValues (kernelBindings project))}/kernel/Cargo.toml); do
          grep -q "^features = .*[ {]$feature = " $manifest && continue
          sed -i "s/^features = { /features = { $feature = true, /" $manifest
          grep -q "$feature = true" $manifest
        done
      ''
    else if features == [ ] then
      tree
    else
      pkgs.runCommand "uni-scarlet-${project}-source" { } ''
        cp -r ${tree} $out
        chmod -R u+w $out
        sed -i 's/^features = { /features = { ${
          lib.concatMapStrings (feature: "${feature} = true, ") features
        }/' $out/projects/${project}/scarlet.toml
        grep -q '${lib.head features} = true' $out/projects/${project}/scarlet.toml
      '';

  # Offline sources for a BSP's Cargo.lock and the standard library, which
  # build-std resolves too. Crates come by their lock checksums and the
  # Scarlet kernel by its pinned revision, so moving the pin needs no hash.
  vendor =
    name: lockFile:
    let
      crates = pkgs.rustPlatform.importCargoLock {
        inherit lockFile;
        allowBuiltinFetchGit = true;
      };
      library = rustNix.packages.${system}.scarlet-rust-library-vendor;
    in
    pkgs.runCommand "${name}-sources" { } ''
      mkdir -p $out/.cargo $out/crates
      for crate in ${crates}/*; do
        [ "$(basename "$crate")" = Cargo.lock ] || ln -s "$(readlink -f "$crate")" "$out/crates/$(basename "$crate")"
      done
      for crate in ${library}/source-registry-0/*; do
        [ -e "$out/crates/$(basename "$crate")" ] || ln -s "$crate" "$out/crates/"
      done
      sed 's|^directory = "cargo-vendor-dir"$|directory = "'"$out"'/crates"|' \
        ${crates}/.cargo/config.toml > $out/.cargo/config.toml
      grep -q "$out/crates" $out/.cargo/config.toml
    '';

  # The kernel `scarlet.toml` pins, fetched by Nix and handed to
  # cargo-scarlet, which builds offline here.
  kernelBindings =
    project:
    let
      pin = (builtins.fromTOML (builtins.readFile (root + "/projects/${project}/scarlet.toml"))).bsp.kernel.source;
    in
    lib.optionalAttrs (pin ? git) {
      "git:${pin.git}#rev:${pin.rev}" = builtins.fetchGit {
        url = pin.git;
        inherit (pin) rev;
        allRefs = true;
      };
    };

  # The BSP's lock as the staged build sees it: cargo-scarlet stages the bound
  # kernel's crates by path, and path packages carry no source in a lock.
  stagedLock =
    project:
    let
      lock = root + "/projects/${project}/bsp/Cargo.lock";
      sources = lib.mapAttrsToList (
        identity: _:
        let
          m = builtins.match "git:(.*)#rev:(.*)" identity;
        in
        "git+${builtins.elemAt m 0}?rev=${builtins.elemAt m 1}#${builtins.elemAt m 1}"
      ) (kernelBindings project);
    in
    pkgs.writeText "Cargo.lock" (
      lib.concatStringsSep "\n" (
        lib.filter (line: !(lib.elem line (map (s: ''source = "${s}"'') sources))) (
          lib.splitString "\n" (builtins.readFile lock)
        )
      )
    );

  image =
    {
      project,
      target,
      # Environment of the BSP build, such as the hello projects' checks.
      env ? { },
      # Kernel features beyond scarlet.toml's: a build that misses one says
      # which, as "the image links ..., which needs kernel feature ...".
      features ? [ ],
      # The application, for a project whose recipe uses `uk-cc`.
      app ? null,
      name ? project,
    }:
    let
      linked = if app == null then null else application project app;
      src = source project features linked;
      sources = vendor "uni-scarlet-${project}" (root + "/projects/${project}/bsp/Cargo.lock");
      kernel = scarlet-sdk.lib.mkKernel {
        inherit pkgs sdk toolchain;
        name = "uni-scarlet-${name}";
        project = "${src}/projects/${project}";
        target = "${src}/targets/${target}.json";
        cargoConfig = "${sources}/.cargo/config.toml";
        cargoLock = stagedLock project;
        bindings = kernelBindings project;
        # As `cargo scarlet build`: a unikernel links no runtime symbol table.
        symbols = "off";
      };
    in
    # The BSPs build musl, SQLite and the application in C (shim/).
    kernel.overrideAttrs (
      prev:
      {
        nativeBuildInputs = (prev.nativeBuildInputs or [ ]) ++ cTools;
        TARGET_CC = clang;
        UNI_SCARLET_SHIM = "${src}/shim";
      }
      // (
        if linked != null then
          { UNI_SCARLET_APP = "${linked}/app"; }
        else
          {
            SCARLET_MUSL_TARBALL = "${musl-tarball}";
            SCARLET_SQLITE_TARBALL = "${sqlite-tarball}";
            SCARLET_REDIS_TARBALL = "${redis-tarball}";
            SCARLET_DROPBEAR_TARBALL = "${dropbear-tarball}";
            SCARLET_LIBGCC_A = "${libgcc-aarch64}";
          }
      )
      // env
    );

  # `nix run`: the project's runner with the image built above.
  runner =
    project: built:
    let
      # The runner with what it boots beside the image: rootfs/, disk/.
      files = lib.fileset.toSource {
        inherit root;
        fileset = lib.fileset.difference (root + "/projects/${project}") (
          root + "/projects/${project}/bsp"
        );
      };
    in
    pkgs.writeShellApplication {
      name = "run-${project}";
      runtimeInputs = [
        pkgs.qemu
        pkgs.llvmPackages.llvm
        pkgs.coreutils
        pkgs.gnused
        pkgs.cpio
        pkgs.findutils
        pkgs.e2fsprogs
        pkgs.curl
        pkgs.python3
      ];
      text = ''
        exec ${files}/projects/${project}/tools/run.sh ${built}/kernel.elf "$@"
      '';
    };

  checks = {
    HELLO_CHECKS = "1";
    HELLO_FILES = "1";
    HELLO_SOCKETS = "1";
  };
  projects = {
    aarch64-qemu-virt-unikernel-hello-nolibc = {
      target = "aarch64-unknown-none-elf-linux-boot";
    };
    riscv64-qemu-virt-unikernel-hello-nolibc = {
      target = "riscv64gc-unknown-none-elf-linux-boot";
    };
    aarch64-qemu-virt-unikernel-hello = {
      target = "aarch64-unknown-none-elf-linux-boot";
    };
    aarch64-qemu-virt-unikernel-hello-checks = {
      project = "aarch64-qemu-virt-unikernel-hello";
      target = "aarch64-unknown-none-elf-linux-boot";
      env = checks;
      features = [
        "unikernel-fs"
        "unikernel-local-sockets"
        "unikernel-network"
      ];
    };
    riscv64-qemu-virt-unikernel-hello = {
      target = "riscv64gc-unknown-none-elf-linux-boot";
    };
    riscv64-qemu-virt-unikernel-hello-checks = {
      project = "riscv64-qemu-virt-unikernel-hello";
      target = "riscv64gc-unknown-none-elf-linux-boot";
      env = checks // {
        HELLO_THREADS = "1";
      };
      features = [
        "unikernel-fs"
        "unikernel-local-sockets"
        "unikernel-network"
        "unikernel-scheduler"
      ];
    };
    aarch64-qemu-virt-unikernel-httpd = {
      target = "aarch64-unknown-none-elf-linux-boot";
      features = [ "unikernel-network" ];
    };
    aarch64-qemu-virt-unikernel-sqlite = {
      target = "aarch64-unknown-none-elf-linux-boot";
      features = [
        "unikernel-fs"
        "unikernel-scheduler"
      ];
    };
    aarch64-qemu-virt-unikernel-redis = {
      target = "aarch64-unknown-none-elf-linux-boot";
      features = [
        "unikernel-fs"
        "unikernel-network"
        "unikernel-scheduler"
      ];
    };
    aarch64-qemu-virt-unikernel-lua = {
      target = "aarch64-unknown-none-elf-linux-boot";
      app = {
        name = "lua";
        tarballs = {
          SCARLET_LUA_TARBALL = "${lua-tarball}";
        };
      };
    };
    aarch64-qemu-virt-unikernel-nginx = {
      target = "aarch64-unknown-none-elf-linux-boot";
      app = {
        name = "nginx";
        tarballs = {
          SCARLET_NGINX_TARBALL = "${nginx-tarball}";
        };
      };
    };
    aarch64-qemu-virt-unikernel-memcached = {
      target = "aarch64-unknown-none-elf-linux-boot";
      app = {
        name = "memcached";
        tarballs = {
          SCARLET_MEMCACHED_TARBALL = "${memcached-tarball}";
          SCARLET_LIBEVENT_TARBALL = "${libevent-tarball}";
        };
      };
    };
    aarch64-qemu-virt-unikernel-dropbear = {
      target = "aarch64-unknown-none-elf-linux-boot";
      features = [
        "unikernel-fs"
        "unikernel-network"
      ];
    };
  };
  images = lib.mapAttrs (
    name: spec:
    image (
      {
        inherit name;
        project = name;
      }
      // spec
    )
  ) projects;
in
{
  packages = images;
  apps = lib.mapAttrs (name: built: {
    type = "app";
    program = lib.getExe (runner (projects.${name}.project or name) built);
  }) images;
}

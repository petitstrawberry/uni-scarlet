{
  description = "uni-scarlet: unikernels built from the Scarlet kernel";

  nixConfig = {
    extra-substituters = [ "https://scarlet-rust-toolchain.cachix.org" ];
    extra-trusted-public-keys = [
      "scarlet-rust-toolchain.cachix.org-1:p+coBExi0nNTIvWF/oM9H9/1/GhwFtqGZ2Vs+4pYl6o="
    ];
  };

  # The same toolchain and SDK as the Scarlet revision the projects pin.
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    scarlet-rust-toolchain.url = "github:petitstrawberry/scarlet-rust-nix/4fc8f51c28700bcdf99d3e6a9df8efe7345ccef7";
    scarlet-sdk = {
      url = "github:petitstrawberry/scarlet-sdk/7bd2ceee3e54dead1d35cded1af7172f83c102b5";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.scarlet-rust-toolchain.follows = "scarlet-rust-toolchain";
    };
  };

  outputs =
    {
      nixpkgs,
      scarlet-rust-toolchain,
      scarlet-sdk,
      ...
    }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs supportedSystems (system: f system);

      mkSystem =
        system:
        let
          pkgs = import nixpkgs { inherit system; };
          rustToolchain = scarlet-rust-toolchain.packages.${system}.scarlet-rust-toolchain;

          cargo-scarlet = pkgs.rustPlatform.buildRustPackage {
            pname = "cargo-scarlet";
            version = "1.0.0";
            src = scarlet-sdk;
            buildAndTestSubdir = "cargo-scarlet";
            cargoLock.lockFile = "${scarlet-sdk}/Cargo.lock";
            nativeCheckInputs = [
              pkgs.git
              pkgs.curl
              pkgs.coreutils
              pkgs.e2fsprogs
              pkgs.mtools
            ];
          };

          # musl is patched and linked into the musl projects (shim/musl).
          musl-tarball = pkgs.fetchurl {
            url = "https://musl.libc.org/releases/musl-1.2.5.tar.gz";
            hash = "sha256-qaEYu+hNh2TaDqDSizqz+uhHf8fkCF2QECuFlvx8deQ=";
          };

          # The SQLite amalgamation of the SQLite project.
          sqlite-tarball = pkgs.fetchurl {
            url = "https://sqlite.org/2026/sqlite-autoconf-3530300.tar.gz";
            hash = "sha256-yRfX2xZkjslfcUl0rOXl3PRrfccOJmAKChAqMUESXbA=";
          };

          # The Redis source of the Redis project.
          redis-tarball = pkgs.fetchurl {
            url = "https://download.redis.io/releases/redis-7.4.2.tar.gz";
            hash = "sha256-Td678JBhy7WJAReG/r2zTyl2fdf4nb5xLSto6Aivah8=";
          };

          # The TF-mode (`long double`) helpers Redis links, from libgcc:
          # compiler_builtins has none, and the quad/ objects are generic C
          # that the AAPCS64 hard-float ABI passes in FP registers.
          libgcc-aarch64 = pkgs.pkgsCross.aarch64-multiplatform.libgcc;

          # The projects built by Nix: `nix build .#<project>`, `nix run .#<project>`.
          images = import ./nix/images.nix {
            inherit pkgs scarlet-sdk musl-tarball sqlite-tarball redis-tarball;
            libgcc-aarch64 = "${libgcc-aarch64}/lib/libgcc.a";
            rustNix = scarlet-rust-toolchain;
            sdk = cargo-scarlet;
          };
        in
        {
          inherit images;
          devShell = pkgs.mkShell {
            packages = [
              rustToolchain
              cargo-scarlet

              # musl and the applications are C, built with clang for the
              # kernel's targets.
              pkgs.llvmPackages.clang-unwrapped
              pkgs.llvmPackages.llvm
              pkgs.lld
              pkgs.gnumake
              pkgs.gawk
              pkgs.gnused
              pkgs.gnutar
              pkgs.gzip
              pkgs.patch

              # Running the images: tools/run.sh of each project.
              pkgs.qemu
              pkgs.coreutils
              pkgs.cpio
              pkgs.e2fsprogs
              pkgs.curl
              pkgs.git
              pkgs.python3
            ];
            # The Nix clang wrapper adds hardening flags the bare-metal targets
            # do not support; the unwrapped clang above is used instead.
            hardeningDisable = [ "all" ];
            CARGO_NET_GIT_FETCH_WITH_CLI = "true";
            SCARLET_MUSL_TARBALL = "${musl-tarball}";
            SCARLET_SQLITE_TARBALL = "${sqlite-tarball}";
            SCARLET_REDIS_TARBALL = "${redis-tarball}";
            SCARLET_LIBGCC_A = "${libgcc-aarch64}/lib/libgcc.a";
            shellHook = ''
              export PATH="${rustToolchain}/bin:$PATH"
            '';
          };
        };
    in
    {
      devShells = forAllSystems (system: {
        default = (mkSystem system).devShell;
      });
      packages = forAllSystems (system: (mkSystem system).images.packages);
      apps = forAllSystems (system: (mkSystem system).images.apps);
    };
}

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
    scarlet-rust-toolchain.url = "github:petitstrawberry/scarlet-rust-nix/2e7661dd631ff2bad8226f58624d3c85b698569a";
    scarlet-sdk = {
      url = "github:petitstrawberry/scarlet-sdk/ee880da911c53bf572dadeadbe2becd1bc1700d7";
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

          # The Lua source of the Lua project.
          lua-tarball = pkgs.fetchurl {
            url = "https://www.lua.org/ftp/lua-5.4.7.tar.gz";
            hash = "sha256-n79eKO+GxphY9tPTTszDLpEcGii0Eg/z6EqqcM+/HjA=";
          };

          # The nginx source of the nginx project.
          nginx-tarball = pkgs.fetchurl {
            url = "https://nginx.org/download/nginx-1.28.0.tar.gz";
            hash = "sha256-xrXGsIbA3508o/9eCEwdDvkJ5gOCecccHD6YX1dv92o=";
          };

          # The memcached source of the memcached project.
          memcached-tarball = pkgs.fetchurl {
            url = "https://memcached.org/files/memcached-1.6.39.tar.gz";
            hash = "sha256-I+VQfpM7FUYxYdTF05IbDF80C1Qtbt1/bF4Xw08Ro2M=";
          };

          # The libevent (memcached dependency) source of the libevent (memcached dependency) project.
          libevent-tarball = pkgs.fetchurl {
            url = "https://github.com/libevent/libevent/releases/download/release-2.1.13-stable/libevent-2.1.13-stable.tar.gz";
            hash = "sha256-9+k4O4wLqoG2h+W17swBvu+vGxm2QVHZXtYWR/56MVw=";
          };

          # The Dropbear source of the Dropbear project.
          dropbear-tarball = pkgs.fetchurl {
            url = "https://matt.ucc.asn.au/dropbear/releases/dropbear-2024.84.tar.bz2";
            hash = "sha256-FuIrZrMz1rflBMQ2edBO1sow8oONtAoh+TXIUN/AEAk=";
          };

          # The TF-mode (`long double`) helpers the AArch64 applications link,
          # from libgcc.
          libgcc-aarch64 = pkgs.pkgsCross.aarch64-multiplatform.libgcc;

          # The projects built by Nix: `nix build .#<project>`, `nix run .#<project>`.
          images = import ./nix/images.nix {
            inherit pkgs scarlet-sdk musl-tarball sqlite-tarball redis-tarball
              lua-tarball nginx-tarball memcached-tarball libevent-tarball dropbear-tarball;
            libgcc-aarch64 = "${libgcc-aarch64}/lib/libgcc.a";
            rustNix = scarlet-rust-toolchain;
            sdk = cargo-scarlet;
          };

          # The command line tool, with what it builds images from (cli/).
          uk = pkgs.runCommand "uk" { nativeBuildInputs = [ pkgs.python3 ]; } ''
            share=$out/share/uni-scarlet
            mkdir -p "$share" "$out/bin"
            cp -r ${./cli} "$share/cli"
            cp -r ${./shim} "$share/shim"
            cp -r ${./boards} "$share/boards"
            cp -r ${./targets} "$share/targets"
            chmod -R u+w "$share"
            patchShebangs --build "$share/cli"
            ln -s "$share/cli/uk" "$out/bin/uk"
            ln -s "$share/cli/uk" "$out/bin/uk-cc"
          '';
        in
        {
          inherit images;
          devShell = pkgs.mkShell {
            packages = [
              rustToolchain
              cargo-scarlet
              uk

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

              # Running the images: uk and tools/run.sh of each project.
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
            SCARLET_DROPBEAR_TARBALL = "${dropbear-tarball}";
            SCARLET_LIBEVENT_TARBALL = "${libevent-tarball}";
            SCARLET_MEMCACHED_TARBALL = "${memcached-tarball}";
            SCARLET_NGINX_TARBALL = "${nginx-tarball}";
            SCARLET_LUA_TARBALL = "${lua-tarball}";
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

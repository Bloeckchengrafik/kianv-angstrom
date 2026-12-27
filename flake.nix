# KianV Angstroem
# Copyright (c) 2026 Hirosh Dabui
# SPDX-License-Identifier: Apache-2.0

{
  description = "KianV Angstroem build and flash tools for the iCEstick and iCESugar-nano";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      cross = pkgs.pkgsCross.riscv64-embedded.stdenv.cc;
      gccArchive = pkgs.fetchurl {
        name = "gcc.deb";
        url = "https://deb.debian.org/debian/pool/main/g/gcc-riscv64-unknown-elf/gcc-riscv64-unknown-elf_12.2.0-14+deb12u1+11+b2_amd64.deb";
        hash = "sha256-YReyMopYBZl34E6ZOP/6IBbMiKLcDKcNHv7uoMe02s4=";
      };
      rv32Libgcc = pkgs.runCommand "kianv-rv32ia-libgcc.a" {
        nativeBuildInputs = [ pkgs.binutils pkgs.gnutar pkgs.xz ];
      } ''
        ar p ${gccArchive} data.tar.xz | tar -xJO \
          ./usr/lib/gcc/riscv64-unknown-elf/12.2.0/rv32ia/ilp32/libgcc.a > "$out"
        test -s "$out"
      '';
      icesprog = pkgs.stdenv.mkDerivation {
        pname = "icesprog";
        version = "1.1b";
        src = pkgs.fetchurl {
          url = "https://raw.githubusercontent.com/wuxx/icesugar/db920f52c22e6fe943b7225d0feb140c70a8b5fa/tools/src/icesprog.c";
          hash = "sha256-wT3acbIQj43GVFgyBl23jtFCv+LdNAfQfP1J/J5q+AY=";
        };
        dontUnpack = true;
        nativeBuildInputs = [ pkgs.pkg-config ];
        buildInputs = [ pkgs.hidapi pkgs.libusb1 ];
        buildPhase = ''
          $CC -o icesprog -x c "$src" $(pkg-config --cflags --libs hidapi-hidraw libusb-1.0)
        '';
        installPhase = ''
          install -Dm755 icesprog "$out/bin/icesprog"
        '';
      };
      hostTools = with pkgs; [
        gnumake gcc binutils bash gawk gnugrep gnused diffutils findutils file which
        gnutar gzip bzip2 xz unzip cpio curl wget rsync patch perl (python3.withPackages (ps: [ ps.pyserial ]))
        bison flex bc pkg-config ncurses util-linux verilator
        yosys nextpnr icestorm icesprog dtc genromfs squashfsTools lld tio
        cross cross.bintools
      ];
    in {
      devShells.${system}.default = pkgs.mkShell {
        packages = hostTools;
        CROSS = "riscv64-none-elf-";
        KIANV_RV32_LIBGCC = rv32Libgcc;
        KIANV_BUILDROOT_HOST_LIBS = pkgs.lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib pkgs.flex ];
        NIX_HARDENING_ENABLE = "";
      };

      packages.${system}.default = pkgs.buildFHSEnv {
        name = "kianv-angstrom";
        targetPkgs = _: hostTools;
        profile = ''
          export CROSS=riscv64-none-elf-
          export KIANV_RV32_LIBGCC=${rv32Libgcc}
          export NIX_HARDENING_ENABLE=
        '';
        runScript = pkgs.writeShellScript "kianv-shell" ''
          if [ "$#" -gt 0 ]; then
            exec "$@"
          fi
          exec bash --noprofile --norc -i
        '';
      };
    };
}

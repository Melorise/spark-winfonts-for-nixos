{
  description = "Windows fonts come from spark store";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    winfonts = {
      url = "file+https://mirrors.sdu.edu.cn/spark-store/amd64-store/others/winfonts/winfonts_1.4_all.deb";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      winfonts,
    }:
    let
      supportedSystems = [
        "aarch64-linux"
        "x86_64-linux"
      ];

      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;

      overlay = final: _prev: {
        spark-winfonts = final.callPackage (
          {
            lib,
            libarchive,
            stdenvNoCC,
          }:
          stdenvNoCC.mkDerivation {
            pname = "spark-winfonts";
            version = "1.4";

            src = winfonts;
            dontUnpack = true;

            nativeBuildInputs = [ libarchive ];

            installPhase = ''
              runHook preInstall

              sparkDebRoot="$TMPDIR/spark-winfonts-deb"
              sparkPayloadRoot="$TMPDIR/spark-winfonts-payload"
              mkdir -p "$sparkDebRoot" "$sparkPayloadRoot"

              bsdtar --extract --file "$src" --directory "$sparkDebRoot"

              sparkDataArchives=("$sparkDebRoot"/data.tar.*)
              if (( "''${#sparkDataArchives[@]}" != 1 )); then
                echo "expected exactly one data.tar.* member in $src" >&2
                exit 1
              fi

              bsdtar \
                --extract \
                --file "''${sparkDataArchives[0]}" \
                --directory "$sparkPayloadRoot"

              sparkFontSource="$sparkPayloadRoot/usr/share/fonts/truetype/winfonts"
              if [[ ! -d "$sparkFontSource" ]]; then
                echo "font directory not found: $sparkFontSource" >&2
                exit 1
              fi

              install -d "$out/share/fonts/truetype/spark-winfonts"
              cp -a "$sparkFontSource"/. "$out/share/fonts/truetype/spark-winfonts/"

              runHook postInstall
            '';

            meta = {
              description = "Windows TrueType, TrueType Collection, and legacy bitmap fonts";
              license = lib.licenses.unfree;
              platforms = lib.platforms.all;
            };
          }
        ) { };
      };
    in
    {
      overlays.default = overlay;

      packages = forAllSystems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            overlays = [ overlay ];
            config.allowUnfreePredicate =
              pkg: nixpkgs.lib.getName pkg == "spark-winfonts";
          };
        in
        {
          inherit (pkgs) spark-winfonts;
          default = pkgs.spark-winfonts;
        }
      );

      nixosModules.default =
        { pkgs, ... }:
        {
          nixpkgs.overlays = [ overlay ];
          fonts.packages = [ pkgs.spark-winfonts ];
        };

      checks = forAllSystems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            overlays = [ overlay ];
            config.allowUnfreePredicate =
              pkg: nixpkgs.lib.getName pkg == "spark-winfonts";
          };
        in
        {
          fontconfig = pkgs.runCommand "spark-winfonts-fontconfig-check" {
            nativeBuildInputs = [ pkgs.fontconfig ];
          } ''
            sparkFontRoot="${pkgs.spark-winfonts}/share/fonts/truetype/spark-winfonts"
            test -d "$sparkFontRoot"

            export FONTCONFIG_FILE="${pkgs.fontconfig.out}/etc/fonts/fonts.conf"
            export FONTCONFIG_PATH="${pkgs.fontconfig.out}/etc/fonts"
            export HOME="$TMPDIR/spark-winfonts-home"
            export XDG_CACHE_HOME="$TMPDIR/spark-winfonts-cache"
            mkdir -p "$HOME" "$XDG_CACHE_HOME"

            sparkScanned=0
            while IFS= read -r -d "" sparkFont; do
              fc-scan "$sparkFont" >/dev/null
              sparkScanned=$((sparkScanned + 1))
            done < <(
              find "$sparkFontRoot" -type f \
                \( -iname '*.ttf' -o -iname '*.ttc' \) \
                -print0
            )

            if (( sparkScanned == 0 )); then
              echo "no TTF or TTC fonts were found" >&2
              exit 1
            fi

            touch "$out"
          '';
        }
      );
    };
}

{
  description = "Oronix packages channel";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/39b5f66b5e5b20ccd09f8bb68dfb44126068fe94";
    wm-niri = {
      url = "github:Era-Nova/oronix/v0.5.11?dir=wm/oronix-wm-niri";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ self, nixpkgs, ... }:
    let
      system = "aarch64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      pkgsX86 = nixpkgs.legacyPackages.x86_64-linux;
      pkgsUnfree = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      lib = nixpkgs.lib;
      common = import ./lib/common.nix { inherit lib; };
      gpu = import ./lib/gpu.nix { inherit pkgs lib; };

      # Built in CI and served from the channel cache, so clients only substitute.
      substitutable = lib.mapAttrsRecursiveCond (as: !lib.isDerivation as) (
        _: drv: drv.overrideAttrs (_: { allowSubstitutes = true; })
      );

      built = substitutable {
        core = pkgs.buildEnv {
          name = "oronix-core";
          paths = common.mkCorePackages pkgs;
        };
        bases = import ./lib/bases.nix { inherit pkgs lib; };
        packages = {
          fonts-conf = import ./pkgs/fonts-conf.nix { inherit pkgs; };
          doctor = import ./pkgs/doctor { inherit pkgs lib; };
          gpu-tools = import ./pkgs/gpu-tools.nix { inherit pkgs lib; };
          ai-tools = import ./pkgs/ai-tools.nix { inherit pkgs lib; };
          wm-niri = inputs.wm-niri.packages.${system}.default;
          box64-wine = import ./pkgs/box64-wine.nix {
            inherit pkgs pkgsX86 lib;
            mesa = common.mkMesa pkgs;
          };
          steam-arm64 = import ./pkgs/steam-arm64.nix {
            inherit pkgs lib;
            mesa = common.mkMesa pkgs;
          };
        };
        gpu = gpu.drivers;
        gpu-sources = pkgs.linkFarmFromDrvs "oronix-gpu-sources" gpu.sources;
      };

      released = built // {
        # nixpkgs packages that templates install beside store items, substituted from cache.nixos.org.
        packages = built.packages // {
          inherit (pkgs)
            zenity
            mesa-demos
            llama-cpp-vulkan
            vim
            ;
          inherit (pkgs.kdePackages)
            kdialog
            kde-cli-tools
            kio-extras
            breeze-icons
            ;
          dejavu-fonts = pkgs.dejavu_fonts;
        };
      };

      # Store paths without string context: fetching the channel does not pull what it lists.
      outPath = drv: builtins.unsafeDiscardStringContext drv.outPath;

      store = import ./store.nix {
        inherit pkgs pkgsUnfree;
        inherit (released) packages;
      };
      # Unfree packages are not on any binary cache; clients build them from the listed derivation.
      storeItem =
        item:
        let
          unfree = lib.any (l: !(l.free or true)) (lib.toList (item.package.meta.license or [ ]));
        in
        {
          inherit (item) name description categories tags;
          inherit unfree;
          version = lib.getVersion item.package;
          out = outPath item.package;
        }
        // lib.optionalAttrs unfree { drv = builtins.unsafeDiscardStringContext item.package.drvPath; };

      templates = lib.mapAttrs (
        id: t:
        lib.foldl' (
          t: attr:
          assert lib.assertMsg (
            store.items ? ${attr} || released.packages ? ${attr}
          ) "template ${id}: no package ${attr}";
          t
        ) t t.packages
      ) (import ./templates.nix);

      mirrors =
        let
          m = import ./mirrors.nix;
          https = what: url: lib.assertMsg (lib.hasPrefix "https://" url) "${what}: ${url} is not https";
          known = what: id: lib.assertMsg (m.nix ? ${id}) "${what}: no mirror ${id}";
        in
        assert lib.all (x: x) (
          lib.mapAttrsToList (
            id: mirror:
            https "mirror ${id}" mirror.store
            && https "mirror ${id}" mirror.channels
            && (mirror ? backup -> known "mirror ${id} backup" mirror.backup)
          ) m.nix
          ++ map (https "github") m.github
          ++ lib.mapAttrsToList (lang: known "default for ${lang}") m.defaults
        );
        assert lib.assertMsg (m.defaults ? "*") "mirrors: no default for *";
        m;

      channelJson = builtins.toJSON {
        schemaVersion = 1;
        channel = "packages";
        seq = self.lastModified;
        inherit system;
        # Clients keep an instance on its base while an installed package runs on an older glibc.
        glibc = lib.versions.majorMinor pkgs.glibc.version;
      };

      # runCommand keeps the channel root input-addressed, so clients accept it only with the channel signature.
      channel = pkgs.runCommand "oronix-channel-packages" {
        inherit channelJson;
        outputsJson = builtins.toJSON (lib.mapAttrsRecursiveCond (as: !lib.isDerivation as) (_: outPath) released);
        storeJson = builtins.toJSON {
          inherit (store) categories;
          items = lib.mapAttrs (_: storeItem) store.items;
        };
        templatesJson = builtins.toJSON templates;
        compatJson = builtins.toJSON (import ./compat.nix);
        mirrorsJson = builtins.toJSON mirrors;
        gpuJson = builtins.toJSON (gpu.json released.gpu);
        passAsFile = [ "channelJson" "outputsJson" "storeJson" "templatesJson" "compatJson" "mirrorsJson" "gpuJson" ];
      } ''
        mkdir -p "$out"
        cp "$channelJsonPath" "$out/channel.json"
        cp "$outputsJsonPath" "$out/outputs.json"
        cp "$storeJsonPath" "$out/store.json"
        cp "$templatesJsonPath" "$out/templates.json"
        cp "$compatJsonPath" "$out/compat.json"
        cp "$mirrorsJsonPath" "$out/mirrors.json"
        cp "$gpuJsonPath" "$out/gpu.json"
      '';
    in
    {
      packages.${system} = {
        inherit channel;
        default = channel;
      };

      legacyPackages.${system} = released // {
        store = lib.mapAttrs (_: item: item.package) store.items;
      };

      checks.${system} =
        import ./checks.nix { inherit pkgs lib released; }
        # A template's packages share one profile, which rejects two packages providing the same file.
        // lib.mapAttrs' (
          id: t:
          lib.nameValuePair "template-${id}-profile" (
            pkgs.buildEnv {
              name = "oronix-template-${id}-profile";
              paths = map (a: store.items.${a}.package or released.packages.${a}) t.packages;
            }
          )
        ) templates;
    };
}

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

      # Built in CI and served from the channel cache, so clients only substitute.
      substitutable = drv: drv.overrideAttrs (_: { allowSubstitutes = true; });

      packages = {
        fonts-conf = import ./pkgs/fonts-conf.nix { inherit pkgs; };
        doctor = import ./pkgs/doctor { inherit pkgs lib; };
        gpu-tools = import ./pkgs/gpu-tools.nix { inherit pkgs lib; };
        ai-tools = import ./pkgs/ai-tools.nix { inherit pkgs lib; };
        wm-niri = inputs.wm-niri.packages.${system}.default;
        box64-wine = import ./pkgs/box64-wine.nix { inherit pkgs pkgsX86 lib; };
        steam-arm64 = import ./pkgs/steam-arm64.nix { inherit pkgs lib; };
      }
      // import ./pkgs/presets {
        inherit pkgs;
        inherit (packages)
          doctor
          gpu-tools
          ai-tools
          wm-niri
          box64-wine
          steam-arm64
          ;
      };

      released = lib.mapAttrsRecursiveCond (as: !lib.isDerivation as) (_: substitutable) {
        core = pkgs.buildEnv {
          name = "oronix-core";
          paths = common.mkCorePackages pkgs;
        };
        bases = import ./lib/bases.nix { inherit pkgs lib; };
        inherit packages;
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
        assert lib.assertMsg (released.packages ? ${t.package}) "template ${id}: no package ${t.package}";
        t
      ) (import ./templates.nix);

      channelJson = builtins.toJSON {
        schemaVersion = 1;
        channel = "packages";
        seq = self.lastModified;
        inherit system;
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
        passAsFile = [ "channelJson" "outputsJson" "storeJson" "templatesJson" "compatJson" ];
      } ''
        mkdir -p "$out"
        cp "$channelJsonPath" "$out/channel.json"
        cp "$outputsJsonPath" "$out/outputs.json"
        cp "$storeJsonPath" "$out/store.json"
        cp "$templatesJsonPath" "$out/templates.json"
        cp "$compatJsonPath" "$out/compat.json"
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

      checks.${system} = import ./checks.nix { inherit pkgs lib released; };
    };
}

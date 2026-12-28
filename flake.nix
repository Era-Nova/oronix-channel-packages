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
      pathsOf =
        attr:
        lib.mapAttrsRecursiveCond (as: !lib.isDerivation as) (
          _: drv: builtins.unsafeDiscardStringContext drv.${attr}
        ) released;

      channelJson = builtins.toJSON {
        schemaVersion = 1;
        channel = "packages";
        seq = self.lastModified;
        inherit system;
      };

      # runCommand keeps the channel root input-addressed, so clients accept it only with the channel signature.
      channel = pkgs.runCommand "oronix-channel-packages" {
        inherit channelJson;
        outputsJson = builtins.toJSON (pathsOf "outPath");
        derivationsJson = builtins.toJSON (pathsOf "drvPath");
        passAsFile = [ "channelJson" "outputsJson" "derivationsJson" ];
      } ''
        mkdir -p "$out"
        cp "$channelJsonPath" "$out/channel.json"
        cp "$outputsJsonPath" "$out/outputs.json"
        cp "$derivationsJsonPath" "$out/derivations.json"
      '';
    in
    {
      packages.${system} = {
        inherit channel;
        default = channel;
      };

      legacyPackages.${system} = released;

      checks.${system} = import ./checks.nix { inherit pkgs lib released; };
    };
}

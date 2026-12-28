{
  description = "Oronix packages channel";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/39b5f66b5e5b20ccd09f8bb68dfb44126068fe94";

  outputs =
    { self, nixpkgs }:
    let
      system = "aarch64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      lib = nixpkgs.lib;
      common = import ./lib/common.nix { inherit lib; };

      # Built in CI and served from the channel cache, so clients only substitute.
      substitutable = drv: drv.overrideAttrs (_: { allowSubstitutes = true; });

      released = lib.mapAttrsRecursiveCond (as: !lib.isDerivation as) (_: substitutable) {
        core = pkgs.buildEnv {
          name = "oronix-core";
          paths = common.mkCorePackages pkgs;
        };
        bases = import ./lib/bases.nix { inherit pkgs lib; };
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

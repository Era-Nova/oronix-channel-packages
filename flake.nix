{
  description = "Oronix packages channel";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/39b5f66b5e5b20ccd09f8bb68dfb44126068fe94";

  outputs =
    { self, nixpkgs }:
    let
      system = "aarch64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      lib = nixpkgs.lib;

      # Built in CI and served from the channel cache, so clients only substitute.
      substitutable = drv: drv.overrideAttrs (_: { allowSubstitutes = true; });

      core = substitutable (
        pkgs.buildEnv {
          name = "oronix-core";
          paths = with pkgs; [
            nix
            bashInteractive
            coreutils
            findutils
            gnugrep
            gnused
            gawk
            gzip
            which
            less
            gitMinimal
            openssh
            brotli
            cacert
            glibc.bin
          ];
        }
      );

      # Store paths without string context: fetching the channel does not pull what it lists.
      outputs = lib.mapAttrs (_: drv: builtins.unsafeDiscardStringContext drv.outPath) { inherit core; };
      derivations = lib.mapAttrs (_: drv: builtins.unsafeDiscardStringContext drv.drvPath) { inherit core; };

      channelJson = builtins.toJSON {
        schemaVersion = 1;
        channel = "packages";
        seq = self.lastModified;
        inherit system;
      };

      # runCommand keeps the channel root input-addressed, so clients accept it only with the channel signature.
      channel = pkgs.runCommand "oronix-channel-packages" {
        inherit channelJson;
        outputsJson = builtins.toJSON outputs;
        derivationsJson = builtins.toJSON derivations;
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
        inherit core channel;
        default = channel;
      };
    };
}

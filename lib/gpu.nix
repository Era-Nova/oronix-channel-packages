# Builds the drivers listed in gpu.nix: each version in gpu/drivers.json names a source file by url and
# sha256 and the member to take from it. The sources are store paths too, pushed to the channel cache with
# the builds, so a driver can be rebuilt after its upstream release is gone.
{ pkgs, lib }:
let
  drivers = import ../gpu.nix;
  versions = lib.importJSON ../gpu/drivers.json;

  # The library and ICD manifest names of each kind, shared with the ingest scripts.
  kinds = lib.importJSON ../gpu/kinds.json;

  source = side: pkgs.fetchurl { inherit (side) url sha256; };

  # Unpacks the source and copies the one file `path` names (a glob) to $member.
  takeMember = side: ''
    mkdir src && cd src
    unpackFile "$src"
    set -- ${side.path}
    [ "$#" = 1 ] && [ -f "$1" ] || { echo "${side.path} matches $# files: $*" >&2; exit 1; }
    member=$PWD/$1
    cd ..
  '';

  # The Android library at lib/<library>, without the build's RUNPATH; Android's linker loads it from the
  # store path.
  host =
    driver: v:
    pkgs.stdenvNoCC.mkDerivation {
      pname = "oronix-gpu-host-${driver.id}";
      inherit (v) version;
      src = source v.host;
      nativeBuildInputs = [
        pkgs.unzip
        pkgs.patchelf
      ];
      dontUnpack = true;
      dontFixup = true;
      installPhase = takeMember v.host + ''
        install -Dm644 "$member" "$out/lib/${kinds.${driver.kind}.library}"
        patchelf --remove-rpath "$out/lib/${kinds.${driver.kind}.library}"
        chmod 444 "$out/lib/${kinds.${driver.kind}.library}"
      '';
    };

  # The Linux ICD linked against this nixpkgs, with its manifest at share/vulkan/icd.d/<icd>.
  guest =
    driver: v:
    let
      kind = kinds.${driver.kind};
      manifest = builtins.toJSON {
        file_format_version = "1.0.0";
        ICD.api_version = v.vulkanApiVersion;
      };
    in
    pkgs.stdenv.mkDerivation {
      pname = "oronix-gpu-guest-${driver.id}";
      inherit (v) version;
      inherit manifest;
      src = source v.guest;
      nativeBuildInputs = [
        pkgs.unzip
        pkgs.jq
        pkgs.autoPatchelfHook
      ];
      # The libraries a guest driver may link against.
      buildInputs = with pkgs; [
        zlib
        zstd
        expat
        spirv-tools
        libdrm
        wayland
        libxcb
        libx11
        libxshmfence
        stdenv.cc.cc.lib
      ];
      dontUnpack = true;
      dontStrip = true;
      installPhase = takeMember v.guest + ''
        install -Dm755 "$member" "$out/lib/${kind.library}"
        # Some builds name SPIRV-Tools by its static library's soname; nixpkgs ships the shared one.
        patchelf --replace-needed libSPIRV-Tools.so libSPIRV-Tools-shared.so "$out/lib/${kind.library}"
        chmod 555 "$out/lib/${kind.library}"
        mkdir -p "$out/share/vulkan/icd.d"
        jq --arg lib "$out/lib/${kind.library}" '.ICD.library_path = $lib' <<<"$manifest" \
          > "$out/share/vulkan/icd.d/${kind.icd}"
      '';
    };

  ids = map (d: d.id) drivers;
  known = what: set: id: lib.assertMsg (set ? ${id}) "${what}: no ${id}";
  checked =
    lib.assertMsg (lib.length ids == lib.length (lib.unique ids)) "gpu.nix: duplicate driver id"
    && lib.all (d: known "driver ${d.id} kind" kinds d.kind && known "gpu.nix" versions d.id) drivers
    && lib.all (id: lib.assertMsg (lib.elem id ids) "drivers.json: no driver ${id} in gpu.nix") (
      lib.attrNames versions
    )
    && lib.all (
      d:
      lib.all (
        m:
        lib.assertMsg (lib.elem m.gpu [ "adreno" "mali" ]) "driver ${d.id}: unknown gpu ${m.gpu}"
        && lib.assertMsg (
          lib.all (k: lib.elem k [ "gpu" "models" "from" "to" "vendors" "env" "defaultHost" ]) (lib.attrNames m)
        ) "driver ${d.id}: unknown match field"
      ) d.match
    ) drivers;

  built = lib.listToAttrs (
    map (
      d:
      lib.nameValuePair d.id (
        lib.listToAttrs (
          map (
            v:
            lib.nameValuePair v.version (
              lib.optionalAttrs (v ? host) { host = host d v; }
              // lib.optionalAttrs (v ? guest) { guest = guest d v; }
            )
          ) versions.${d.id}
        )
      )
    ) drivers
  );

  outPath = drv: builtins.unsafeDiscardStringContext drv.outPath;
in
assert checked;
{
  drivers = built;

  # Built source files, pushed to the cache so the drivers stay rebuildable.
  sources = lib.concatMap (
    d: lib.concatMap (v: map (side: source v.${side}) (lib.filter (s: v ? ${s}) [ "host" "guest" ])) versions.${d.id}
  ) drivers;

  # gpu.json for the driver builds the channel publishes, so it lists exactly the paths it pushes.
  json = published: {
    drivers = map (
      d:
      d
      // {
        versions = map (
          v:
          {
            inherit (v) version date vulkanApiVersion;
          }
          // lib.optionalAttrs (v ? host) {
            host = {
              out = outPath published.${d.id}.${v.version}.host;
              inherit (v.host) minApi;
            };
          }
          // lib.optionalAttrs (v ? guest) { guest.out = outPath published.${d.id}.${v.version}.guest; }
        ) versions.${d.id};
      }
    ) drivers;
  };
}

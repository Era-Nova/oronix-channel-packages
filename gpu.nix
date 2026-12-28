# GPU drivers and the device rules that choose them. Each driver version is a store path built
# from a verified driver ZIP; gpu.json in the channel root lists them with the rules.
{ pkgs, lib }:
let
  json = name: lib.importJSON (./gpu + "/${name}.json");
  families = json "families";
  quirks = json "quirks";
  devices = json "devices";
  lines = json "lines";
  drivers = json "drivers";

  storeName = s: lib.replaceStrings [ "/" ] [ "-" ] s;

  # The Android library, as lib/<hostLibPrefix>.so; Android's linker loads it from the store path.
  host =
    line: family: v:
    pkgs.runCommand "oronix-gpu-host-${storeName line}-${v.version}"
      {
        src = pkgs.fetchurl { inherit (v.host) url sha256; };
        nativeBuildInputs = [ pkgs.unzip ];
      }
      ''
        unzip -q "$src" 'host/*'
        set -- host/*.so
        [ "$#" = 1 ] || { echo "expected one host library, found: $*" >&2; exit 1; }
        install -Dm444 "$1" "$out/lib/${family.hostLibPrefix}.so"
      '';

  # The Linux ICD, linked against this nixpkgs, with its manifest at share/vulkan/icd.d/<icdFileName>.
  guest =
    line: family: v:
    pkgs.stdenv.mkDerivation {
      pname = "oronix-gpu-guest-${storeName line}";
      inherit (v) version;
      src = pkgs.fetchurl { inherit (v.guest) url sha256; };
      nativeBuildInputs = [
        pkgs.unzip
        pkgs.jq
        pkgs.autoPatchelfHook
      ];
      # The libraries gpu/scripts/common.py allows guest drivers to depend on.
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
      unpackPhase = ''unzip -q "$src" 'guest/*' '';
      dontStrip = true;
      installPhase = ''
        install -Dm555 guest/lib/${family.guestLibName} "$out/lib/${family.guestLibName}"
        mkdir -p "$out/share/vulkan/icd.d"
        jq --arg lib "$out/lib/${family.guestLibName}" '.ICD.library_path = $lib' guest/icd.json \
          > "$out/share/vulkan/icd.d/${family.icdFileName}"
      '';
    };

  known =
    what: set: id:
    lib.assertMsg (set ? ${id}) "${what}: no ${id}";
  checked = lib.all (x: x) (
    lib.mapAttrsToList (
      id: l:
      known "line ${id} family" families l.family
      && lib.all (known "line ${id} quirk" quirks) l.quirks
      && lib.all (known "line ${id} fallback" lines) l.fallbackLines
    ) lines
    ++ lib.mapAttrsToList (id: _: known "drivers" lines id) drivers
    ++ map (
      r:
      (r ? line -> known "device rule ${r.id} line" lines r.line)
      && lib.all (known "device rule ${r.id} quirk" quirks) (r.quirks or [ ])
    ) devices.deviceRules
  );

  built = lib.mapAttrs (
    line: versions:
    let
      family = families.${lines.${line}.family};
    in
    lib.listToAttrs (
      map (
        v:
        lib.nameValuePair v.version (
          lib.optionalAttrs (v ? host) { host = host line family v; }
          // lib.optionalAttrs (v ? guest) { guest = guest line family v; }
        )
      ) versions
    )
  ) drivers;

  outPath = drv: builtins.unsafeDiscardStringContext drv.outPath;

  # Newest first; the first version is the one a client installs.
  versionsOf =
    line:
    map (
      v:
      {
        inherit (v)
          version
          date
          vulkanApiVersion
          minHostVersionCode
          ;
      }
      // lib.optionalAttrs (v ? host) {
        host = {
          out = outPath built.${line}.${v.version}.host;
          inherit (v.host) minApi needsLibHardware;
        };
      }
      // lib.optionalAttrs (v ? guest) { guest.out = outPath built.${line}.${v.version}.guest; }
    ) (drivers.${line} or [ ]);
in
assert checked;
{
  drivers = built;

  json = {
    inherit (devices) adrenoRegex;
    deviceRules = map (r: removeAttrs r [ "chips" ]) devices.deviceRules;
    inherit families quirks;
    lines = lib.mapAttrs (
      id: l:
      removeAttrs l [
        "activeRecipe"
        "fallbackRecipes"
        "hostNote"
      ]
      // {
        versions = versionsOf id;
      }
    ) lines;
  };
}

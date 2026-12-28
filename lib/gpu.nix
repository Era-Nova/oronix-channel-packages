# Builds the drivers listed in gpu.nix from the versions in gpu/drivers.json. A host side, and a guest side
# taken from a release, name a source file by url and sha256 and the member to take from it; a guest side
# built here names the Mesa commit, the upstream patch sets and the gpu/patches files it is built from. The
# sources are store paths too, pushed to the channel cache with the builds, so a driver can be rebuilt after
# its upstream release or repository is gone.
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

  # A guest library from a release: the Linux ICD linked against this nixpkgs, with its manifest at
  # share/vulkan/icd.d/<icd>.
  releaseGuest =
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

  mesaSource =
    mesa:
    pkgs.fetchFromGitLab {
      name = "mesa-${mesa.rev}";
      domain = "gitlab.freedesktop.org";
      owner = "mesa";
      repo = "mesa";
      inherit (mesa) rev hash;
    };

  # The directories of an upstream patch set, checked out without the rest of its repository.
  upstreamSource =
    up:
    pkgs.fetchgit {
      inherit (up) url rev hash;
      sparseCheckout = lib.unique (map dirOf up.paths);
    };

  # Mesa options of each kind: the Vulkan driver alone, for the guest's X11 and Wayland, without gallium.
  # PanVK compiles its OpenCL kernels at build time, so it builds Mesa's CLC compiler with LLVM; the
  # library itself does not link LLVM.
  mesonFlagsByKind = {
    panvk = [
      "-Dvulkan-drivers=panfrost"
      "-Dpanfrost-kmds=kbase"
      "-Dpanfrost-rust=false"
      "-Dmesa-clc=enabled"
      "-Dprecomp-compiler=enabled"
      "-Dinstall-mesa-clc=false"
      "-Dinstall-precomp-compiler=false"
      "-Dllvm=enabled"
      "-Dspirv-tools=enabled"
      "-Dzstd=disabled"
    ];
    turnip = [
      "-Dvulkan-drivers=freedreno"
      "-Dfreedreno-kmds=kgsl"
      "-Dllvm=disabled"
    ];
  };

  # A guest library built from nixpkgs' Mesa at the version's commit with its patches. Mesa installs the
  # library at lib/<library> and its manifest, with the library's store path, at share/vulkan/icd.d/<icd>.
  mesaGuest =
    driver: v:
    pkgs.mesa.overrideAttrs {
      pname = "oronix-gpu-guest-${driver.id}";
      inherit (v) version;
      src = mesaSource v.guest.mesa;
      # Upstream patch sets go first, each listed path (a glob) in order, then the gpu/patches files.
      prePatch = lib.concatMapStrings (
        up:
        lib.concatMapStrings (path: ''
          for p in ${upstreamSource up}/${path}; do
            patch -p1 -F0 -i "$p"
          done
        '') up.paths
      ) v.guest.upstream;
      patches = map (p: ../gpu/patches + "/${p}") v.guest.patches;
      patchFlags = [
        "-p1"
        "-F0"
      ];
      # PanVK's CLC compiler takes clang's libraries and headers from nixpkgs' clang, not from LLVM's libdir.
      postPatch = ''
        patchShebangs .
      '' + lib.optionalString (driver.kind == "panvk") ''
        substituteInPlace meson.build --replace-fail \
          "llvm_libdir = dep_llvm.get_variable(cmake : 'LLVM_LIBRARY_DIR', configtool: 'libdir')" \
          "llvm_libdir = '${lib.getLib pkgs.llvmPackages.clang-unwrapped}/lib'"
      '';
      mesonBuildType = "release";
      mesonAutoFeatures = "auto";
      mesonFlags = [
        "-Db_ndebug=true"
        "-Dplatforms=x11,wayland"
        "-Dgallium-drivers="
        "-Dvulkan-layers="
        "-Dxlib-lease=disabled"
        "-Degl=disabled"
        "-Dgles1=disabled"
        "-Dgles2=disabled"
        "-Dopengl=false"
        "-Dglx=disabled"
        "-Dglvnd=disabled"
        "-Dgbm=disabled"
        "-Dgallium-rusticl=false"
        "-Dteflon=false"
        "-Dlibunwind=disabled"
        "-Dvalgrind=disabled"
      ]
      ++ mesonFlagsByKind.${driver.kind};
      outputs = [ "out" ];
      postInstall = "";
      postFixup = "";
    };

  guest = driver: v: if v.guest ? mesa then mesaGuest driver v else releaseGuest driver v;

  # The files a version is built from.
  sourcesOf =
    v:
    lib.optional (v ? host) (source v.host)
    ++ lib.optionals (v ? guest) (
      if v.guest ? mesa then
        [ (mesaSource v.guest.mesa) ] ++ map upstreamSource v.guest.upstream
      else
        [ (source v.guest) ]
    );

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
  sources = lib.unique (lib.concatMap (d: lib.concatMap sourcesOf versions.${d.id}) drivers);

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

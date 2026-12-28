# oronix-channel-packages

The Oronix packages channel. CI builds the channel for `aarch64-linux` and pushes it to the
self-signed Cachix cache `oronix-channel-packages`.

Public signing key:

```
oronix-channel-packages.cachix.org-1:Kh+eXrNUup8YnJEG3eH+rZvBWPdVfy2NkOmmUH67UWM=
```

## Pointer

The `pointer` branch holds one file per system with the store path of the latest channel root:

```
https://raw.githubusercontent.com/Era-Nova/oronix-channel-packages/pointer/aarch64-linux
```

CI updates it after the channel has been pushed and fetched back with only the channel and
cache.nixos.org keys trusted. The pointer is not signed; the client trusts the root only through
its signature and rejects older `seq` values.

## Following nixpkgs

A daily run moves the `nixpkgs` pin forward to the newest revision the
[nixpkgs index channel](https://github.com/Era-Nova/oronix-channel-nixpkgs-index) has published, then
builds, publishes and commits it like any push. Clients that follow the index therefore install
packages no older than the bases.

## Layout of the channel root

```
channel.json    { schemaVersion, channel, seq, system, glibc }
outputs.json    attribute → store path, fetched separately from the channel
store.json      featured store items (store.nix) with categories
templates.json  instance templates (templates.nix)
compat.json     app compatibility rules (compat.nix)
mirrors.json    Nix mirrors, GitHub accelerators and default mirrors (mirrors.nix); the app ships the copy built at release
gpu.json        GPU drivers with the GPUs they support and their versions (gpu.nix, gpu/drivers.json)
```

`glibc` is the `major.minor` glibc of the pinned nixpkgs. A client keeps an instance on its current
base while an installed package runs on an older glibc, since the base's graphics driver is loaded
into that package's programs.

Store items and templates are keyed by their attribute name. A store item carries its store
path; an unfree item also carries its `.drv`, since no binary cache serves it and the client
builds it locally without evaluation. A template lists the packages it installs by attribute
name, each a store item or an attribute under `packages` in `outputs.json`; the client installs
them as separate profile elements.

Attributes in `outputs.json`:

```
core                     the environment the seed installs; every base includes it
bases.cli.{runtime,config}
bases.desktop.{runtime,config,fonts-conf,opengl-driver}
packages.<name>          Oronix packages, and the nixpkgs packages templates install
gpu.<driver>.<version>.{host,guest}   GPU driver builds (see below)
gpu-sources              the sources the GPU drivers are built from
```

`packages.wm-niri` is built from `wm/oronix-wm-niri` of the Oronix release pinned in `flake.lock`;
`nix flake update wm-niri` moves it to a newer release.

The root is input-addressed, so a client accepts it only with the channel signature.

## GPU drivers

`gpu.nix` lists the drivers in probe order. Each declares its `kind` (`turnip` or `panvk`) and a
`match` table of the GPUs it supports; the fields are described at the top of the file. A client
probes the GPU, offers the first matching driver that has a host build for the host side and
likewise for the guest side, and lets the user choose any other. A GPU no driver matches has none.

`gpu/drivers.json` holds the versions of each driver, newest first, at most three. A side taken from
a release names its source archive by `url` and `sha256` and the library inside it by `path`. A guest
side built from a `build` recipe names its sources instead: the Mesa commit (`mesa`), the upstream
patch sets (`upstream`, each a repository `rev` and the patch `paths` applied in order) and the files
under `gpu/patches` (`patches`). `lib/gpu.nix` builds each side into a store path served from the
channel cache:

```
host    <out>/lib/<library>                Android library the compositor loads
guest   <out>/share/vulkan/icd.d/<icd>     Vulkan ICD manifest naming <out>/lib/<library>
```

`<library>` and `<icd>` come from the kind (`gpu/kinds.json`). The guest library is linked against
the channel's nixpkgs, so its dependencies and glibc are its own closure; a guest built from sources
is nixpkgs' Mesa with only that Vulkan driver. `gpu-sources` holds the source archives, Mesa trees
and patch sets, so the cache can rebuild a driver after its upstream release or repository is gone. In
`gpu.json` each driver carries its `versions`, each with `version`, `date`, `vulkanApiVersion` and
the store paths of the sides it provides (`host` also carries `minApi`).

### How drivers get in

Each file in `gpu/recipes/` names where a driver's builds come from:

- `ingest` recipes follow an upstream repository's GitHub releases. The daily
  [GPU ingest](.github/workflows/gpu-ingest.yml) run sorts new release assets into the recipe's
  drivers, checks the library in each (16 KiB `PT_LOAD` alignment, allowed host `DT_NEEDED`, symbol
  versions, entry points, `.rodata` markers) and records the upstream asset in `drivers.json`. A tag
  that fails the checks is reported in the run and tried again the next day.
- `build` recipes are Mesa builds from a pinned commit (`mesaCommit`, `mesaHash`), upstream patch
  sets (`upstream`) and `gpu/patches` files (`patches` for both sides, `guestPatches` for the guest).
  [GPU build Mesa driver](.github/workflows/gpu-build-mesa.yml), run by hand, builds the host
  library with the NDK, records the version with its guest sources, builds the guest with Nix, and
  only then publishes the host archive as a release of this repository and commits the version.
  The hashes are Nix SRI hashes, set when a commit or `rev` changes (the `got:` line of a failed
  build gives the new one). The ingest run also opens an issue when a build recipe's upstream moves.

Both commit `drivers.json` to `main` and start the publish workflow.
[GPU checks](.github/workflows/gpu-check.yml) runs the tool tests.

To withdraw a version, delete it from `drivers.json`. To stop following an upstream, set the
recipe's `lifecycle` to anything but `active`.

## Contributing packages

Packages wrap upstream nixpkgs (scripts, configuration, `buildEnv`, path patching) and do not
rebuild upstream packages, so their dependencies come from cache.nixos.org.

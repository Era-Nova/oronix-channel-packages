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
gpu.json        GPU device rules, driver families, lines and their driver versions (gpu/, gpu.nix)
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
gpu.<line>.<version>.{host,guest}   GPU driver builds (see below)
```

`packages.wm-niri` is built from `wm/oronix-wm-niri` of the Oronix release pinned in `flake.lock`;
`nix flake update wm-niri` moves it to a newer release.

The root is input-addressed, so a client accepts it only with the channel signature.

## GPU drivers

`gpu/` holds the data `gpu.json` is built from: `families.json`, `lines.json`, `quirks.json`,
`devices.json` (device rules, first match wins) and `drivers.json`, the versions of each driver line
with the verified driver ZIP each is built from. `faults.json` only feeds the compatibility docs.

A driver version is a store path, served from the channel cache like any package:

```
host    <out>/lib/<family.hostLibPrefix>.so                Android library the compositor loads
guest   <out>/share/vulkan/icd.d/<family.icdFileName>      Vulkan ICD manifest naming <out>/lib/<family.guestLibName>
```

The guest library is linked against the channel's nixpkgs, so its dependencies and glibc are its
own closure. In `gpu.json` each line lists its versions newest first under `versions`, each with
`version`, `date`, `vulkanApiVersion`, `minHostVersionCode` and the `host` and/or `guest` it provides
(`host` also carries `minApi` and `needsLibHardware`). Removing a version from `drivers.json`
withdraws it. `outputs.json` lists the same store paths under `gpu.<line>.<version>.{host,guest}`.

Device rules are matched in order and the first match wins; `unsupported` rules come before
`recommend` rules. `manufacturers`, `requireOneUi` and `kernelDevicesPresent` must all hold; the
hardware predicates (`rendererRegex`, `adrenoExact`, `adrenoRange`, `socPrefixes`) match if any of
them does, or only if all do with `allOf`. `gpu/scripts/match_device.py` is the reference matcher
and `gpu/tests/device_fixtures.json` its golden cases. The compatibility tables in `gpu/docs/` are
generated from the same files by `gpu/scripts/gen_compat_docs.py`.

### How drivers get in

Each file in `gpu/recipes/` names where a driver line's builds come from:

- `ingest` recipes follow an upstream repository's GitHub releases. The daily
  [GPU ingest](.github/workflows/gpu-ingest.yml) run classifies new release assets, repacks each
  side into a driver ZIP, checks its ELF (16 KiB `PT_LOAD` alignment, allowed `DT_NEEDED`, symbol
  versions, entry points, required `.rodata` markers), publishes the ZIPs as a release of this
  repository and records the version in `drivers.json`. A tag that fails the checks is reported in
  the run and tried again the next day.
- `build` recipes are Mesa builds from a pinned commit and patches, run by hand with
  [GPU build Mesa driver](.github/workflows/gpu-build-mesa.yml); they are recorded the same way. The
  ingest run also opens an issue when a build recipe's upstream moves.

Both commit `drivers.json` to `main` and start the publish workflow. `gpu/scripts/check_rules.py`
checks what gpu.nix cannot (GPU environment variables against the allowlist, regexes, rule order,
recipe and driver fields); [GPU checks](.github/workflows/gpu-check.yml) runs it with the unit tests.

To withdraw a version, delete it from `drivers.json`. To stop following an upstream, set the
recipe's `lifecycle` to anything but `active`.

## Contributing packages

Packages wrap upstream nixpkgs (scripts, configuration, `buildEnv`, path patching) and do not
rebuild upstream packages, so their dependencies come from cache.nixos.org.

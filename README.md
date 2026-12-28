# oronix-channel-packages

The Oronix packages channel. CI builds the channel for `aarch64-linux` and pushes it to the
self-signed Cachix cache `oronix-channel-packages`.

Public signing key:

```
oronix-channel-packages.cachix.org-1:Kh+eXrNUup8YnJEG3eH+rZvBWPdVfy2NkOmmUH67UWM=
```

## Layout of the channel root

```
channel.json      { schemaVersion, channel, seq, system }
outputs.json      attribute → store path, fetched separately from the channel
derivations.json  attribute → .drv, for building locally without evaluation
```

The root is input-addressed, so a client accepts it only with the channel signature.

## Contributing packages

Packages wrap upstream nixpkgs (scripts, configuration, `buildEnv`, path patching) and do not
rebuild upstream packages, so their dependencies come from cache.nixos.org.

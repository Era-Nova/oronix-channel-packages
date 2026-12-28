# Turnip Mesa KGSL Fallback Patches

Minimal patchset of the escape-hatch recipe [`gpu/recipes/turnip-mesa-fallback.json`](../../recipes/turnip-mesa-fallback.json), built directly from mainline Mesa.

## `0001-kgsl-drm-node.patch`

- **Source & License**: Derived from `The412Banner/Banners-Turnip` (`patches/linux/kgsl-drm-node.patch`, MIT).
- **Purpose**: Exposes `/dev/kgsl-3d0`'s char device major/minor via `VK_EXT_physical_device_drm` so Wayland dmabuf feedback and WSI agree on a main device when running Linux glibc Turnip on unrooted Android kernels.
- **Note**: Listed in `build.guestPatches`, so `lib/gpu.nix` applies it to the Guest Linux glibc build only (Android Bionic Host builds do not need it).

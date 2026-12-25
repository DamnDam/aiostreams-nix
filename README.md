# aiostreams-nix

Nix flake for the [AIOStreams desktop app](https://github.com/Viren070/AIOStreams/blob/main/packages/desktop/README.md),
Viren070's native window for the AIOStreams addon, playing through mpv.

Upstream ships the Linux builds as [sharun](https://github.com/pkgforge-dev/Anylinux-AppImages)
AppImages that bundle their own glibc, GTK, WebKitGTK and libmpv. The package
just extracts the AppImage into the store and wraps the extracted `AppRun` in a
tiny launcher: no FHS chroot, no outer bubblewrap. The launcher runs WebKitGTK's
web process unsandboxed (`WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1`),
because WebKit's sandbox builds a minimal rootfs that never sees NixOS's paths
(`/run/opengl-driver`, `/nix/store`), leaving the window black. Without
`$APPIMAGE` set, the app reports itself "not properly installed" and turns its
Velopack self-updater off — the Nix package is the only update path.

Currently only `x86_64-linux` is provided: the pinned `desktop-v0.33.0` release
ships only the x64 AppImage (upstream's arm64 build failed on a transient 503
while fetching libmpv). The flake grows `aarch64-linux` automatically once the
updater records that release's arm64 digest, or a later release ships both.

## Usage

### Flake input

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    aiostreams.url = "github:DamnDam/aiostreams-nix";
    aiostreams.inputs.nixpkgs.follows = "nixpkgs";
  };
}
```

### NixOS

```nix
{ inputs, pkgs, ... }:
{
  environment.systemPackages = [
    inputs.aiostreams.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
```

### NixOS via overlay

```nix
{ inputs, ... }:
{
  nixpkgs.overlays = [ inputs.aiostreams.overlays.default ];
  environment.systemPackages = [ pkgs.aiostreams ];
}
```

### Ad-hoc run

```bash
nix run github:DamnDam/aiostreams-nix
```

## Updating

Update to the newest complete desktop release:

```bash
./scripts/update.sh
```

Pin a specific desktop release explicitly:

```bash
./scripts/update.sh 0.33.0
```

Upstream attaches the Linux AppImages to `desktop-v*` releases and GitHub
records each asset's SHA-256 in the release API. The updater walks the releases
newest-first, pins the newest release carrying **both** AppImages (a release's
assets can lag its tag while its build is still running), and never moves to an
older release than the current pin. When a pinned release later gains the
arm64 AppImage it was missing, the next run refreshes the digest set without a
version bump.

## Automatic updates

GitHub Actions checks upstream daily, rebuilds the package, verifies the
desktop entry, icon and pinned version, then commits and pushes the bump. The
wrapper itself is never executed on the runner.

Consumers remain pinned by their own `flake.lock`. Update a consumer with:

```bash
nix flake update aiostreams
```

## License

The packaging code is licensed under the MIT License. AIOStreams, including the
desktop app, is licensed under AGPL-3.0-only.

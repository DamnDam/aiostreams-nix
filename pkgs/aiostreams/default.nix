{
  appimageTools,
  fetchurl,
  lib,
  stdenv,
  symlinkJoin,
  writeShellScriptBin,
}:

let
  versionData = builtins.fromJSON (builtins.readFile ./version.json);

  assetMap = {
    "x86_64-linux" = "aiostreams-desktop-linux-x64.AppImage";
    "aarch64-linux" = "aiostreams-desktop-linux-arm64.AppImage";
  };

  asset =
    assetMap.${stdenv.hostPlatform.system}
      or (throw "No AppImage for system: ${stdenv.hostPlatform.system}");

  hash =
    versionData.hashes.${stdenv.hostPlatform.system}
      or (throw "No hash for system: ${stdenv.hostPlatform.system}; ${asset} is not pinned yet");

  version = versionData.version;

  # The AppImage attached to the desktop-v* release on
  # https://github.com/Viren070/AIOStreams/releases.
  src = fetchurl {
    url = "https://github.com/Viren070/AIOStreams/releases/download/desktop-v${version}/${asset}";
    inherit hash;
  };

  # Sharun-built AppImage: it bundles its own glibc, GTK, WebKitGTK, libmpv and
  # everything else it loads, so the extracted tree runs without an FHS
  # chroot. Executing the extracted AppRun directly also keeps WebKitGTK's own
  # bubblewrap sandbox functional, and leaves Velopack's self-updater off:
  # without $APPIMAGE set the app reports itself "not properly installed" and
  # disables updates, so the Nix package stays the only update path.
  contents = appimageTools.extract {
    pname = "aiostreams-desktop";
    inherit version src;
  };

  aiostreams = writeShellScriptBin "aiostreams" ''
    # WebKitGTK's bubblewrap sandbox builds a minimal rootfs that never sees
    # NixOS's paths (/run/opengl-driver, /nix/store), so the sandboxed web
    # process can't reach the GPU drivers and the window paints black.
    # Without its sandbox the bundled stack reaches the host drivers normally.
    export WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1
    exec ${contents}/AppRun "$@"
  '';

  id = "io.github.viren070.aiostreams";
in
symlinkJoin {
  name = "aiostreams-${version}";
  paths = [ aiostreams ];

  postBuild = ''
    install -Dm444 ${contents}/${id}.desktop "$out/share/applications/aiostreams.desktop"
    # The bundled desktop entry names upstream's binary; point it at ours.
    sed -i 's|^Exec=aiostreams-desktop %u$|Exec=aiostreams %u|' \
      "$out/share/applications/aiostreams.desktop"
    if grep -qE '^Exec=aiostreams-desktop' "$out/share/applications/aiostreams.desktop" \
      || ! grep -q '^Exec=aiostreams %u$' "$out/share/applications/aiostreams.desktop"; then
      echo "aiostreams.desktop: unexpected Exec line, update the rewrite above" >&2
      exit 1
    fi

    install -Dm444 ${contents}/${id}.png \
      "$out/share/icons/hicolor/512x512/apps/${id}.png"
  '';

  meta = {
    description = "AIOStreams in a native window, playing through mpv";
    homepage = "https://github.com/Viren070/AIOStreams";
    downloadPage = "https://github.com/Viren070/AIOStreams/releases";
    license = lib.licenses.agpl3Only;
    platforms = builtins.attrNames versionData.hashes;
    mainProgram = "aiostreams";
  };
}

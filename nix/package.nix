# Arke from its release tarball, its programs patched to find their libraries in the Nix store.
# `source` is one channel's entry of sources.json: { version, tag, hashes.<arch> }.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  libxkbcommon,
  libxcb,
  wayland,
  vulkan-loader,
  libGL,
  gst_all_1,
  source,
}:

let
  cpu = stdenv.hostPlatform.parsed.cpu.name;
in
stdenv.mkDerivation {
  pname = "arke";
  inherit (source) version;

  src = fetchurl {
    url = "https://github.com/Koimsurai/Arke/releases/download/${source.tag}/arke-${source.version}-linux-${cpu}.tar.gz";
    hash = source.hashes.${cpu} or (throw "Arke ${source.version} has no tarball for ${cpu}");
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  # What the programs link to: Arke itself, and Quick Look's video player (GStreamer).
  buildInputs = [
    stdenv.cc.cc.lib
    libxkbcommon
    libxcb
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
  ];

  # What Arke loads when it runs: Wayland, Vulkan, and EGL where Vulkan is missing.
  runtimeDependencies = [
    wayland
    vulkan-loader
    libGL
  ];

  sourceRoot = "arke.app";
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r bin share $out/
    # Quick Look's video player finds GStreamer's plugins through this.
    wrapProgram $out/bin/arke-video-host \
      --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : "${
        lib.makeSearchPathOutput "lib" "lib/gstreamer-1.0" [
          gst_all_1.gst-plugins-base
          gst_all_1.gst-plugins-good
          gst_all_1.gst-libav
        ]
      }"
    runHook postInstall
  '';

  meta = {
    description = "A file manager that never freezes";
    homepage = "https://github.com/Koimsurai/Arke";
    license = lib.licenses.agpl3Only;
    mainProgram = "arke";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}

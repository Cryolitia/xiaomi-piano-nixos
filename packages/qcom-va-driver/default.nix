{
  lib,
  stdenv,
  fetchFromGitHub,
  meson,
  ninja,
  pkg-config,
  glslang,
  libdrm,
  libgbm,
  libglvnd,
  libva,
  vulkan-headers,
  vulkan-loader,
}:

stdenv.mkDerivation {
  pname = "qcom-va-driver";
  version = "1.1.1-unstable-2026-10-28";

  src = fetchFromGitHub {
    owner = "radxa-pkg";
    repo = "qcom-va-driver";
    rev = "0980a1decf26d34c9aa71cd0a4a0d25703a7a17f";
    hash = "sha256-jBqsPU/xReoQLyI01N83w848nNj+87w0ol5ESNUwI9E=";
  };

  patches = [
    ./upstream-patches/df0e5868a7fec9df368c4f6564b8b0f53a1f8e74.patch
    ./upstream-patches/3678973b687be0fcbcdd1f0ccf9594eae2a85af6.patch
    ./upstream-patches/f5f179d9c770390e1afc7aca3d5808a996a7bc4f.patch
    ./upstream-patches/ffc9c6d19e5deeb9211c41919cc60eb515d27ecc.patch
    ./upstream-patches/f31c431bff6fcfc3ee0be172f0ce52e4b0c86f7e.patch
    ./upstream-patches/0ae06b5aba950694c04f00f7ef79cab4b50599cd.patch
    ./prefer-cpu-small-linear-decode-copies.patch
  ];

  strictDeps = true;

  nativeBuildInputs = [
    meson
    ninja
    pkg-config
    glslang
  ];

  buildInputs = [
    libdrm
    libgbm
    libglvnd
    libva
    vulkan-headers
    vulkan-loader
  ];

  mesonFlags = [
    (lib.mesonOption "gpu_copy" "enabled")
    (lib.mesonOption "cdsp_vpp" "disabled")
    (lib.mesonOption "vulkan_vpp" "enabled")
    (lib.mesonBool "v4l2_symlink" false)
  ];

  doCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;

  meta = {
    description = "VA-API driver for Qualcomm Iris video codecs";
    homepage = "https://github.com/radxa-pkg/qcom-va-driver";
    license = lib.licenses.mit;
    platforms = [ "aarch64-linux" ];
  };
}

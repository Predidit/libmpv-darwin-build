{
  pkgs ? import ../../utils/default/pkgs.nix,
  os ? import ../../utils/default/os.nix,
  arch ? pkgs.callPackage ../../utils/default/arch.nix { },
}:

let
  name = "libplacebo";
  packagesLock = import ../../../packages.lock.nix;
  packageLock = packagesLock.${name};
  inherit (packageLock) version;

  callPackage = pkgs.lib.callPackageWith { inherit pkgs os arch; };
  nativeFile = callPackage ../../utils/native-file/default.nix { };
  crossFile = callPackage ../../utils/cross-file/default.nix { };

  nativeBuildInputs = [
    pkgs.meson
    pkgs.ninja
    pkgs.pkg-config
    pkgs.python3
  ];

  pname = import ../../utils/name/package.nix name;
  src = callPackage ../../utils/fetch-tarball/default.nix {
    name = "${pname}-source-${version}";
    inherit (packageLock) url sha256;
  };

  # 3rdparty submodules are empty in GitHub archive tarballs.
  submodule = key: callPackage ../../utils/fetch-tarball/default.nix {
    name = "${pname}-submodule-${key}-${packagesLock.${key}.version}";
    inherit (packagesLock.${key}) url sha256;
  };

  patchedSource = pkgs.runCommand "${pname}-patched-source-${version}" { } ''
    cp -r ${src} src
    chmod -R 777 src

    rm -rf src/3rdparty/jinja src/3rdparty/markupsafe src/3rdparty/fast_float src/3rdparty/Vulkan-Headers
    cp -r ${submodule "jinja"} src/3rdparty/jinja
    cp -r ${submodule "markupsafe"} src/3rdparty/markupsafe
    cp -r ${submodule "fast_float"} src/3rdparty/fast_float
    cp -r ${submodule "vulkan-headers"} src/3rdparty/Vulkan-Headers

    cp -r src $out
  '';

  fixedSource = callPackage ../../utils/patch-shebangs/default.nix {
    name = "${pname}-fixed-source-${version}";
    src = patchedSource;
    inherit nativeBuildInputs;
  };
in

pkgs.stdenvNoCC.mkDerivation {
  name = "${pname}-${os}-${arch}-${version}";
  pname = pname;
  inherit version;
  src = fixedSource;
  dontUnpack = true;
  enableParallelBuilding = true;
  inherit nativeBuildInputs;
  configurePhase = ''
    meson setup build $src \
      --native-file ${nativeFile} \
      --cross-file ${crossFile} \
      --prefix=$out \
      --libdir=lib \
      -Ddefault_library=static \
      -Dvulkan=disabled \
      -Dopengl=disabled \
      -Dd3d11=disabled \
      -Dshaderc=disabled \
      -Dglslang=disabled \
      -Dlcms=disabled \
      -Dlibdovi=disabled \
      -Dxxhash=disabled \
      -Dunwind=disabled \
      -Dvk-proc-addr=disabled \
      -Dgl-proc-addr=disabled \
      -Ddemos=false \
      -Dtests=false \
      -Dbench=false \
      -Dfuzz=false
  '';
  buildPhase = ''
    meson compile -vC build
  '';
  installPhase = ''
    meson install -C build
  '';
}

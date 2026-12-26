#!/usr/bin/env bash
# Build the pinned AMD-only Mesa 26.3.2 + libdrm + wayland-protocols release.
set -euo pipefail

OUT_DIR="${1:-dist}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
ROOT="${TMOS_BUILD_ROOT:-${RUNNER_TEMP:-/tmp}/tmforge-mesa-build}"
JOBS="${JOBS:-$(nproc)}"

CONFIG_FILE="${BUILD_CONFIG:-$REPO_ROOT/mesa-build.conf}"
if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$CONFIG_FILE"
fi
MESA_TAG="${MESA_TAG:?MESA_TAG is required in mesa-build.conf}"
MESA_COMMIT="${MESA_COMMIT:?MESA_COMMIT is required in mesa-build.conf}"
LIBDRM_VERSION="${LIBDRM_VERSION:-2.4.134}"
LIBDRM_TAG="${LIBDRM_TAG:-libdrm-$LIBDRM_VERSION}"
WAYLAND_PROTOCOLS_VERSION="${WAYLAND_PROTOCOLS_VERSION:-1.49}"
FEDORA_RELEASE="${FEDORA_RELEASE:-45}"

log() { printf 'build-mesa: %s\n' "$*" >&2; }
die() { printf 'build-mesa: %s\n' "$*" >&2; exit 1; }

# Detect the runtime library versions from the Fedora release selected by
# FEDORA_RELEASE instead of pinning them in mesa-build.conf.
command -v rpm >/dev/null 2>&1 || die "rpm is required to inspect Fedora $FEDORA_RELEASE package versions"
fedora_package_version() {
  local pkg=$1 actual
  actual="$(rpm -q --qf '%{VERSION}' "$pkg" 2>/dev/null)" ||
    die "required Fedora package missing: $pkg"
  [[ -n "$actual" && "$actual" != "(none)" ]] ||
    die "could not read version of Fedora package: $pkg"
  printf '%s\n' "$actual"
}
LLVM_VERSION="$(fedora_package_version llvm-devel)"
LIBDISPLAY_INFO_VERSION="$(fedora_package_version libdisplay-info)"
LIBEDIT_VERSION="$(fedora_package_version libedit)"
actual_llvm="$(llvm-config --version 2>/dev/null || true)"
[[ "$actual_llvm" == "$LLVM_VERSION" ]] ||
  die "llvm-config version mismatch: llvm-devel is $LLVM_VERSION, llvm-config reports ${actual_llvm:-missing}"
log "using Fedora $FEDORA_RELEASE runtime libs: LLVM $LLVM_VERSION, libdisplay-info $LIBDISPLAY_INFO_VERSION, libedit $LIBEDIT_VERSION"

NINJA_BIN="${NINJA:-ninja}"
for tool in git make cc c++ meson "$NINJA_BIN" pkg-config; do
  command -v "$tool" >/dev/null || die "required build tool missing: $tool"
done
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd -- "$OUT_DIR" && pwd)"
mkdir -p "$ROOT"

clone_tag() {
  local repo=$1 tag=$2 dest=$3
  if [[ ! -d "$dest/.git" ]]; then
    rm -rf -- "$dest"
    git config --global --add safe.directory '*' 2>/dev/null || true
    git clone --depth 1 --single-branch --branch "$tag" "$repo" "$dest"
  fi
  git -C "$dest" fetch --depth 1 origin "refs/tags/$tag" 2>/dev/null || true
  git -C "$dest" checkout --force --detach "$(git -C "$dest" rev-parse "refs/tags/$tag" 2>/dev/null || printf HEAD)"
}

# --- libdrm ------------------------------------------------------------------
LIBDRM_SRC="$ROOT/libdrm-src-$LIBDRM_VERSION"
LIBDRM_BUILD="$ROOT/libdrm-build-$LIBDRM_VERSION"
LIBDRM_STAGE="$ROOT/libdrm-stage-$LIBDRM_VERSION"
clone_tag https://gitlab.freedesktop.org/mesa/drm.git "$LIBDRM_TAG" "$LIBDRM_SRC"
log "building libdrm $LIBDRM_VERSION"
rm -rf -- "$LIBDRM_BUILD" "$LIBDRM_STAGE"
meson setup "$LIBDRM_BUILD" "$LIBDRM_SRC" \
  --prefix=/usr --libdir=lib64 --buildtype=release --wrap-mode=nodownload \
  -Dtests=false -Dinstall-test-programs=false -Dman-pages=disabled \
  -Dvalgrind=disabled -Dcairo-tests=disabled -Dudev=false \
  -Damdgpu=enabled -Dradeon=enabled -Dintel=disabled -Dnouveau=disabled \
  -Dvmwgfx=disabled -Domap=disabled -Dexynos=disabled -Dfreedreno=disabled \
  -Dtegra=disabled -Dvc4=disabled -Detnaviv=disabled
"$NINJA_BIN" -C "$LIBDRM_BUILD" -j"$JOBS"
DESTDIR="$LIBDRM_STAGE" meson install -C "$LIBDRM_BUILD"

LIBDRM_SDK="$ROOT/libdrm-sdk-$LIBDRM_VERSION"
rm -rf -- "$LIBDRM_SDK"
mkdir -p "$LIBDRM_SDK/usr/include" "$LIBDRM_SDK/usr/lib64/pkgconfig"
cp -a "$LIBDRM_STAGE/usr/include/." "$LIBDRM_SDK/usr/include/"
cp -a "$LIBDRM_STAGE/usr/lib64"/libdrm*.so* "$LIBDRM_SDK/usr/lib64/"
for pc in "$LIBDRM_STAGE"/usr/lib64/pkgconfig/*.pc; do
  [[ -e $pc ]] || continue
  base="$(basename "$pc")"
  cp -a "$pc" "$LIBDRM_SDK/usr/lib64/pkgconfig/$base"
  sed -i "s|^prefix=/usr$|prefix=$LIBDRM_SDK/usr|" "$LIBDRM_SDK/usr/lib64/pkgconfig/$base"
done

LIBDRM_PAYLOAD="$ROOT/libdrm-payload-$LIBDRM_VERSION"
rm -rf -- "$LIBDRM_PAYLOAD"
mkdir -p "$LIBDRM_PAYLOAD/usr/lib64"
cp -a "$LIBDRM_STAGE/usr/lib64"/libdrm*.so* "$LIBDRM_PAYLOAD/usr/lib64/"

# --- wayland-protocols -------------------------------------------------------
WP_SRC="$ROOT/wayland-protocols-src-$WAYLAND_PROTOCOLS_VERSION"
WP_BUILD="$ROOT/wayland-protocols-build-$WAYLAND_PROTOCOLS_VERSION"
WP_STAGE="$ROOT/wayland-protocols-stage-$WAYLAND_PROTOCOLS_VERSION"
clone_tag https://gitlab.freedesktop.org/wayland/wayland-protocols.git "$WAYLAND_PROTOCOLS_VERSION" "$WP_SRC"
log "installing wayland-protocols $WAYLAND_PROTOCOLS_VERSION"
rm -rf -- "$WP_BUILD" "$WP_STAGE"
meson setup "$WP_BUILD" "$WP_SRC" \
  --prefix=/usr --libdir=lib64 --buildtype=release --wrap-mode=nodownload \
  -Dtests=false
DESTDIR="$WP_STAGE" meson install -C "$WP_BUILD"
WP_SDK="$ROOT/wayland-protocols-sdk-$WAYLAND_PROTOCOLS_VERSION"
rm -rf -- "$WP_SDK"
mkdir -p "$WP_SDK/usr/share/pkgconfig"
cp -a "$WP_STAGE/usr/share/wayland-protocols" "$WP_SDK/usr/share/"
[[ -d "$WP_STAGE/usr/include/wayland-protocols" ]] && cp -a "$WP_STAGE/usr/include" "$WP_SDK/usr/"
WP_PC="$WP_STAGE/usr/share/pkgconfig/wayland-protocols.pc"
[[ -f "$WP_PC" ]] || WP_PC="$(find "$WP_STAGE/usr" -name wayland-protocols.pc -print -quit)"
[[ -f "$WP_PC" ]] || die "wayland-protocols.pc was not installed"
cp -a "$WP_PC" "$WP_SDK/usr/share/pkgconfig/wayland-protocols.pc"
sed -i "s|^prefix=/usr$|prefix=$WP_SDK/usr|" "$WP_SDK/usr/share/pkgconfig/wayland-protocols.pc"
WP_PC_DIR="$WP_SDK/usr/share/pkgconfig"

# --- Mesa (AMD-only: radeonsi + RADV) ---------------------------------------
MESA_SRC="$ROOT/mesa-src-$MESA_TAG"
MESA_BUILD="$ROOT/mesa-build-$MESA_TAG"
MESA_STAGE="$ROOT/mesa-stage-$MESA_TAG"
clone_tag https://gitlab.freedesktop.org/mesa/mesa.git "$MESA_TAG" "$MESA_SRC"
actual_mesa_commit="$(git -C "$MESA_SRC" rev-parse HEAD)"
[[ "$actual_mesa_commit" == "$MESA_COMMIT" ]] ||
  die "Mesa tag $MESA_TAG resolved to $actual_mesa_commit; expected MESA_COMMIT $MESA_COMMIT"
log "building AMD-only Mesa $MESA_TAG ($MESA_COMMIT)"
rm -rf -- "$MESA_BUILD" "$MESA_STAGE"
MESA_OPTIONS=(
  -Dgallium-drivers=radeonsi -Dvulkan-drivers=amd -Dvideo-codecs=all
  -Dplatforms=wayland,x11 -Dglx=dri -Degl=enabled -Dglvnd=enabled -Dgbm=enabled
  -Dgles1=enabled -Dgles2=enabled -Dshared-glapi=enabled -Dgallium-va=enabled
  -Dllvm=enabled -Dbuild-tests=false '-Dtools=[]'
)
if grep -Eq "['\"]gallium-rusticl['\"]" "$MESA_SRC/meson.options" 2>/dev/null; then
  MESA_OPTIONS+=(-Dgallium-rusticl=false)
fi
PKG_CONFIG_PATH="$LIBDRM_SDK/usr/lib64/pkgconfig:$WP_PC_DIR${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}" \
  meson setup "$MESA_BUILD" "$MESA_SRC" \
  --prefix=/usr --libdir=lib64 --buildtype=release --wrap-mode=nodownload \
  "${MESA_OPTIONS[@]}"
"$NINJA_BIN" -C "$MESA_BUILD" -j"$JOBS"
DESTDIR="$MESA_STAGE" meson install -C "$MESA_BUILD"
printf 'tag=%s\ncommit=%s\nfedora=%s\nllvm=%s\nlibdisplay-info=%s\nlibedit=%s\n' \
  "$MESA_TAG" "$MESA_COMMIT" "$FEDORA_RELEASE" "$LLVM_VERSION" \
  "$LIBDISPLAY_INFO_VERSION" "$LIBEDIT_VERSION" >"$ROOT/configuration.txt"

# --- package release archive -------------------------------------------------
NAME="mesa-linux-x64-$MESA_TAG"
PKG="$OUT_DIR/$NAME"
rm -rf -- "$PKG"
mkdir -p "$PKG" "$PKG/libdrm/lib64"
cp -a "$MESA_STAGE/usr" "$PKG/usr"
cp -a "$ROOT/configuration.txt" "$PKG/configuration.txt"
cp -a "$LIBDRM_PAYLOAD/usr/lib64"/libdrm*.so* "$PKG/libdrm/lib64/"
# Bundle the runtime libraries Mesa links against that are not part of the
# base system, using the exact versions from this build environment (latest
# compatible LLVM/libdisplay-info available on the build image). Resolve each
# SONAME to its real file and store it under that SONAME name; this avoids
# dangling symlinks and makes the release self-contained on newer Fedora hosts.
bundle_runtime_soname() {
  local soname=$1 src
  src="$(ldconfig -p 2>/dev/null | awk -v s="$soname" '$1 == s { print $NF; exit }')"
  if [[ -z $src || ! -e $src ]]; then
    src="$(find /usr/lib/x86_64-linux-gnu /usr/lib64 -maxdepth 1 \
      \( -name "$soname" -o -name "$soname.*" \) -print -quit 2>/dev/null || true)"
  fi
  [[ -n $src && -e $src ]] || die "runtime dependency not found for packaging: $soname"
  cp -L -- "$src" "$PKG/usr/lib64/$soname"
  log "bundled $soname from $src"
}

# Resolve transitively: LLVM itself needs libedit, and libedit can need other
# libraries, so keep scanning the staged libs until no new runtime SONAME is
# added.
while :; do
  needed_libs="$(
    find "$PKG/usr/lib64" \( -type f -o -type l \) -print |
      while IFS= read -r lib; do
        case "$lib" in
          *.so|*.so.*) ;;
          *) continue ;;
        esac
        readelf -d "$lib" 2>/dev/null |
          sed -n 's/.*Shared library: \[\(.*\)\]/\1/p' || true
      done |
      grep -E '^(libLLVM|libdisplay-info|libedit|libbsd|libmd|libz3)\.so(\.|$)' |
      sort -u
  )"
  added=0
  while IFS= read -r soname; do
    [[ -n $soname ]] || continue
    [[ -e "$PKG/usr/lib64/$soname" ]] && continue
    bundle_runtime_soname "$soname"
    added=1
  done <<<"$needed_libs"
  [[ $added -eq 0 ]] && break
done
compgen -G "$PKG/usr/lib64/libLLVM.so.*" >/dev/null &&
  compgen -G "$PKG/usr/lib64/libdisplay-info.so.*" >/dev/null ||
  die 'Mesa runtime dependency bundling is incomplete'

tar -C "$OUT_DIR" -czf "$OUT_DIR/$NAME.tar.gz" "$NAME"
( cd "$OUT_DIR" && sha256sum "$NAME.tar.gz" > "$NAME.tar.gz.sha256" )
log "packed $OUT_DIR/$NAME.tar.gz"

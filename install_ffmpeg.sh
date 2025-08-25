#!/usr/bin/env bash
set -euo pipefail

# Optional flag: --strip to strip debug symbols from installed libs
STRIP_LIBS=false
PREFIX=${PREFIX:-/opt/ffmpeg}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --strip) STRIP_LIBS=true; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

install_ffmpeg() {
    echo "[INFO] Installing FFmpeg from $PREFIX → /usr/local"

    # Validate build output exists
    if [[ ! -x "$PREFIX/bin/ffmpeg" ]]; then
        echo "[ERROR] $PREFIX/bin/ffmpeg not found"
        exit 1
    fi

    # Ensure target dirs exist
    mkdir -p /usr/local/{bin,lib,include,share,lib/pkgconfig}

    # Copy binaries
    cp -v "$PREFIX/bin/"* /usr/local/bin/

    # Copy shared data (filters, docs, presets, etc.)
    if [[ -d "$PREFIX/share/ffmpeg" ]]; then
        cp -rv "$PREFIX/share/ffmpeg" /usr/local/share/
    fi

    # Copy headers (libav*, libsw*, etc.)
    for dir in "$PREFIX/include"/*; do
        [[ -d "$dir" ]] && cp -rv "$dir" /usr/local/include/
    done

    # Copy libs that ffmpeg is actually linked against
    echo "[INFO] Collecting linked libraries..."
    linked_libs=$(ldd "$PREFIX/bin/ffmpeg" | awk '{print $3}' | grep -v '^$' || true)
    for lib in $linked_libs; do
        if [[ -f "$lib" ]]; then
            cp -v "$lib" /usr/local/lib/
        fi
    done

    # Also copy from $PREFIX/lib (covers FFmpeg’s own .so files)
    if [[ -d "$PREFIX/lib" ]]; then
        cp -v "$PREFIX"/lib/*.so* /usr/local/lib/ || true
    fi

    # CUDA/NPP libs (if present)
    if [[ -d /usr/local/cuda/targets/x86_64-linux/lib ]]; then
        cp -v /usr/local/cuda/targets/x86_64-linux/lib/libnpp* /usr/local/lib/ || true
    fi
    if [[ -d /usr/local/cuda/targets/aarch64-linux/lib ]]; then
        cp -v /usr/local/cuda/targets/aarch64-linux/lib/libnpp* /usr/local/lib/ || true
    fi

    # Create symlinks like libavcodec.so → libavcodec.so.62.11.100
    for lib in /usr/local/lib/*.so.*; do
        base=$(echo "$lib" | sed -E 's/(\.so)(\.[0-9]+)+$/\1/')
        ln -sf "$(basename "$lib")" "$base"
    done

    # Copy and fix pkg-config files (all of them, not hardcoded)
    if [[ -d "$PREFIX/lib/pkgconfig" ]]; then
        for pc in "$PREFIX"/lib/pkgconfig/*.pc; do
            [[ -f "$pc" ]] || continue
            sed "s:${PREFIX}:/usr/local:g; s:/lib64:/lib:g" "$pc" > /usr/local/lib/pkgconfig/"$(basename "$pc")"
        done
    fi

    # Strip libs if requested
    if $STRIP_LIBS; then
        echo "[INFO] Stripping debug symbols..."
        find /usr/local/lib -type f -name "*.so*" -exec strip --strip-unneeded {} + || true
    fi

    echo "[INFO] Verifying install..."
    LD_LIBRARY_PATH=/usr/local/lib ffmpeg -version
    LD_LIBRARY_PATH=/usr/local/lib ffmpeg -buildconf

    echo "[INFO] FFmpeg install complete."
}

install_ffmpeg

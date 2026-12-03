#!/bin/bash
# Build the kernels of the bf16 cuBLAS runtime: crates/vf-fwdgen/bf16tc/kernels.cu into crates/vf-fwdgen/bf16tc/kernels.fatbin,
# $target_sm machine code only, with the CUDA 12.9.2 compiler of toolkits/, and write
# crates/vf-fwdgen/bf16tc/kernels.manifest (the compiler, the flags, the hashes of the sources and of the result).
# Both files are checked in: the forwarding libraries are built from them without a CUDA compiler.
#   scripts/build-bf16-kernels.sh            rebuild both files
#   scripts/build-bf16-kernels.sh --check    rebuild in a temporary directory and compare with the
#                                            checked-in files (exit status 1 if they differ)
# Refuses a result that holds PTX, or whose intermediate PTX calls a function from outside the
# source (`.extern .func`: a library routine such as libdevice's).
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
src=$root/crates/vf-fwdgen/bf16tc
nvcc=${NVCC:-}
if [ -z "$nvcc" ]; then
    if [ -x "$root/toolkits/cuda-12.9.2/bin/nvcc" ]; then
        nvcc=$root/toolkits/cuda-12.9.2/bin/nvcc
    elif [ -x /usr/local/cuda-12.6/bin/nvcc ]; then
        nvcc=/usr/local/cuda-12.6/bin/nvcc
    else
        nvcc=$root/toolkits/cuda-12.9.2/bin/nvcc
    fi
fi
cuobjdump=$(dirname "$nvcc")/cuobjdump
check=0
[ "${1:-}" = --check ] && check=1
[ -x "$nvcc" ] || { echo "build-bf16-kernels: no CUDA compiler at $nvcc" >&2; exit 2; }
version=$("$nvcc" --version | tail -1)
case $version in
    *cuda_12.9.r12.9*)
        target_sm=sm_70
        target_compute=compute_70
        seed_flags=(-frandom-seed=vf-bf16)
        ;;
    *cuda_12.6.r12.6*)
        target_sm=sm_72
        target_compute=compute_72
        seed_flags=()
        ;;
    *)
        echo "build-bf16-kernels: $nvcc is not CUDA 12.9 or 12.6 ($version)" >&2
        exit 2
        ;;
esac
# What this machine needs to compile with it (scripts/nvcc-host.sh), as NVCC_HOST_ARGS: in front
# of the flags, and not in the manifest (nothing on most systems).
. "$root/scripts/nvcc-host.sh"
nvcc_host_args "$nvcc"
flags=(-gencode "arch=$target_compute,code=$target_sm" -Wno-deprecated-gpu-targets -O3 -fmad=false --compress-mode=none "${seed_flags[@]}" -std=c++17)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$src/kernels.cu" "$src/abi.h" "$work/"
# The source includes nothing but its own header (nvcc adds cuda_runtime.h by itself).
if grep -n '^[[:space:]]*#[[:space:]]*include' "$src/kernels.cu" "$src/abi.h" | grep -v '"abi.h"'; then
    echo "build-bf16-kernels: the kernels include a header other than abi.h" >&2
    exit 1
fi
# Relative names in a directory of its own: nothing of the checkout's path reaches the output.
(cd "$work" && "$nvcc" "${NVCC_HOST_ARGS[@]}" "${flags[@]}" -fatbin -o kernels.fatbin kernels.cu)
(cd "$work" && "$nvcc" "${NVCC_HOST_ARGS[@]}" -arch="$target_compute" -Wno-deprecated-gpu-targets -O3 -fmad=false "${seed_flags[@]}" -std=c++17 -ptx -o kernels.ptx kernels.cu)
if grep -q '\.extern \.func' "$work/kernels.ptx"; then
    echo "build-bf16-kernels: the PTX calls functions from outside the source:" >&2
    grep '\.extern \.func' "$work/kernels.ptx" >&2
    exit 1
fi
inspect() {  # inspect FILE: $target_sm machine code only, one image, no PTX
    if [ -n "$("$cuobjdump" -lptx "$1" 2>/dev/null)" ]; then
        echo "build-bf16-kernels: $1 holds PTX" >&2
        return 1
    fi
    local elfs
    elfs=$("$cuobjdump" -lelf "$1")
    if [ "$(echo "$elfs" | grep -c "$target_sm")" != 1 ] || [ "$(echo "$elfs" | wc -l)" != 1 ]; then
        echo "build-bf16-kernels: $1 does not hold exactly one $target_sm image: $elfs" >&2
        return 1
    fi
}
inspect "$work/kernels.fatbin"
hash() { sha256sum "$1" | cut -d' ' -f1; }
{
    echo "# What scripts/build-bf16-kernels.sh made kernels.fatbin from. Checked by the script (--check), by"
    echo "# vf-fwdgen's unit tests and verify, and by scripts/package.sh (vf-fwdgen check-bf16)."
    echo "compiler $version"
    echo "flags ${flags[*]}"
    echo "source kernels.cu $(hash "$work/kernels.cu")"
    echo "source abi.h $(hash "$work/abi.h")"
    echo "fatbin kernels.fatbin $(hash "$work/kernels.fatbin")"
} > "$work/kernels.manifest"
if [ "$check" = 1 ]; then
    bad=0
    inspect "$src/kernels.fatbin" || bad=1
    cmp -s "$work/kernels.fatbin" "$src/kernels.fatbin" || { echo "FAIL  the rebuilt kernels.fatbin differs from the checked-in one"; bad=1; }
    cmp -s "$work/kernels.manifest" "$src/kernels.manifest" || { echo "FAIL  the manifest differs:"; diff "$src/kernels.manifest" "$work/kernels.manifest" || true; bad=1; }
    [ "$bad" = 0 ] && echo "PASS  kernels.fatbin and kernels.manifest are what the source and the compiler give ($(stat -c %s "$src/kernels.fatbin") bytes, $target_sm machine code only, no external function)"
    exit "$bad"
fi
cp "$work/kernels.fatbin" "$work/kernels.manifest" "$src/"
echo "built $src/kernels.fatbin ($(stat -c %s "$src/kernels.fatbin") bytes) and kernels.manifest"

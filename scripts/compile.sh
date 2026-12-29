#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLCHAIN_DIR="${ROOT_DIR}/.toolchain"
SM_SCRIPTING="${TOOLCHAIN_DIR}/sourcemod/addons/sourcemod/scripting"
SPCOMP="${SM_SCRIPTING}/spcomp64"
SCRIPTING_DIR="${ROOT_DIR}/addons/sourcemod/scripting"
OUT_DIR="${ROOT_DIR}/build/plugins"

if [ ! -x "${SPCOMP}" ]; then
    echo "Compiler not found at ${SPCOMP}. Running scripts/setup_deps.sh..."
    bash "${ROOT_DIR}/scripts/setup_deps.sh"
fi

mkdir -p "${OUT_DIR}"

FAILED=0
for sp in "${SCRIPTING_DIR}"/l4d2_mutiny_*.sp; do
    [ -e "${sp}" ] || continue
    base="$(basename "${sp}" .sp)"
    echo "=== Compiling ${base}.sp ==="
    if ! "${SPCOMP}" "${sp}" \
        -i"${SCRIPTING_DIR}/include" \
        -i"${TOOLCHAIN_DIR}/include" \
        -i"${SM_SCRIPTING}/include" \
        -o"${OUT_DIR}/${base}.smx"; then
        FAILED=1
    fi
done

if [ "${FAILED}" -ne 0 ]; then
    echo "Build FAILED!"
    exit 1
fi

echo "All plugins compiled cleanly into ${OUT_DIR}:"
ls -lh "${OUT_DIR}"/*.smx

#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLCHAIN_DIR="${ROOT_DIR}/.toolchain"
SM_DIR="${TOOLCHAIN_DIR}/sourcemod"
INC_DIR="${TOOLCHAIN_DIR}/include"

mkdir -p "${TOOLCHAIN_DIR}" "${INC_DIR}"

echo "[1/2] Installing SourceMod 1.11 compiler (spcomp64, forward-compatible with SM 1.11 & 1.12) & standard includes..."
if [ ! -x "${SM_DIR}/addons/sourcemod/scripting/spcomp64" ]; then
    SM_LATEST_FILE="$(curl -fsSL https://sm.alliedmods.net/smdrop/1.11/sourcemod-latest-linux)"
    SM_URL="https://sm.alliedmods.net/smdrop/1.11/${SM_LATEST_FILE}"
    echo "Downloading ${SM_URL} ..."
    mkdir -p "${SM_DIR}"
    curl -fsSL "${SM_URL}" | tar -xz -C "${SM_DIR}"
    chmod +x "${SM_DIR}/addons/sourcemod/scripting/spcomp64" || true
fi

echo "[2/2] Installing Left 4 DHooks Direct include files..."
L4DHOOKS_BASE="https://raw.githubusercontent.com/SilvDev/Left4DHooks/main/sourcemod/scripting/include"

fetch_inc() {
    local fname="$1"
    if [ -s "${INC_DIR}/${fname}" ]; then
        return 0
    fi
    if curl -fsSL "${L4DHOOKS_BASE}/${fname}" -o "${INC_DIR}/${fname}"; then
        echo "  Fetched ${fname}"
    else
        rm -f "${INC_DIR}/${fname}"
        return 1
    fi
}

fetch_inc "left4dhooks.inc"
fetch_inc "left4dhooks_anim.inc"
fetch_inc "left4dhooks_lux_library.inc"
fetch_inc "left4dhooks_silver.inc"
fetch_inc "left4dhooks_stocks.inc"

echo "Toolchain ready in ${TOOLCHAIN_DIR}"

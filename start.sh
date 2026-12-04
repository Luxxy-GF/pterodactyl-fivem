#!/bin/bash

set -Eeuo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[0;33m'
NC='\033[0m'
TEXT="${GREEN}[STARTUP]${NC}"

SERVER_ROOT="/home/container"
ALPINE_ROOT="${SERVER_ROOT}/alpine"
CFX_ROOT="${ALPINE_ROOT}/opt/cfx-server"
ARTIFACT_FILE=".fivem-artifact-url"
GAME_PORT="${SERVER_PORT:-30120}"

LEGACY_CHANGELOG_URL="https://changelogs-live.fivem.net/api/changelog/versions/linux/server"
LEGACY_ARTIFACT_BASE="https://runtime.fivem.net/artifacts/fivem/build_proot_linux/master"
SERVER_DOWNLOAD_PAGE="https://docs.fivem.net/docs/server-download/"

cd "${SERVER_ROOT}"

EDITION=$(printf '%s' "${FIVEM_EDITION:-${DEFAULT_FIVEM_EDITION:-legacy}}" | tr '[:upper:]' '[:lower:]')
case "${EDITION}" in
    legacy|enhanced) ;;
    *)
        echo -e "${RED}[ERROR] FIVEM_EDITION must be 'legacy' or 'enhanced' (got '${EDITION}').${NC}"
        exit 1
        ;;
esac

if [[ "${EDITION}" == "enhanced" ]]; then
    SERVER_EXECUTABLE="cfx-server"
    LOADER_PATH="lib/ld-musl-x86_64.so.1"
    SERVER_NAME="Cfx Server (FiveM for GTAV Enhanced)"
else
    SERVER_EXECUTABLE="FXServer"
    LOADER_PATH="opt/cfx-server/ld-musl-x86_64.so.1"
    SERVER_NAME="FXServer (FiveM for GTAV Legacy)"
fi

BINARY_PATH="opt/cfx-server/${SERVER_EXECUTABLE}"
MUSL_LOADER="${ALPINE_ROOT}/${LOADER_PATH}"
SERVER_BINARY="${ALPINE_ROOT}/${BINARY_PATH}"
CITIZEN_DIR="${CFX_ROOT}/citizen"

cleanup_update() {
    if [[ -z "${UPDATE_DIR:-}" ]]; then
        return
    fi

    if [[ -e "${UPDATE_DIR}/previous" && ! -e "${ALPINE_ROOT}" ]]; then
        mv -T -- "${UPDATE_DIR}/previous" "${ALPINE_ROOT}" || return
    fi
    rm -rf -- "${UPDATE_DIR}"
}
trap cleanup_update EXIT

get_enhanced_download_url() {
    curl -fsSL --retry 3 --connect-timeout 15 --max-time 60 "${SERVER_DOWNLOAD_PAGE}" | /usr/bin/node -e '
        let html = "";
        process.stdin.setEncoding("utf8");
        process.stdin.on("data", chunk => html += chunk);
        process.stdin.on("end", () => {
            const match = html.match(/<script\b[^>]*\bid=["\x27]__NEXT_DATA__["\x27][^>]*>([\s\S]*?)<\/script>/);
            if (!match) process.exit(1);
            const page = JSON.parse(match[1]);
            const artifact = page?.props?.pageProps?.enhanced?.linux?.[0];
            if (!artifact?.downloadURL) process.exit(1);
            process.stdout.write(artifact.downloadURL);
        });
    '
}

get_legacy_download_url() {
    local version="${FIVEM_VERSION:-latest}"
    case "${version}" in
        latest|recommended)
            curl -fsSL --retry 3 --connect-timeout 15 --max-time 60 "${LEGACY_CHANGELOG_URL}" |
                jq -er --arg version "${version}" '.[$version + "_download"]'
            ;;
        *)
            [[ "${version}" =~ ^[0-9]+-[a-fA-F0-9]{40}$ ]] || return 1
            printf '%s/%s/fx.tar.xz\n' "${LEGACY_ARTIFACT_BASE}" "${version}"
            ;;
    esac
}

artifact_ready() {
    local root="$1"
    [[ -f "${root}/${BINARY_PATH}" && -f "${root}/${LOADER_PATH}" ]] &&
        [[ "${EDITION}" == enhanced || -d "${root}/opt/cfx-server/citizen" ]]
}

make_executable() {
    local path
    for path in "$@"; do
        [[ -x "${path}" ]] || chmod u+x -- "${path}" || return 1
    done
}

update_server() {
    local download_url
    echo -e "${TEXT} ${BLUE}Checking for the selected ${SERVER_NAME} artifact...${NC}"
    if [[ "${EDITION}" == "enhanced" ]]; then
        download_url=$(get_enhanced_download_url) || return 1
    else
        download_url=$(get_legacy_download_url) || return 1
    fi
    [[ "${download_url}" == https://* ]] || return 1

    if artifact_ready "${ALPINE_ROOT}" && [[ -f "${ALPINE_ROOT}/${ARTIFACT_FILE}" ]] &&
        [[ "$(<"${ALPINE_ROOT}/${ARTIFACT_FILE}")" == "${download_url}" ]]; then
        echo -e "${TEXT} ${GREEN}${SERVER_NAME} is up to date.${NC}"
        return
    fi

    UPDATE_DIR=$(mktemp -d "${SERVER_ROOT}/.fivem-update.XXXXXX") || return 1
    echo -e "${TEXT} ${BLUE}Downloading ${SERVER_NAME}...${NC}"
    curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 15 --max-time 600 \
        "${download_url}" -o "${UPDATE_DIR}/artifact.tar.xz" || return 1
    tar -xJf "${UPDATE_DIR}/artifact.tar.xz" -C "${UPDATE_DIR}" || return 1

    local staged="${UPDATE_DIR}/alpine"
    if ! artifact_ready "${staged}"; then
        echo -e "${RED}[ERROR] The downloaded ${EDITION} artifact has an unexpected layout.${NC}"
        return 1
    fi

    make_executable "${staged}/${BINARY_PATH}" "${staged}/${LOADER_PATH}" || return 1
    printf '%s\n' "${download_url}" > "${staged}/${ARTIFACT_FILE}" || return 1
    if [[ -e "${ALPINE_ROOT}" || -L "${ALPINE_ROOT}" ]]; then
        mv -T -- "${ALPINE_ROOT}" "${UPDATE_DIR}/previous" || return 1
    fi
    mv -T -- "${staged}" "${ALPINE_ROOT}" || return 1
    echo -e "${TEXT} ${GREEN}${SERVER_NAME} updated successfully.${NC}"
}

echo -e "${TEXT} ${BLUE}Selected server edition: ${EDITION}.${NC}"

if [[ "${AUTO_UPDATE:-1}" == "1" || ! -e "${ALPINE_ROOT}" ]]; then
    update_failed=0
    update_server || update_failed=1
    cleanup_update || exit 1
    UPDATE_DIR=
    if (( update_failed )); then
        echo -e "${YELLOW}[WARNING] Could not update ${SERVER_NAME}.${NC}"
        if artifact_ready "${ALPINE_ROOT}"; then
            echo -e "${TEXT} Starting the installed artifact."
        fi
    fi
else
    echo -e "${TEXT} ${YELLOW}Auto Update is disabled.${NC}"
fi

if ! artifact_ready "${ALPINE_ROOT}"; then
    echo -e "${RED}[ERROR] No usable ${EDITION} artifact. Enable AUTO_UPDATE to install the selected edition.${NC}"
    exit 1
fi

make_executable "${SERVER_BINARY}" "${MUSL_LOADER}"

# Legacy artifacts currently need system Node for Yarn resource builds.
if [[ "${EDITION}" == "legacy" ]]; then
    YARN_BUILDER="${CITIZEN_DIR}/system_resources/yarn/yarn_builder.js"
    if [[ -f "${YARN_BUILDER}" ]]; then
        PATCH_RESULT=$(/usr/bin/node -e '
            const fs = require("fs");
            const f = process.argv[1];
            const src = fs.readFileSync(f, "utf8");
            const re = /const proc = child_process\.(?:fork|spawn)\([\s\S]*?\}\s*\)\s*;/;
            if (!re.test(src)) { process.stdout.write("ANCHOR_NOT_FOUND"); process.exit(0); }
            const repl =
                "const proc = child_process.spawn(\n" +
                "\t\t\t\t\x27/usr/bin/node\x27,\n" +
                "\t\t\t\t[require.resolve(\x27./yarn_cli.js\x27),\n" +
                "\t\t\t\t\x27install\x27, \x27--ignore-scripts\x27, \x27--cache-folder\x27, path.join(initCwd, \x27cache\x27, \x27yarn-cache\x27), \x27--mutex\x27, \x27file:\x27 + path.join(initCwd, \x27cache\x27, \x27yarn-mutex\x27)],\n" +
                "\t\t\t\t{\n" +
                "\t\t\t\t\tcwd: path.resolve(GetResourcePath(resourceName)),\n" +
                "\t\t\t\t\tstdio: \x27pipe\x27,\n" +
                "\t\t\t\t});";
            const out = src.replace(re, repl);
            if (out === src) { process.stdout.write("ALREADY_OK"); process.exit(0); }
            fs.writeFileSync(f, out);
            process.stdout.write("PATCHED");
        ' "${YARN_BUILDER}" 2>/dev/null) || PATCH_RESULT=FAILED

        case "${PATCH_RESULT}" in
            PATCHED) echo -e "${TEXT} ${GREEN}Patched the Legacy Yarn builder to use system Node.${NC}" ;;
            ALREADY_OK) echo -e "${TEXT} ${BLUE}Legacy Yarn builder is already patched.${NC}" ;;
            *) echo -e "${YELLOW}[WARNING] Could not patch the Legacy Yarn builder (${PATCH_RESULT:-empty}).${NC}" ;;
        esac
    fi
fi

export TXHOST_DATA_PATH="${SERVER_ROOT}/txData"
export TXHOST_MAX_SLOTS="${MAX_PLAYERS:-48}"
export TXHOST_TXA_PORT="${TXADMIN_PORT:-40120}"
export TXHOST_FXS_PORT="${GAME_PORT}"
export TXHOST_DEFAULT_CFXKEY="${FIVEM_LICENSE:-}"
export TXHOST_PROVIDER_NAME="${PROVIDER_NAME:-Pterodactyl}"
export TXHOST_PROVIDER_LOGO="${PROVIDER_LOGO:-}"

if [[ "${EDITION}" == "enhanced" ]]; then
    LIBRARY_PATH="${ALPINE_ROOT}/lib/:${ALPINE_ROOT}/usr/lib/"
else
    LIBRARY_PATH="${ALPINE_ROOT}/usr/lib/v8/:${ALPINE_ROOT}/lib/:${ALPINE_ROOT}/usr/lib/:${CFX_ROOT}/lib/"
fi

SERVER_ARGS=(+set citizen_dir "${CITIZEN_DIR}/")
if [[ "${TXADMIN_ENABLE:-1}" != "1" ]]; then
    SERVER_ARGS+=(
        +exec server.cfg
    )
    echo -e "${TEXT} ${YELLOW}txAdmin is disabled; starting server.cfg directly.${NC}"
else
    echo -e "${TEXT} ${GREEN}Starting ${SERVER_NAME} with txAdmin on port ${TXADMIN_PORT:-40120}.${NC}"
fi

exec "${MUSL_LOADER}" --library-path "${LIBRARY_PATH}" -- "${SERVER_BINARY}" "${SERVER_ARGS[@]}"

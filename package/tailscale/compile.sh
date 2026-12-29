#!/bin/sh
# Resolve Tailscale feature tags for the requested OpenWrt variant and invoke
# OpenWrt's golang-build.sh with -tags without relying on Make $$ escaping.
set -eu

if [ "$#" -lt 3 ]; then
    echo "Usage: $0 <tailscale-src-dir> <standard|tiny|full> <golang-build.sh> [go-install-args...]" >&2
    exit 1
fi

SRC_DIR="$1"
VARIANT="$2"
GOLANG_BUILD_SH="$3"
shift 3

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
TAGS_FILE="${SRC_DIR}/.ts_build_tags"

sh "${SCRIPT_DIR}/resolve-featuretags.sh" "$SRC_DIR" "$VARIANT" "$TAGS_FILE"
TAGS="$(cat "$TAGS_FILE")"
if [ -z "$TAGS" ]; then
    echo "Error: resolved tags file is empty: $TAGS_FILE" >&2
    exit 1
fi

exec /bin/sh "$GOLANG_BUILD_SH" build "$@" -tags "$TAGS"

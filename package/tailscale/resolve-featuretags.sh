#!/bin/sh
# Resolve Tailscale Go build tags via upstream cmd/featuretags for a given
# OpenWrt variant (standard, tiny, full) and guard against silent regressions.
set -eu

if [ "$#" -ne 3 ]; then
    echo "Usage: $0 <tailscale-src-dir> <standard|tiny|full> <out-file>" >&2
    exit 1
fi

SRC_DIR="$1"
VARIANT="$2"
OUT_FILE="$3"

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
KNOWN_FILE="${SCRIPT_DIR}/featuretags.known"

if [ ! -d "$SRC_DIR" ]; then
    echo "Error: Tailscale source directory not found: $SRC_DIR" >&2
    exit 1
fi

if [ ! -f "$KNOWN_FILE" ]; then
    echo "Error: featuretags.known not found: $KNOWN_FILE" >&2
    exit 1
fi

# Scheme A: OpenWrt full-featured set (blacklist mode, keeps taildrop/ssh/serve/relayserver/iptables).
SCHEME_A_REMOVE="androidbin,androiddns,aws,bakedroots,bird,capture,clientupdate,cloud,completion,completion_scripts,debugeventbus,desktop_sessions,drive,favorites,flashappliance,kube,logtail,netlog,networkmanager,qrcodes,resolved,sdnotify,serviceclientprefs,synology,syspolicy,systray,tap,tpm,webbrowser,webclient"

# Scheme B: Tiny low-memory set (whitelist mode, expands to 19 features and omits 68).
SCHEME_B_ADD="cli,osrouter,iptables,nattraversal,advertiseroutes,advertiseexitnode,useroutes,useexitnode,dns,ipnbus,portmapper,listenrawdisco,useproxy,exitnodehealth"

run_featuretags() {
    (
        cd "$SRC_DIR" && \
        env -u GOOS -u GOARCH -u GO386 -u GOAMD64 -u GOARM -u GOARM64 \
            -u GOMIPS -u GOMIPS64 -u GORISCV64 -u CC -u CXX \
            -u CGO_CFLAGS -u CGO_CPPFLAGS -u CGO_CXXFLAGS -u CGO_LDFLAGS \
            CGO_ENABLED=0 go run ./cmd/featuretags "$@"
    )
}

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT HUP INT TERM

RAW_LIST="${TMP_DIR}/raw_list.txt"
UPSTREAM_LIST="${TMP_DIR}/upstream.txt"
KNOWN_LIST="${TMP_DIR}/known.txt"
NEW_TAGS="${TMP_DIR}/new_tags.txt"

run_featuretags --list > "$RAW_LIST"
awk -F: '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $1); if ($1 != "") print $1}' "$RAW_LIST" \
    | LC_ALL=C sort -u > "$UPSTREAM_LIST"

if [ ! -s "$UPSTREAM_LIST" ]; then
    echo "Error: cmd/featuretags --list produced no features" >&2
    exit 1
fi

grep -v -E '^[[:space:]]*(#|$)' "$KNOWN_FILE" | LC_ALL=C sort -u > "$KNOWN_LIST"
comm -23 "$UPSTREAM_LIST" "$KNOWN_LIST" > "$NEW_TAGS"

if [ -s "$NEW_TAGS" ]; then
    if [ "$VARIANT" = "tiny" ] && [ "${ALLOW_NEW_FEATURETAGS:-0}" != "1" ]; then
        echo "Error: upstream Tailscale introduced unreviewed feature tags that --min would silently omit:" >&2
        while IFS= read -r tag; do
            [ -n "$tag" ] || continue
            desc="$(grep -E "^[[:space:]]*${tag}:" "$RAW_LIST" || true)"
            if [ -n "$desc" ]; then
                echo "  $desc" >&2
            else
                echo "  $tag" >&2
            fi
        done < "$NEW_TAGS"
        echo "Please review them and update package/tailscale/featuretags.known (and SCHEME_B_ADD if needed)." >&2
        exit 1
    else
        echo "[NOTICE] New unreviewed upstream feature tags detected:" >&2
        while IFS= read -r tag; do
            [ -n "$tag" ] || continue
            echo "  - $tag" >&2
        done < "$NEW_TAGS"
    fi
fi

case "$VARIANT" in
    standard|full)
        tags="$(run_featuretags --add=cli --remove="$SCHEME_A_REMOVE")"
        ;;
    tiny)
        old_ifs="$IFS"
        IFS=','
        for req_tag in $SCHEME_B_ADD; do
            if ! grep -qxF "$req_tag" "$UPSTREAM_LIST"; then
                IFS="$old_ifs"
                echo "Error: required tiny feature tag '$req_tag' not found in upstream cmd/featuretags --list" >&2
                exit 1
            fi
        done
        IFS="$old_ifs"
        tags="$(run_featuretags --min --add="$SCHEME_B_ADD")"
        ;;
    *)
        echo "Error: unsupported TS_VARIANT: $VARIANT" >&2
        exit 1
        ;;
esac

if [ -z "$tags" ]; then
    echo "Error: resolved featuretags output is empty for variant=$VARIANT" >&2
    exit 1
fi

case ",$tags," in
    *,ts_include_cli,*) ;;
    *)
        echo "Error: resolved featuretags missing ts_include_cli for variant=$VARIANT: $tags" >&2
        exit 1
        ;;
esac

printf '%s\n' "$tags" > "$OUT_FILE"
echo "==> Resolved featuretags for variant=$VARIANT: $tags"

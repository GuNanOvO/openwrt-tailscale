#!/usr/bin/env bash
# Rebuild the feed branch's VitePress output while preserving package/static
# assets, and refresh installer scripts from main.
# Usage: sync-feed-docs.sh <main-repo> <feed-repo>
set -euo pipefail

if [ "$#" -ne 2 ]; then
    echo "Usage: $0 <main-repo> <feed-repo>" >&2
    exit 2
fi

main_repo="$(cd "$1" && pwd)"
feed_repo="$(cd "$2" && pwd)"
dist="$main_repo/docs/.vitepress/dist"
[ -d "$dist" ] || { echo "missing VitePress output: $dist" >&2; exit 1; }
[ -f "$main_repo/install.sh" ] || { echo "missing $main_repo/install.sh" >&2; exit 1; }
[ -f "$main_repo/install_en.sh" ] || { echo "missing $main_repo/install_en.sh" >&2; exit 1; }

preserve="$(mktemp -d)"
trap 'rm -rf "$preserve"' EXIT

cd "$feed_repo"
shopt -s nullglob dotglob

echo "=== Phase 1: Preserve package dirs and static files ==="
for item in *; do
    # Always keep .git internals
    [ "$item" = ".git" ] && continue

    # Architecture package dirs: any directory containing .ipk or .apk files
    if [ -d "$item" ]; then
        has_pkg=false
        for f in "$item"/*.ipk "$item"/*.apk; do
            [ -f "$f" ] && { has_pkg=true; break; }
        done
        if $has_pkg; then
            echo "  [KEEP] package dir: $item"
            cp -a "$item" "$preserve/"
            continue
        fi
    fi

    # Known static / non-VitePress files to preserve. Installer scripts are
    # intentionally not preserved: they are copied from main below so the feed
    # never serves an outdated installer.
    case "$item" in
        key-build.pub|key-build.rsa.pub|google*.html|\
        README.md|README_en.md|\
        .nojekyll|.gitignore|LICENSE|NOTICE|\
        package-manifest.json)
            echo "  [KEEP] static file: $item"
            cp -a "$item" "$preserve/"
            ;;
        *)
            echo "  [DROP] $item"
            ;;
    esac
done

echo ""
echo "=== Phase 2: Wipe everything except .git ==="
find . -mindepth 1 -maxdepth 1 -not -name '.git' -exec rm -rf {} +

echo ""
echo "=== Phase 3: Copy new VitePress output ==="
cp -r "$dist/"* ./
echo "VitePress dist copied."

echo ""
echo "=== Phase 4: Restore preserved files ==="
if [ -n "$(ls -A "$preserve" 2>/dev/null)" ]; then
    cp -a "$preserve"/* ./
    echo "Preserved files restored:"
    ls -la "$preserve"
else
    echo "No files to restore."
fi

# Always publish the current installer scripts from main.
cp "$main_repo/install.sh" ./install.sh
cp "$main_repo/install_en.sh" ./install_en.sh
chmod 755 ./install.sh ./install_en.sh
echo "Installer scripts refreshed from main."

# Ensure .nojekyll exists (GitHub Pages requirement)
touch .nojekyll

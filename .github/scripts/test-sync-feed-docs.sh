#!/usr/bin/env bash
# Verify the update-docs feed sync refreshes installer scripts from main while
# preserving existing package/static assets.
set -euo pipefail

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

repo="${1:-.}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

main="$tmp/main-repo"
feed="$tmp/feed-repo"
mkdir -p "$main/docs/.vitepress/dist/assets" "$feed/x86_64" "$feed/arm64" "$feed/.git" "$feed/old-docs"

printf '<html>new</html>\n' > "$main/docs/.vitepress/dist/index.html"
printf 'asset\n' > "$main/docs/.vitepress/dist/assets/app.js"
printf '#!/bin/sh\n# new zh installer\n' > "$main/install.sh"
printf '#!/bin/sh\n# new en installer\n' > "$main/install_en.sh"

printf '#!/bin/sh\n# stale zh installer\n' > "$feed/install.sh"
printf '#!/bin/sh\n# stale en installer\n' > "$feed/install_en.sh"
chmod 644 "$feed/install.sh" "$feed/install_en.sh"

printf 'pkg\n' > "$feed/x86_64/tailscale_1.106.7-r1_x86_64.ipk"
printf 'sig\n' > "$feed/x86_64/Packages.sig"
printf 'apk\n' > "$feed/arm64/tailscale.apk"
printf 'stale\n' > "$feed/stale.html"
printf 'old\n' > "$feed/old-docs/index.html"
printf 'git\n' > "$feed/.git/HEAD"

for f in key-build.pub key-build.rsa.pub google123.html README.md README_en.md \
    .nojekyll .gitignore LICENSE NOTICE package-manifest.json; do
    printf 'keep %s\n' "$f" > "$feed/$f"
done

( cd "$repo" && bash .github/scripts/sync-feed-docs.sh "$main" "$feed" )

cmp -s "$main/install.sh" "$feed/install.sh" || fail "install.sh was not refreshed from main"
cmp -s "$main/install_en.sh" "$feed/install_en.sh" || fail "install_en.sh was not refreshed from main"
[ -x "$feed/install.sh" ] || fail "install.sh is not executable"
[ -x "$feed/install_en.sh" ] || fail "install_en.sh is not executable"

cmp -s "$main/docs/.vitepress/dist/index.html" "$feed/index.html" || fail "new docs index missing"
[ -f "$feed/assets/app.js" ] || fail "new docs asset missing"
[ -f "$feed/x86_64/tailscale_1.106.7-r1_x86_64.ipk" ] || fail "standard ipk package dir not preserved"
[ -f "$feed/x86_64/Packages.sig" ] || fail "package signature not preserved"
[ -f "$feed/arm64/tailscale.apk" ] || fail "satellite apk package dir not preserved"

for f in key-build.pub key-build.rsa.pub google123.html README.md README_en.md \
    .nojekyll .gitignore LICENSE NOTICE package-manifest.json; do
    [ -f "$feed/$f" ] || fail "static file not preserved: $f"
done

[ -f "$feed/.git/HEAD" ] || fail ".git directory was removed"
[ -f "$feed/.nojekyll" ] || fail ".nojekyll missing"
[ ! -e "$feed/stale.html" ] || fail "stale top-level file was not dropped"
[ ! -e "$feed/old-docs" ] || fail "stale docs directory was not dropped"

echo "feed docs sync checks passed"

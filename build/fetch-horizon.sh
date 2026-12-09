#!/usr/bin/env bash
# Downloads a Horizon server build into OUT_DIR, as Horizon's own packaging/server/install.sh does:
# Horizon's releases list (dist/releases.json) must carry a valid Ed25519 signature from a Horizon
# release key, and the archive must match the SHA-256 and size that list pins for it.
#
# Usage: fetch-horizon.sh LIST_FILE VERSION OUT_DIR
#   LIST_FILE  the releases list, already downloaded (https://dl.playhorizon.dev/dist/releases.json)
#   VERSION    "latest" (the newest Nightly) or a listed tag such as nightly-2026-12-06-11cd443
#   OUT_DIR    where the archive is unpacked (its top folder stripped)
# Needs bash, curl, jq, openssl 3, sha256sum and tar.

set -euo pipefail

# The keys that sign Horizon's releases list, base64, space-separated: a copy of
# https://gitlab.com/horizon-rust/horizon/-/blob/main/packaging/server/releases-list-keys.txt
RELEASE_KEYS="m++JJAsVOqwwVfOArWR4yvwctB7mxJbeapvFs2ZcUfw="
ASSET="horizon-server-linux-x86_64.tar.gz"

die() {
  echo "fetch-horizon: $*" >&2
  exit 1
}

[ $# -eq 3 ] || die "usage: fetch-horizon.sh LIST_FILE VERSION OUT_DIR"
LIST=$1 VERSION=$2 OUT=$3

case "$VERSION" in
  '' | .* | *[!A-Za-z0-9._@+-]*) die "HORIZON_VERSION '$VERSION' isn't a release tag (or latest)" ;;
esac

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# The list is an envelope: a base64 payload and base64 Ed25519 signatures, each over
# "horizon dist v2 releases\n" followed by the decoded payload.
jq -er '.payload | strings' "$LIST" | base64 -d >"$TMP/payload" ||
  die "the releases list has no payload"
{
  printf 'horizon dist v2 releases\n'
  cat "$TMP/payload"
} >"$TMP/message"

signed=
for key in $RELEASE_KEYS; do
  # The raw 32-byte key in an Ed25519 SubjectPublicKeyInfo, the form OpenSSL reads.
  {
    printf '\060\052\060\005\006\003\053\145\160\003\041\000'
    printf '%s' "$key" | base64 -d
  } >"$TMP/key.der"
  while IFS= read -r sig; do
    printf '%s' "$sig" | base64 -d >"$TMP/signature" 2>/dev/null || continue
    if openssl pkeyutl -verify -rawin -pubin -keyform DER -inkey "$TMP/key.der" \
      -in "$TMP/message" -sigfile "$TMP/signature" >/dev/null 2>&1; then
      signed=yes
    fi
  done < <(jq -r '.signatures[]? | strings' "$LIST")
done
[ -n "$signed" ] || die "the releases list isn't signed by a Horizon release key; the download may have been tampered with"

jq -e '.format == 2 and .role == "releases"' "$TMP/payload" >/dev/null ||
  die "the releases list isn't a format 2 releases list"

# "latest": the newest Nightly that has a server build (of one day's, the later listed), as install.sh picks it.
if [ "$VERSION" = latest ]; then
  tag="$(jq -r --arg a "$ASSET" '
    reduce (.tags[]
      | select(.tag | test("^nightly-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9a-f]+$"))
      | select(any(.files[]?; .name == $a))) as $t
      (null; if . == null or ($t.tag[8:18] >= .[8:18]) then $t.tag else . end)
    // empty' "$TMP/payload")"
  [ -n "$tag" ] || die "the releases list offers no Nightly with $ASSET"
else
  tag="$VERSION"
fi

read -r sha size < <(jq -r --arg t "$tag" --arg a "$ASSET" '
  first(.tags[] | select(.tag == $t) | .files[]? | select(.name == $a) | "\(.sha256) \(.size)") // empty' \
  "$TMP/payload") || true
if [ -z "${sha:-}" ]; then
  available="$(jq -r --arg a "$ASSET" '[.tags[] | select(any(.files[]?; .name == $a)) | .tag] | join(", ")' "$TMP/payload")"
  die "$tag isn't in Horizon's releases list (only the latest Nightlies are kept: ${available:-none}); use HORIZON_VERSION=latest or one of those"
fi
[[ "$sha" =~ ^[0-9a-f]{64}$ && "$size" =~ ^[0-9]{1,15}$ ]] ||
  die "the releases list gives $tag no valid SHA-256 and size"

echo "Horizon releases list signature OK; downloading $tag ($ASSET)."

verified=
got=
while IFS= read -r base; do
  url="${base//\{tag\}/$tag}"
  url="${url//\{file\}/$ASSET}"
  [[ "$url" == https://* ]] || continue
  curl -fsSL --retry 3 --proto =https --proto-redir =https --max-filesize "$size" -o "$TMP/$ASSET" "$url" || continue
  [ "$(stat -c %s "$TMP/$ASSET")" = "$size" ] || continue
  got="$(sha256sum "$TMP/$ASSET" | cut -d' ' -f1)"
  if [ "$got" = "$sha" ]; then
    verified=yes
    break
  fi
done < <(jq -r '.bases[]? | strings' "$TMP/payload")
[ -n "$verified" ] || die "$ASSET of $tag doesn't match its SHA-256 (got ${got:-nothing}, expected $sha)"

mkdir -p "$OUT"
tar -xzf "$TMP/$ASSET" -C "$OUT" --strip-components=1
echo "$tag" >"$OUT/HORIZON_RELEASE"
echo "Horizon $tag installed."

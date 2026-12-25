#!/usr/bin/env bash
set -euo pipefail

# Upstream attaches the Linux AppImages to desktop-v* releases and GitHub
# records each asset's SHA-256 in the release API. The updater walks the
# releases newest-first, pins the newest one carrying both AppImages (a
# release's assets can lag its tag), and records the digests as SRI hashes in
# version.json for fetchurl.

REPO="Viren070/AIOStreams"
ASSET_API="https://api.github.com/repos/$REPO/releases"
VERSION_FILE="$(cd "$(dirname "$0")/../pkgs/aiostreams" && pwd)/version.json"

declare -A SYSTEM_TO_ASSET=(
  ["x86_64-linux"]="aiostreams-desktop-linux-x64.AppImage"
  ["aarch64-linux"]="aiostreams-desktop-linux-arm64.AppImage"
)

die() {
  echo "aiostreams: $*" >&2
  exit 1
}

if [[ $# -gt 1 ]]; then
  echo "usage: $0 [version]" >&2
  exit 2
fi

# Newest published desktop-v* release carrying both Linux AppImages; pages
# through the releases newest-first and stops at the first complete one.
find_latest() {
  local page tag
  for ((page = 1; page <= 10; page++)); do
    PAGE_JSON=$(curl -fsSL "$ASSET_API?per_page=100&page=$page") ||
      die "failed to fetch releases page $page"
    tag=$(jq -r '
      [ .[]
        | select(
            .draft == false
            and (.tag_name | test("^desktop-v[0-9]+(\\.[0-9]+){2}$"))
            and ([.assets[].name] | index("aiostreams-desktop-linux-x64.AppImage") != null)
            and ([.assets[].name] | index("aiostreams-desktop-linux-arm64.AppImage") != null)
          )
        | .tag_name ]
      | .[0]? // empty
    ' <<<"$PAGE_JSON")
    if [[ -n "$tag" ]]; then
      echo "$tag"
      return 0
    fi
    if [[ $(jq 'length' <<<"$PAGE_JSON") -lt 100 ]]; then
      return 1
    fi
  done
  return 1
}

if [[ $# -eq 1 ]]; then
  REQUESTED="${1#v}"
  RELEASE=$(curl -fsSL "$ASSET_API/tags/desktop-v$REQUESTED") ||
    die "no desktop-v$REQUESTED release"
  TAG=$(jq -er '.tag_name' <<<"$RELEASE")
  [[ "$TAG" == "desktop-v$REQUESTED" ]] || die "release tag is $TAG, not desktop-v$REQUESTED"
  NEW_VERSION="$REQUESTED"
else
  if ! TAG=$(find_latest); then
    die "no desktop-v* release carrying both Linux AppImages"
  fi
  RELEASE=$(curl -fsSL "$ASSET_API/tags/$TAG")
  NEW_VERSION="${TAG#desktop-v}"
fi

jq -er 'select(.draft == false and .prerelease == false) | .tag_name' <<<"$RELEASE" >/dev/null ||
  die "$TAG is a draft or prerelease"

OLD_VERSION=$(jq -r '.version' "$VERSION_FILE")

if [[ "$NEW_VERSION" != "$OLD_VERSION" ]]; then
  # Never move backwards: a newer tag whose AppImages are still uploading
  # simply isn't complete, so the current pin stays until a complete release
  # passes it.
  if [[ $(printf '%s\n' "$NEW_VERSION" "$OLD_VERSION" | sort -V | tail -n1) != "$NEW_VERSION" ]]; then
    echo "aiostreams: newest complete release ($NEW_VERSION) is older than the pinned $OLD_VERSION; keeping it"
    exit 0
  fi
fi

HASHES="{}"
for system in x86_64-linux aarch64-linux; do
  asset="${SYSTEM_TO_ASSET[$system]}"
  count=$(jq --arg asset "$asset" '[.assets[] | select(.name == $asset)] | length' <<<"$RELEASE")
  if [[ "$count" != 1 ]]; then
    die "$TAG carries $count $asset assets, expected 1"
  fi

  digest=$(jq -er --arg asset "$asset" '.assets[] | select(.name == $asset) | .digest' <<<"$RELEASE")
  if [[ ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    die "$asset has no valid SHA-256 digest"
  fi

  sri=$(nix hash convert --hash-algo sha256 --to sri "${digest#sha256:}")
  HASHES=$(jq --arg system "$system" --arg sri "$sri" '.[$system] = $sri' <<<"$HASHES")
done

jq -n --arg version "$NEW_VERSION" --argjson hashes "$HASHES" \
  '{ version: $version, hashes: $hashes }' >"$VERSION_FILE"

echo "aiostreams: $OLD_VERSION → $NEW_VERSION"

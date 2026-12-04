#!/usr/bin/env bash
# Show what apkg published for an EE, using plain registry API GET calls:
#   1. the image manifest (with apkg's io.ansible.ee.* annotations)
#   2. the referrers of that manifest (where the catalog is attached)
#   3. the catalog referrer's manifest
#   4. the catalog itself (a summary of it)
#
# Usage: ./show-manifests.sh quay.io/YOUR_USER/apkg-ee-test:0.1.0
#
# Public repositories need no login. For a private one, set
# REGISTRY_USER and REGISTRY_PASSWORD. Use SCHEME=http for a local
# plain-HTTP registry.
set -euo pipefail

ref="${1:?usage: $0 <registry>/<repository>:<tag>}"
scheme="${SCHEME:-https}"
host="${ref%%/*}"
rest="${ref#*/}"
repo="${rest%:*}"
tag="${rest##*:}"
base="${scheme}://${host}/v2/${repo}"

# Get a bearer token if the registry asks for one (quay.io, ghcr.io, ...).
auth=()
challenge="$(curl -s -o /dev/null -D - "${scheme}://${host}/v2/" | tr -d '\r' | grep -i '^www-authenticate: bearer' || true)"
if [[ -n "$challenge" ]]; then
  realm="$(sed -E 's/.*realm="([^"]+)".*/\1/' <<<"$challenge")"
  service="$(sed -E 's/.*service="([^"]+)".*/\1/' <<<"$challenge")"
  cred=()
  if [[ -n "${REGISTRY_USER:-}" ]]; then
    cred=(-u "${REGISTRY_USER}:${REGISTRY_PASSWORD:?set REGISTRY_PASSWORD too}")
  fi
  token="$(curl -fsS "${cred[@]}" "${realm}?service=${service}&scope=repository:${repo}:pull" | jq -r '.token // .access_token')"
  auth=(-H "Authorization: Bearer ${token}")
fi

get() { curl -fsS "${auth[@]}" "$@"; }

echo "== 1. Image manifest: GET /v2/${repo}/manifests/${tag}"
manifest="$(get -H 'Accept: application/vnd.oci.image.manifest.v1+json' "${base}/manifests/${tag}")"
jq '{mediaType, config: .config.mediaType, layers: (.layers | length), annotations}' <<<"$manifest"
digest="$(get -I -H 'Accept: application/vnd.oci.image.manifest.v1+json' "${base}/manifests/${tag}" \
  | tr -d '\r' | awk -F': ' 'tolower($1) == "docker-content-digest" {print $2}')"

echo
echo "== 2. Referrers of ${digest}"
if referrers="$(get "${base}/referrers/${digest}" 2>/dev/null)"; then
  echo "   (GET /v2/${repo}/referrers/${digest})"
else
  # Registries without the referrers API: apkg keeps the OCI fallback tag.
  fallback="${digest/:/-}"
  echo "   (no referrers API; GET /v2/${repo}/manifests/${fallback})"
  referrers="$(get -H 'Accept: application/vnd.oci.image.index.v1+json' "${base}/manifests/${fallback}")"
fi
jq '.manifests[] | {artifactType, digest, annotations}' <<<"$referrers"

catalog_digest="$(jq -r '[.manifests[] | select(.artifactType == "application/vnd.ansible.ee.catalog.v1+json")] | last | .digest // empty' <<<"$referrers")"
if [[ -z "$catalog_digest" ]]; then
  echo "no catalog referrer found" >&2
  exit 1
fi

echo
echo "== 3. Catalog manifest: GET /v2/${repo}/manifests/${catalog_digest}"
catalog_manifest="$(get -H 'Accept: application/vnd.oci.image.manifest.v1+json' "${base}/manifests/${catalog_digest}")"
jq '{artifactType, subject: .subject.digest, layers: [.layers[] | {mediaType, digest, size}]}' <<<"$catalog_manifest"

blob="$(jq -r '.layers[0].digest' <<<"$catalog_manifest")"
echo
echo "== 4. Catalog: GET /v2/${repo}/blobs/${blob} (summary)"
get -L "${base}/blobs/${blob}" | jq '{
  os: .os.pretty_name,
  python: .python.version,
  ansible_core: .ansible.core_version,
  collections: [.ansible.collections[] | "\(.namespace).\(.name) \(.version)"],
  python_packages: (.python.packages | length),
  system_packages: (.system_packages | length)
}'

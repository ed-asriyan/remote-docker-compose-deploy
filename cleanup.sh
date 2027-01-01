#!/usr/bin/env bash
# Deletes every version of the packages in $IMAGES but the one tagged `latest`.
# Needs: IMAGES (ghcr.io/<owner>/<name>:latest, one per line), OWNER_TYPE (Organization or User), TOKEN.
set -euo pipefail

api() {
  curl -fsS --retry 3 -H "Authorization: Bearer $TOKEN" -H 'Accept: application/vnd.github+json' \
    -H 'X-GitHub-Api-Version: 2022-11-28' "$@"
}

while IFS= read -r image; do
  path=${image#ghcr.io/}
  path=${path%:latest}
  owner=${path%%/*}
  name=${path#*/}
  kind=users
  [ "$OWNER_TYPE" = Organization ] && kind=orgs
  versions="${GITHUB_API_URL:-https://api.github.com}/$kind/$owner/packages/container/${name//\//%2F}/versions"

  # `latest` may be an index: its manifests are versions of the package too, without a tag, and
  # the image does not work without them.
  manifest=$(docker buildx imagetools inspect --raw "$image" < /dev/null)
  keep=$(printf '%s' "$manifest" | jq -c '[.manifests[]?.digest]')

  listed=$(api "$versions?per_page=100")
  if ! jq -e 'any(.[]; .metadata.container.tags | index("latest"))' <<< "$listed" > /dev/null; then
    echo "::warning::$path: no version is tagged latest among the newest 100, nothing is deleted"
    continue
  fi
  old=$(jq -r --argjson keep "$keep" \
    '.[] | select((.metadata.container.tags | index("latest") | not) and (.name as $d | $keep | index($d) | not)) | .id' <<< "$listed")
  for id in $old; do api -X DELETE "$versions/$id" > /dev/null; done
  echo "$path: deleted $(wc -w <<< "$old") old version(s)"
done <<< "$IMAGES"

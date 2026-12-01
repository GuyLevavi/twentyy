#!/usr/bin/env bash
# Append the release layer and the repo layer onto each base, registry-side.
#   bash ci/assemble.sh        in CI, or by hand with GITLAB_TOKEN set
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
say() { printf '\033[36m==>\033[0m %s\n' "$*"; }
die() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
[ -r local/ci.env ] || die "no local/ci.env (see ci/ci.env.example)"
while IFS='=' read -r k v; do
    [[ "$k" =~ ^[A-Z_]+$ ]] && printf -v "$k" '%s' "$v"
done < local/ci.env
: "${GITLAB_API:?}" "${PROJECT_ID:?}" "${PACKAGE:?}" "${BASE_REGISTRY:?}" "${BASE_TAG:?}" "${VARIANTS:?}" "${IMAGE:?}"
REL="$(cat RELEASE)"
COMMIT="${CI_COMMIT_SHORT_SHA:-$(git rev-parse --short=8 HEAD)}"
if [ -r local/ca-bundle.crt ]; then
    export SSL_CERT_FILE="$PWD/local/ca-bundle.crt" CURL_CA_BUNDLE="$PWD/local/ca-bundle.crt"
fi
W="$(mktemp -d)"

fetch() { # FILE: from the release's package, checked against its own list
    local auth=(--header "JOB-TOKEN: ${CI_JOB_TOKEN:-}")
    [ -n "${CI_JOB_TOKEN:-}" ] || auth=(--header "PRIVATE-TOKEN: ${GITLAB_TOKEN:?set GITLAB_TOKEN}")
    curl -fsSL --retry 3 --connect-timeout 20 "${auth[@]}" -o "$W/$1" \
        "$GITLAB_API/projects/$PROJECT_ID/packages/generic/$PACKAGE/$REL/$1" || die "cannot fetch $1 of $PACKAGE $REL"
    [ "$1" = SHA256SUMS ] || (cd "$W" && grep "  $1\$" SHA256SUMS | sha256sum -c --quiet) || die "$1 is damaged"
}
fetch SHA256SUMS
CRANE="$(command -v crane || true)"
if [ -z "$CRANE" ]; then
    fetch crane
    chmod +x "$W/crane"
    CRANE="$W/crane"
fi
if [ -n "${PUSH_USER_VAR:-}" ] && [ -n "$(printenv "$PUSH_USER_VAR")" ]; then
    # By hand: the user may be a literal like $app, and crane rereads this file.
    export DOCKER_CONFIG="$W/docker"
    mkdir -p -m 700 "$DOCKER_CONFIG"
    printf '{"auths":{"%s":{"auth":"%s"}}}\n' "${IMAGE%%/*}" \
        "$(printf '%s:%s' "$(printenv "$PUSH_USER_VAR")" "$(printenv "$PUSH_PASSWORD_VAR")" | base64 -w0)" > "$DOCKER_CONFIG/config.json"
fi

say "repo layer"
mkdir -p "$W/root/opt/twentyy/repo"
# No git: the job image may have none.
tar --exclude=./.git --exclude=./ci --exclude=./.gitlab-ci.yml -c . | tar -x -C "$W/root/opt/twentyy/repo"
tar --owner=0 --group=0 --sort=name --mtime=@1 --mode=u=rwX,g=rwX,o=rX -C "$W/root" -cf "$W/repo.tar" opt

env_args=()
while IFS= read -r l; do env_args+=(--env "$l"); done < <(grep -E '^[A-Z_][A-Z0-9_]*=' env)

for variant in $VARIANTS; do
    base="$BASE_REGISTRY/$variant:$BASE_TAG"
    digest="$("$CRANE" digest "$base")" || die "cannot read $base"
    store="$IMAGE:release-$REL-$variant-${digest:7:12}"
    if ! "$CRANE" manifest "$store" >/dev/null 2>&1; then
        say "$variant: release $REL onto ${digest:7:12}"
        [ -f "$W/twentyy-$REL.tar.gz" ] || fetch "twentyy-$REL.tar.gz"
        "$CRANE" append -b "$BASE_REGISTRY/$variant@$digest" -f "$W/twentyy-$REL.tar.gz" -t "$store"
    fi
    "$CRANE" config "$BASE_REGISTRY/$variant@$digest" > "$W/config"
    path="$(jq -r '[.config.Env[]? | select(startswith("PATH=")) | ltrimstr("PATH=")][0] // "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"' "$W/config")"
    start="$(jq -r '((.config.Entrypoint // []) + (.config.Cmd // [])) | join(" ")' "$W/config")"
    dir="$(jq -r '.config.WorkingDir // ""' "$W/config")"
    case "$variant" in vscode*) kind=vscode ;; *) kind=base ;; esac
    tag="$IMAGE:$variant-$COMMIT"
    say "$variant: $tag"
    "$CRANE" append -b "$store" -f "$W/repo.tar" -t "$tag" >/dev/null
    "$CRANE" mutate "$tag" -t "$tag" --entrypoint /opt/twentyy/repo/libexec/entrypoint "${env_args[@]}" \
        --env "PATH=/opt/twentyy/repo/bin:/opt/twentyy/current/bin:$path:/opt/twentyy/current/pythons" \
        --env "BASE_ENTRYPOINT=$start" --env "BASE_WORKDIR=$dir" --env "TWENTYY_START=$kind" \
        --label "twentyy.release=$REL" --label "twentyy.commit=$COMMIT" --label "twentyy.base=$digest" >/dev/null
    if [ -n "${CI_COMMIT_BRANCH:-}" ] && [ "${CI_COMMIT_BRANCH:-}" = "${CI_DEFAULT_BRANCH:-}" ]; then
        "$CRANE" tag "$tag" "latest-$variant"
        say "$variant: latest-$variant"
    fi
done

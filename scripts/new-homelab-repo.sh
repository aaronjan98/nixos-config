#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "Usage: new-homelab-repo <name> [--public]"
    echo ""
    echo "Creates a bare repo on sweetpea, a matching Forgejo repo, and wires"
    echo "up the post-receive hook so pushes to 'home' auto-sync to Forgejo."
    echo ""
    echo "Defaults to private. Pass --public for a public Forgejo repo."
    exit 1
}

[[ $# -lt 1 ]] && usage

NAME="$1"
VISIBILITY="${2:---private}"
FORGEJO_USER="aj"
FORGEJO_URL="https://git.aaronjanovitch.com"
# The name of the tea login, which is NOT the same as the git remote called
# "home" -- `tea logins list` shows it as "forgejo". Passing --login home fails
# with "Login name 'home' does not exist". Kept as a variable so the next drift
# is a one-line fix rather than a hunt.
FORGEJO_LOGIN="forgejo"
REPOS_DIR="/srv/git/repos"

: "${FORGEJO_TOKEN:?FORGEJO_TOKEN not set — open a new shell after nixos-rebuild switch}"

# One ssh -t for both steps, deliberately. Every sudo here needs a terminal to
# prompt on, and sudo caches credentials per-TTY, so a single session asks once.
# This was two calls and the second used plain `ssh`, whose sudo then failed
# with "a terminal is required"; set -e aborted the script *after* the bare repo
# had been created but before the hook or the Forgejo repo, leaving a repo that
# silently never mirrored. Found 2026-11-29 creating ntfy.git.
echo "==> Creating bare repo on sweetpea + installing sync hook: ${NAME}.git"
ssh -t sweetpea "set -e
  sudo -u git git init --bare ${REPOS_DIR}/${NAME}.git
  sudo mkdir -p ${REPOS_DIR}/${NAME}.git/hooks
  sudo ln -sf /srv/git/hooks/forgejo-sync ${REPOS_DIR}/${NAME}.git/hooks/post-receive
  test -L ${REPOS_DIR}/${NAME}.git/hooks/post-receive

  # Bare repos are owned git:git while aj is the one pushing to them by local
  # path (e.g. /opt/<svc> on sweetpea), so git refuses with "detected dubious
  # ownership" until the path is allowlisted. Every pre-existing repo has an
  # entry; a new one does not, and the error names a config command rather than
  # the reason, which sends you looking at permissions instead. Idempotent
  # enough -- a duplicate entry is harmless.
  git config --global --get-all safe.directory \
    | grep -qxF ${REPOS_DIR}/${NAME}.git \
    || git config --global --add safe.directory ${REPOS_DIR}/${NAME}.git"

echo "==> Creating Forgejo repo"
PRIVATE_FLAG=""
[[ "$VISIBILITY" == "--private" ]] && PRIVATE_FLAG="--private"

# Prefer tea, but fall back to the API: tea keeps its own copy of the token and
# that copy goes stale independently of $FORGEJO_TOKEN, failing with "access
# token does not exist" while the same token works fine against the API. Both
# were true on 2026-11-29.
if ! tea repos create --login "$FORGEJO_LOGIN" --name "$NAME" $PRIVATE_FLAG 2>/dev/null; then
    echo "    tea failed; creating via the API instead"
    PRIVATE_JSON=false
    [[ "$VISIBILITY" == "--private" ]] && PRIVATE_JSON=true
    curl -fsS -X POST \
        -H "Authorization: token ${FORGEJO_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{\"name\":\"${NAME}\",\"private\":${PRIVATE_JSON}}" \
        "${FORGEJO_URL}/api/v1/user/repos" >/dev/null
fi

echo ""
echo "Done. Add as remote with:"
echo "  git remote add home git@sweetpea-git:${REPOS_DIR}/${NAME}.git"
echo "  git push home main"
echo ""
echo "Forgejo: ${FORGEJO_URL}/${FORGEJO_USER}/${NAME}"

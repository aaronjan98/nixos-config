#!/usr/bin/env bash
set -euo pipefail

REPOS_DIR="/srv/git/repos"

# Use id_rsa (personal key, shared across machines) for homelab access.
# id_ed25519 is machine-specific and may not be authorized on the homelab yet.
IDENTITY_FILE="/home/aj/.ssh/id_rsa"
if [[ ! -f "$IDENTITY_FILE" ]]; then
  IDENTITY_FILE="/home/aj/.ssh/id_ed25519"
fi

KNOWN_HOSTS_FILE="${HOME}/.config/git-seed/known_hosts"
mkdir -p "$(dirname "$KNOWN_HOSTS_FILE")"

SSH_OPTS=(
  -i "$IDENTITY_FILE"
  -o IdentitiesOnly=yes
  -o StrictHostKeyChecking=accept-new
  -o "UserKnownHostsFile=${KNOWN_HOSTS_FILE}"
)

# sweetpea.home resolves over Tailscale/LAN. The public ssh.aaronjanovitch.com:2222
# port-forward broke (2026-12-12) — switched to the Tailscale path, which also
# avoids depending on an external port-forward at all.
BASE="ssh://git@sweetpea.home/srv/git/repos"
REPOS=(
  "Math-450A-Class-Notes ${BASE}/Math-450A-Class-Notes.git"
  "Prob-Stats-Notes ${BASE}/Prob-Stats-Notes.git"
  "aaronjan98 ${BASE}/aaronjan98.git"
  "amm ${BASE}/amm.git"
  "api_engineer_technical_exercise ${BASE}/api_engineer_technical_exercise.git"
  "art_generator-master ${BASE}/art_generator-master.git"
  "application_automation_puppeteer ${BASE}/application_automation_puppeteer.git"
  "arr-stack ${BASE}/arr-stack.git"
  "bitbroker_labs_technical_challenge ${BASE}/bitbroker_labs_technical_challenge.git"
  "blockchain-developer-bootcamp ${BASE}/blockchain-developer-bootcamp.git"
  "blockchain-developer-mentorship ${BASE}/blockchain-developer-mentorship.git"
  "clipper-video-summary-client ${BASE}/clipper-video-summary-client.git"
  "cooking ${BASE}/cooking.git"
  "crowdsale ${BASE}/crowdsale.git"
  "dapp_punks ${BASE}/dapp_punks.git"
  "diff_eqns_dyn_sys_jupyter_notebook ${BASE}/diff_eqns_dyn_sys_jupyter_notebook.git"
  "directional_fields ${BASE}/directional_fields.git"
  "dnsmasq-config ${BASE}/dnsmasq-config.git"
  "dotfiles ${BASE}/dotfiles.git"
  "ds_home ${BASE}/ds_home.git"
  "ecards ${BASE}/ecards.git"
  "egt-graph-cooperation ${BASE}/egt-graph-cooperation.git"
  "eth-todo ${BASE}/eth-todo.git"
  "fi_token ${BASE}/fi_token.git"
  "foundry-fund-me-f23 ${BASE}/foundry-fund-me-f23.git"
  "foundry-simple-storage-f23 ${BASE}/foundry-simple-storage-f23.git"
  "gordian-airline-api ${BASE}/gordian-airline-api.git"
  "gordian-corev1 ${BASE}/gordian-corev1.git"
  "infra-bootstrap ${BASE}/infra-bootstrap.git"
  "jan-token ${BASE}/jan-token.git"
  "job_search ${BASE}/job_search.git"
  "mayflower_dao ${BASE}/mayflower_dao.git"
  "mobius-anim ${BASE}/mobius-anim.git"
  "multiplayer-pong ${BASE}/multiplayer-pong.git"
  "music ${BASE}/music.git"
  "nifty-minter-backend ${BASE}/nifty-minter-backend.git"
  "nifty-minter-frontend ${BASE}/nifty-minter-frontend.git"
  "nixos-config ${BASE}/nixos-config.git"
  "nvim ${BASE}/nvim.git"
  "oreos-wireguard-config ${BASE}/oreos-wireguard-config.git"
  "password-store ${BASE}/password-store.git"
  "phase_portraits ${BASE}/phase_portraits.git"
  "pong ${BASE}/pong.git"
  "portfolio-resume ${BASE}/portfolio-resume.git"
  "portfolio-website ${BASE}/portfolio-website.git"
  "portfolio-website-2025 ${BASE}/portfolio-website-2025.git"
  "provenance-ai-backend ${BASE}/provenance-ai-backend.git"
  "provenance-ai-frontend ${BASE}/provenance-ai-frontend.git"
  "provenance-market-backend-v1 ${BASE}/provenance-market-backend-v1.git"
  "provenance-market-backend-v2 ${BASE}/provenance-market-backend-v2.git"
  "qwerty-services ${BASE}/qwerty-services.git"
  "raymer-homelab-docs ${BASE}/raymer-homelab-docs.git"
  "rr-address-list ${BASE}/rr-address-list.git"
  "rr-automl-tasks ${BASE}/rr-automl-tasks.git"
  "rr-geocodeapi-test-implementation ${BASE}/rr-geocodeapi-test-implementation.git"
  "rr-react-api-call ${BASE}/rr-react-api-call.git"
  "rr-roofing-reports ${BASE}/rr-roofing-reports.git"
  "rr-test-api ${BASE}/rr-test-api.git"
  "sauron-clipper-summary ${BASE}/sauron-clipper-summary.git"
  "scientific_computing ${BASE}/scientific_computing.git"
  "shellscripts ${BASE}/shellscripts.git"
  "solidity-prettier-conf ${BASE}/solidity-prettier-conf.git"
  "solidity_intensive ${BASE}/solidity_intensive.git"
  "sweetpea-nginx-config ${BASE}/sweetpea-nginx-config.git"
  "sweetpea-reverse-proxy ${BASE}/sweetpea-reverse-proxy.git"
  "tetris ${BASE}/tetris.git"
  "tftp-netboot-config ${BASE}/tftp-netboot-config.git"
  "tmux.conf ${BASE}/tmux.conf.git"
  "trad-mus-research-paper ${BASE}/trad-mus-research-paper.git"
  "vulnlab ${BASE}/vulnlab.git"
  "web3.js ${BASE}/web3.js.git"
  "zettelkasten ${BASE}/zettelkasten.git"
)

echo "==> Seeding git repos into $REPOS_DIR"

sudo mkdir -p "$REPOS_DIR"
sudo chown -R git:git /srv/git || true
sudo chmod 2775 "$REPOS_DIR" || true
# /srv/git itself needs to be traversable by the git group, otherwise
# group members (e.g. aj) can't reach the bare repos to update them —
# clone works (via /tmp + sudo cp -a) but `git remote update` doesn't.
sudo chmod 2750 /srv/git || true

umask 002

failed=()

for entry in "${REPOS[@]}"; do
  read -r name url <<<"$entry"
  dest="$REPOS_DIR/$name.git"

  if sudo test -d "$dest"; then
    echo "--> Updating mirror: $name"
    # Pre-emptively widen group perms — existing object dirs may have been
    # created with stricter modes that block unpack-objects when running as aj.
    sudo chmod -R g+rwX "$dest" 2>/dev/null || true
    # Some repos were created with `git init --bare` instead of `clone --mirror`
    # and have no 'origin' configured. Add it with mirror semantics if missing,
    # otherwise just refresh the URL.
    if git -c safe.directory="$dest" --git-dir="$dest" \
        remote get-url origin >/dev/null 2>&1; then
      git -c safe.directory="$dest" --git-dir="$dest" \
        remote set-url origin "$url" || true
    else
      git -c safe.directory="$dest" --git-dir="$dest" \
        remote add --mirror=fetch origin "$url" || true
    fi
    if ! GIT_SSH_COMMAND="ssh ${SSH_OPTS[*]}" \
        git -c safe.directory="$dest" --git-dir="$dest" remote update --prune; then
      echo "WARN: failed to update $name — skipping."
      failed+=("$name")
      continue
    fi
  else
    echo "--> Cloning mirror: $name"
    tmp="$(mktemp -d)"

    if ! GIT_SSH_COMMAND="ssh ${SSH_OPTS[*]}" \
        git clone --mirror "$url" "$tmp/$name.git"; then
      echo "WARN: failed to clone $name — skipping."
      rm -rf "$tmp"
      failed+=("$name")
      continue
    fi

    sudo cp -a "$tmp/$name.git" "$dest"
    rm -rf "$tmp"
  fi

  sudo chown -R git:git "$dest"
  sudo chmod -R g+rwX "$dest"
done

if [[ ${#failed[@]} -gt 0 ]]; then
  echo ""
  echo "WARN: The following repos could not be mirrored (fix on homelab and rerun):"
  for r in "${failed[@]}"; do
    echo "  - $r"
  done
fi

echo "==> Done."

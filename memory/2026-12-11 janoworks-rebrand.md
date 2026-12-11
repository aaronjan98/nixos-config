# 2026-12-11 — Janoworks: rebranding ai.home, and the injection points nobody uses

The Open WebUI at `ai.home` is the household's front door and was called "Open
WebUI" nowhere in conversation. Renamed it to **Janoworks**. The workflow half
of the day is in `voice-assistant/memory/2026-12-11 attachments-stores-and-the-apollo-dead-end.md`.

## Licence first, because it governs this

Open WebUI's clause 4 forbids altering its branding, **with a carve-out at 4(i)**
for deployments whose end users do not exceed fifty in any rolling thirty-day
period. Four people is well inside it, so this is the exemption written for this
case rather than a grey area.

The remediation if `ai.home` is ever opened wider is **to stop importing
`modules/janoworks.nix`**. That is the entire undo, and it is the reason the
rebrand is a module rather than an edit to `ollama.nix`.

Upstream's own LICENCE-reminder comments are preserved verbatim — the first
build rewrote them into "LICENSE covers this Janoworks splash logo", which is
rewording someone else's legal notice to name us.

## `FRONTEND_BUILD_DIR`, not `STATIC_DIR` — this is the load-bearing fact

`STATIC_DIR` is a trap. On **every start** Open WebUI deletes every file in it
and repopulates from `$FRONTEND_BUILD_DIR/static` (`config.py:98-141`), then
re-copies `favicon.png`, `splash.png` and `loader.js` over the top. Marks placed
in `STATIC_DIR` survive exactly until the next restart — and because each copy
sits in a bare `except`, pointing it at a read-only store path **fails
silently**.

So the frontend build is the only durable place. It is reached through
`pkgs.open-webui.frontend` (passthru) and **copied**, so an open-webui bump
costs a file copy, not an npm build. The path is set in `makeWrapperArgs`
because nixpkgs bakes `--set FRONTEND_BUILD_DIR` into `bin/open-webui`, which
beats anything systemd puts in the unit environment.

`WEBUI_NAME` alone is insufficient: `env.py:936-938` appends `" (Open WebUI)"`
to any custom value, with no env var to disable it. Hence the three-line
`postPatch`.

## The injection points I initially said did not exist

I told AJ a persistent description under the model name needed a frontend fork
and was not worth it. **Wrong.** Open WebUI ships two injection points it loads
from `/static` and leaves empty:

```html
<script src="/static/loader.js" defer crossorigin="use-credentials">
<link rel="stylesheet" href="/static/custom.css" crossorigin="use-credentials" />
```

No fork, no npm build — and the frontend derivation added for the icons already
copies files into exactly that directory. The data was there too: the picker
already hands each model's `description` to a Tooltip, so it reaches the client.

`loader.js` anchors on the greeting's **shape** (a `div.text-2xl` inside a
centring `flex-col`), re-derived each pass rather than on a minified class name.
The MutationObserver is rAF-debounced with a conditional write, because our own
insertion retriggers it and an unconditional write is an infinite loop. Verified
live in the browser: follows a switch between workflows with no reload, removes
a stale description when moving to a model that has none.

## Guards, because two of these could have failed silently

- **The rename asserts its own outcome.** `--replace-fail` aborts on a changed
  string and the icon loop aborts on a missing counterpart, but `grep | xargs -r`
  matches nothing → runs nothing → **build succeeds having renamed nothing**,
  with stock branding quietly returning on a bump. It now greps `index.html` for
  the title it was trying to produce.
- **`add_header` is not additive across levels.** Adding `Cache-Control` to a new
  `location /static/` on sweetpea would have discarded all five security headers
  inherited from `snippets/ssl.conf` (included at **http{} level**). Re-declared
  them; verified HSTS and the rest survive.

## Two things that were quietly costing something

- **`ENABLE_VERSION_UPDATE_CHECK`** was on: the server polled `api.github.com`
  per request to show a popup advertising an upgrade nobody in the house can
  action — it is a rebuild on this machine, not a click. Off now, in
  `ollama.nix` rather than `janoworks.nix` so it survives dropping the rebrand.
- **`/static` had no `Cache-Control`** — only ETag/Last-Modified, so browsers
  applied heuristic freshness (~10% of file age) and invented their own expiry.
  That is why a new `loader.js` reached AJ and not Dennis, and why a replaced
  favicon stuck in Firefox on a phone. Now `max-age=300, must-revalidate`,
  scoped to `/static` only — the hashed `/_app/` bundles stay cacheable.

## Worth knowing

**nginx on sweetpea is a container, not a host service.** `/etc/nginx` is
bind-mounted in, so editing on the host is right, but `sudo nginx -t` fails with
"command not found". Test and reload through docker — and `aj` has docker access
there without sudo:

```sh
docker exec nginx nginx -t
docker exec nginx nginx -s reload
```

Only the `install` into `/etc/nginx` needs sudo.

## Open questions / next steps

- [ ] **Did the descriptions actually appear for Dennis** after a hard refresh?
      If not, the remaining theory is that his new-chat screen shows a different
      greeting than AJ's, with no workflow name for the script to anchor to.
- [ ] `default_locale` is empty, so Open WebUI follows `navigator.language` — a
      fresh browser rendered the login page in Portuguese. `DEFAULT_LOCALE =
      "en-US"` would pin it.
- [ ] Not pinned to a nixpkgs rev deliberately: every step of the rebrand fails
      the build loudly on an upstream change, which is a better trade than an
      un-updated web app holding the household's chat history.
- [ ] The two laptops keep regenerating `tools/workspace/Repositories/` for each
      other — still unresolved, still blocking clean pulls.

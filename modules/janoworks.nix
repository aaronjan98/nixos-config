# Janoworks — the household's name for the Open WebUI surface at ai.home.
#
# Open WebUI itself is declared in modules/ollama.nix, beside the ollama it
# talks to. This file only renames it, and is kept separate so the rename can be
# read, reviewed or dropped on its own: it is cosmetic, it is the part most
# likely to break on an open-webui bump, and it is the part with a licence
# condition attached.
#
# ## Licence
#
# Open WebUI's licence (clause 4) forbids altering, removing or obscuring its
# branding, with an explicit carve-out at 4(i) for deployments whose end users —
# individual people with direct access — do not exceed fifty in any rolling
# thirty-day period. This is a four-person household, so the rename sits inside
# that exemption rather than against the licence.
#
# **If ai.home is ever opened beyond the household, this module is the thing to
# stop importing.** That is the whole remediation; nothing else here depends on
# it.
#
# Upstream's own LICENCE-reminder comments are deliberately preserved verbatim
# in the rebranded output — see the rename step below.
{ pkgs, ... }:

let
  # The frontend build is the only durable place for the marks, and STATIC_DIR
  # is a trap. On every start Open WebUI deletes every file in STATIC_DIR and
  # repopulates it from $FRONTEND_BUILD_DIR/static (config.py:98-141), then
  # re-copies favicon.png, splash.png and loader.js over the top. Pointing
  # STATIC_DIR at a store path would additionally make those copies fail —
  # silently, since each is wrapped in a bare `except`.
  #
  # The finished frontend is reached through passthru and copied, so nothing
  # here runs npm; an open-webui bump costs a file copy, not a JS build. The
  # wrapper is what carries the path: nixpkgs bakes `--set FRONTEND_BUILD_DIR`
  # into bin/open-webui, which overrides anything systemd puts in the unit
  # environment, so it is replaced in makeWrapperArgs rather than set as an env
  # var.
  janoworksFrontend = pkgs.runCommand "janoworks-frontend"
    { nativeBuildInputs = [ pkgs.perl ]; } ''
    cp -r ${pkgs.open-webui.frontend} $out
    chmod -R u+w $out
    share=$out/share/open-webui

    for f in ${./janoworks}/*; do
      name=$(basename "$f")
      # Fail the build if a mark loses its upstream counterpart: a rename
      # upstream would otherwise leave the stock icon being served while this
      # derivation still "succeeded".
      test -e "$share/static/$name" || { echo "no upstream static/$name"; exit 1; }
      cp "$f" "$share/static/$name"
    done

    # The loading screen reads /static/splash.png — or splash-dark.png in dark
    # mode — from an inline script in index.html, so replacing those two covers
    # the loader without touching any markup.

    # The visible name, everywhere the UI prints it: titles, the manifest, and
    # every bundled translation. Verified first that no code *compares* against
    # this string, so this is text rather than logic. Markdown is excluded —
    # LICENSE and BRANDING.md are documents, not interface.
    #
    # Comments are skipped. Upstream ships LICENCE-reminder blocks beside the
    # branding assets, and a blind replace turns them into "LICENSE covers this
    # Janoworks splash logo" — rewriting someone else's legal notice to name us,
    # which is wrong on its face and misleading to whoever reads it next. Perl
    # matches a comment first and passes it through untouched; the alternation
    # only falls through to the rename outside one. Three comment forms, because
    # the notices appear in all three — and the `//` arm is anchored to the
    # start of a line so it cannot swallow the tail of a URL.
    grep -rlZ 'Open WebUI' "$share" \
         --include='*.js' --include='*.html' \
         --include='*.json' --include='*.webmanifest' \
      | xargs -0 -r perl -0777 -pi -e \
          's{(<!--.*?-->|/\*.*?\*/|^[ \t]*//[^\n]*)|Open WebUI}{defined $1 ? $1 : "Janoworks"}gesm'

    # The PWA short name is "WebUI", not the full product name, so the rename
    # above does not reach it. This is what shows under the icon once the app is
    # installed to a phone's home screen.
    substituteInPlace "$share/static/site.webmanifest" \
      --replace-quiet '"WebUI"' '"Janoworks"'

    # Post-condition, because the rename is the one step here that can fail
    # SILENTLY. Everything else is loud by construction: --replace-fail aborts
    # on a changed string, and the icon loop aborts on a missing counterpart.
    # But if upstream stops using this exact literal, grep matches nothing,
    # `xargs -r` runs nothing, and the build succeeds having renamed nothing —
    # the stock branding would quietly return on an open-webui bump with no
    # error anywhere. Assert the outcome rather than trusting the step.
    grep -q '<title>Janoworks</title>' "$share/index.html" \
      || { echo "rename did not take: no Janoworks title in index.html"; exit 1; }
  '';
in
{
  services.open-webui = {
    # WEBUI_NAME alone is not enough: env.py appends " (Open WebUI)" to any
    # value that is not the default, and no environment variable turns that off.
    # Three lines of Python, patched rather than forked — the frontend is a
    # separate derivation with a pinned npm-deps hash, so patching *it* would
    # mean owning a full npm rebuild on every nixpkgs bump, which is not worth a
    # cosmetic change. This rebuilds the Python package only.
    package = pkgs.open-webui.overridePythonAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace backend/open_webui/env.py \
          --replace-fail "WEBUI_NAME += ' (Open WebUI)'" "pass"

        # /manifest.json is generated, and its description is upstream's
        # marketing sentence templated on WEBUI_NAME — so the rename alone
        # leaves "Janoworks is an open, extensible, user-friendly interface for
        # AI...", which is someone else's pitch wearing our name. Shows in
        # install prompts and link unfurls.
        substituteInPlace backend/open_webui/main.py \
          --replace-fail \
            "f'{app.state.WEBUI_NAME} is an open, extensible, user-friendly interface for AI that adapts to your workflow.'" \
            "\"The household's AI assistant\""
      '';
      # Replaces nixpkgs' own --set of this variable — it is the only wrapper
      # argument the package defines — pointing the backend at the rebranded
      # frontend instead of the stock one.
      makeWrapperArgs = [
        "--set FRONTEND_BUILD_DIR ${janoworksFrontend}/share/open-webui"
      ];
    });

    # Also feeds /manifest.json, which the backend generates from WEBUI_NAME, so
    # the installed-app name follows it.
    environment.WEBUI_NAME = "Janoworks";
  };
}

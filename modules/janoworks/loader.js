// Show each workflow's description under its name on the new-chat screen.
//
// Open WebUI already carries a connected model's `description` — the shim sends
// it in /v1/models, and the picker uses it for a hover tooltip — but nothing
// renders it as text. A tooltip is no use to someone deciding which of six
// workflows they want, so this puts it under the title.
//
// This file is one of two injection points Open WebUI ships empty and loads
// from /static (the other is custom.css, which styles what this inserts):
//
//     <script src="/static/loader.js" defer crossorigin="use-credentials">
//
// Using it means no fork and no npm build — the frontend derivation copies this
// file in beside the icons. The cost is that it reads the rendered DOM, so an
// upstream restructure can stop it working. The failure is cosmetic and silent
// by design: no description appears, nothing else breaks.
(() => {
  'use strict';

  const MARK = 'data-janoworks-desc';

  // Keyed by both name and id: the heading renders the display name ("Stores"),
  // while the id ("groceries") is what everything else refers to.
  async function descriptionsByLabel() {
    const res = await fetch('/api/models', { credentials: 'include' });
    if (!res.ok) return null; // 401 on the login page, which also loads this
    const body = await res.json();
    const map = new Map();
    for (const m of body.data || body) {
      if (!m || !m.description) continue;
      if (m.name) map.set(m.name, m.description);
      if (m.id) map.set(m.id, m.description);
    }
    return map.size ? map : null;
  }

  // The greeting is <div.text-2xl> (icon + name row) inside a flex-col that
  // centres the whole block. Anchoring on that shape rather than on a minified
  // class name, and re-deriving it each pass, is what survives a re-render.
  function apply(descriptions) {
    for (const heading of document.querySelectorAll('div.text-2xl')) {
      const row = heading.parentElement;
      const col = row && row.parentElement;
      if (!col || !col.classList.contains('flex-col')) continue;

      const description = descriptions.get(heading.textContent.trim());
      let el = col.querySelector(`:scope > [${MARK}]`);

      // Switching to a model with no description must remove a stale one.
      if (!description) {
        if (el) el.remove();
        continue;
      }
      if (!el) {
        el = document.createElement('div');
        el.setAttribute(MARK, '');
        row.insertAdjacentElement('afterend', el);
      }
      // Only write on an actual change. This runs from a MutationObserver that
      // our own insertion also triggers, so an unconditional write is a loop.
      if (el.textContent !== description) el.textContent = description;
    }
  }

  function watch(descriptions) {
    let queued = false;
    const run = () => {
      queued = false;
      apply(descriptions);
    };
    new MutationObserver(() => {
      if (queued) return;
      queued = true;
      requestAnimationFrame(run);
    }).observe(document.body, { childList: true, subtree: true });
    apply(descriptions);
  }

  (async () => {
    let descriptions;
    try {
      descriptions = await descriptionsByLabel();
    } catch {
      return; // never let this break the page it is decorating
    }
    if (!descriptions) return;
    if (document.body) watch(descriptions);
    else addEventListener('DOMContentLoaded', () => watch(descriptions), { once: true });
  })();
})();

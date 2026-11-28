---
description: Update the official MacRay GitHub Pages landing page (docs/index.html), validate HTML and privacy, and push to origin/main.
---

# `/site` — Autonomous MacRay Website Update Workflow

Execute the official MacRay landing-page update autonomously inside `~/Documents/MacRay` following the **`macray-website`** skill (`.agents/skills/macray-website/SKILL.md`):

1. Read `.agents/skills/macray-website/SKILL.md` and `.agents/rules/macray-core.md`.
2. Apply the requested copy, version badge, animation, or visual upgrades to the self-contained `docs/index.html` while preserving Apple-style Liquid Glass Light/Dark themes, `prefers-reduced-motion`, interactive Hero demo, and verified download/support links. Ensure `docs/.nojekyll` remains present.
3. Run the HTML balanced-tag check and strict zero-secrets/zero-PII privacy audit on `docs/index.html`.
4. Commit and push to `origin/main` so GitHub Pages updates automatically, then report back in Russian with a reminder to hard-refresh `https://kingkemal.github.io/MacRay/` after ~1 minute.

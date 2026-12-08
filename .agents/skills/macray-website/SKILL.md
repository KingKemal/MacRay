---
name: macray-website
description: >-
  Procedure for editing, validating, and deploying the official MacRay GitHub Pages landing page in docs/index.html.
  Use this skill whenever the user asks to update website copy, version badges, animations, Liquid Glass visuals,
  Light/Dark themes, interactive demos, or support links on https://kingkemal.github.io/MacRay/.
---

# MacRay Official Website Runbook

Use this workflow when updating the MacRay landing page hosted from `main:/docs` on GitHub Pages (`https://kingkemal.github.io/MacRay/`).

## 1. Architecture & Design Standards
- **Single-file, zero-build**: Keep `docs/index.html` 100% self-contained (inline CSS + inline ES5-compatible JS, system `-apple-system` / `SF Pro` typography, SVG data-URI favicon) alongside `docs/.nojekyll`. Never introduce external build steps or CDN dependencies that could break GitHub Pages.
- **Apple Product-Page Liquid Glass Aesthetic**:
  - Maintain full **Light and Dark** theme support (`prefers-color-scheme: light/dark` + header toggle persisted in `localStorage` with zero-flash head script).
  - Light Mode: crisp luminous frosted white surfaces, high-contrast charcoal ink (`#14171F`), slate secondary labels (`#474F5E`), vibrant Apple Blue pills (`#007AFF` → `#0062E6`).
  - Dark Mode: balanced obsidian Liquid Glass with translucent cards and diagonal specular highlights.
  - Preserve smooth `IntersectionObserver` scroll-reveal cascades, top hairline scroll-progress indicator, interactive Hero 3D-tilt Liquid Glass popover demo, cursor-following specular glow on Bento cards (`--mouse-x`, `--mouse-y`), and full `@media (prefers-reduced-motion: reduce)` compliance.
- **Maintainable Release Data (`docs/changelog-data.js`)**:
  - Update `latestVersion`, `latestBuild`, and prepend the new release object to `window.MACRAY_SITE_DATA.releases` in `docs/changelog-data.js` whenever publishing a new release; `docs/index.html` renders the `#changelog` timeline and hero version badge automatically via safe DOM APIs.
- **Safe DOM Updates**: Build dynamic demo and changelog DOM nodes with `document.createElement` / `textContent` (avoid `innerHTML`).

## 2. Verified Content & Privacy Invariants
- Keep copy in natural, honest **Russian** reflecting MacRay's vibe-coding and hands-on macOS experimentation story.
- Preserve verified links:
  - Primary CTA: `https://github.com/KingKemal/MacRay/releases/latest`
  - Repository: `https://github.com/KingKemal/MacRay`
  - Official studio identity: **KMLD MUSIC LAB** (`https://kingkemal.github.io/MacRay/`, `https://github.com/KingKemal/MacRay/issues`).
- **Zero secrets or private PII**: Never include API keys, tokens, passwords, personal emails, personal names, bank cards, crypto wallets, phone numbers, IIN, or IBAN anywhere under `docs/`.

## 3. HTML Structure & Privacy Validation
Run a local Python validation check after every edit to `docs/index.html`:
```bash
python3 -c '
import re, html.parser
src = open("docs/index.html", encoding="utf-8").read()
assert "https://github.com/KingKemal/MacRay/releases/latest" in src
assert "https://github.com/KingKemal/MacRay" in src
assert "prefers-color-scheme: dark" in src
assert "prefers-reduced-motion: reduce" in src
for pat in [r"AIzaSy[0-9A-Za-z_-]{15,}", r"gsk_[0-9A-Za-z]{15,}", r"sk-[0-9A-Za-z]{15,}", r"AQ\.[0-9A-Za-z_-]{15,}", r"KZ[0-9A-Z]{16,}", r"\+7[\s\-]?\d{3}"]:
    assert not re.search(pat, src), f"Forbidden pattern matched: {pat}"
voids = {"meta","link","br","hr","img","input","source","area","base","col","embed","param","track","wbr"}
stack = []
class P(html.parser.HTMLParser):
    def handle_starttag(self, tag, attrs):
        if tag not in voids: stack.append(tag)
    def handle_endtag(self, tag):
        assert stack and stack[-1] == tag, f"Tag mismatch on </{tag}>"
        stack.pop()
P().feed(src)
assert not stack, f"Unclosed tags: {stack}"
print(f"HTML_AND_AUDIT_PASS: {len(src)} bytes")
'
```

## 4. Commit & Push
```bash
git status --short
git add docs/index.html docs/.nojekyll
git commit -m "Update MacRay landing page"
git push origin main
```
Reply to the user in **Russian** summarizing the updates and reminding them to hard-refresh (`⌘ + ⇧ + R`) `https://kingkemal.github.io/MacRay/` after ~1 minute.

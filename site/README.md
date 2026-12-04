# ZapTicket landing page

A single self-contained page (`index.html`, ~90 KB, ~26 KB gzipped, no external requests) with a live, typeable demo of ZapTicket.

## Files

| File | What it is |
|---|---|
| `index.html` | **The page to upload.** Built output: don't edit by hand. |
| `og.jpg` | Social preview image (1200×630). Upload next to `index.html`. |
| `install.sh` | Terminal installer served at `https://zapticket.oknice.dev/install.sh`. Upload next to `index.html`. |
| `index.template.html` | Page source (HTML, CSS, demo). |
| `parser.src.js` | JavaScript port of `Sources/ZapTicketCore/CommandParser.swift`. |
| `build.mjs` | Inlines the parser into the template, producing `index.html`. |
| `tests/parser.test.mjs` | Checks the parser in `index.html` against the Swift app. |
| `tests/parser-fixtures.json` | What the real Swift parser does on 68 inputs (exported by a Swift test). |

## Build and test

```bash
node site/build.mjs                 # → site/index.html
node site/tests/parser.test.mjs     # demo parser vs. the Swift app
```

If you change `CommandParser.swift`, re-export the fixtures and re-run the test. A mismatch means the demo would show something the app doesn't do:

```bash
ZT_EXPORT_FIXTURES=1 swift test --filter exportParityFixtures
node site/tests/parser.test.mjs
```

Preview locally: `python3 -m http.server 4173 --directory site`, then open http://localhost:4173.

## Before you publish

1. **Preview image URL.** The page points social previews at `https://zapticket.oknice.dev/og.jpg` (plus `og:url` and a canonical link). If the address changes, update those tags in `index.template.html` and rebuild.
2. **Push to `main`.** Cloudflare Workers Builds deploys the site automatically: it runs `node site/build.mjs` and serves `site/` as static assets (config: `wrangler.jsonc` in the repo root). `site/.assetsignore` keeps everything except `index.html`, `og.jpg` and `install.sh` off the site. The one-liner on the page and in the DMG read-me fetches `install.sh` from there.
   Check it afterwards: `curl -fsSL https://zapticket.oknice.dev/install.sh | head -3` should print the script's first lines.
3. **Add the page to the README and release notes**, so people coming from GitHub find it.

## Checking it worked (no trackers needed)

**Speed and accessibility.** Run Lighthouse in Chrome DevTools (Lighthouse tab → Mobile and Desktop) on the live URL. Targets: Performance ≥ 95, Accessibility ≥ 95, CLS ≈ 0. Locally I measured LCP ≈ 0.27 s, no long tasks, and no requests besides the page itself. Lighthouse itself wasn't run.

**Link previews.** Paste the live URL into a Slack DM to yourself, an iMessage, and the X composer. Check that the image, title and description show up. If an old preview sticks, add `?v=2` to the URL.

**Safari and Firefox.** I tested in Chromium only. Open the page in Safari and Firefox and try the demo, both by typing yourself and by pressing ⇧ + ⇧.

**The 5-second test.** Show the page to 3–5 people who've never heard of ZapTicket for 5 seconds, then hide it. Ask:
1. What does this do?
2. Who is it for?
3. Where would you click to get it?

If two or more can't answer the first question, the headline needs work, not the design.

**Downloads.** GitHub counts every download of each release file:

```bash
gh api repos/oknicedev/zapticket/releases --jq '.[] | .tag_name as $t | .assets[] | "\($t)  \(.name)  \(.download_count)"'
```

Note the numbers before you share the page, then compare after a week.

**Where visitors come from.** GitHub keeps 14 days of traffic data for the repo:

```bash
gh api repos/oknicedev/zapticket/traffic/popular/referrers
gh api repos/oknicedev/zapticket/traffic/views
```

## What the demo is (and isn't)

- The projects and issues are made up for a generic software company (API, WEB, IOS, PAY, AUTH…). Nothing typed into the demo leaves the browser, and pasted images stay local.
- The command language is the app's real one, ported and checked against the Swift code. Sizes, timings, wording, hints and key caps are taken from `LauncherView.swift` and `CommandField.swift`.
- The "browser" window is an illustration, not YouTrack. The page uses no YouTrack logos and says it isn't affiliated with JetBrains.


# Section screenshots

Before/after screenshots of page sections at desktop (1440 px), tablet (820 px) and phone (390 px), as used for the 2026-11-30 spacing fixes. Windows, Chrome (or Edge), and the LocalWP site running.

1. List the sections in a jobs file: `<name> <url> <css selector> [padding px]` per line. Section IDs such as `#home-hero` are the containers' CSS IDs. `jobs-spacing.txt` is an example.
2. Before changing anything:
   ```
   powershell -File scripts\capture\shoot.ps1 -Jobs scripts\capture\jobs-spacing.txt -Scale 1 -OutDir <somewhere>\before
   ```
3. Make the change, then the same with `-OutDir <somewhere>\after` (keep `-Scale 1`).
4. One sheet per section (rows for the three widths, before beside after):
   ```
   scripts/wp eval-file scripts/capture/compose.php <somewhere>/before <somewhere>/after <somewhere>/sheets "1-hero=1. Homepage hero" "2-compare=2. Comparison"
   ```
   `compose.php` runs through WP-CLI only for the site's PHP, which has GD.

Keep the screenshots out of the repo.

## Marketing stills (docs/SHOT-LIST.md)

`jobs-shotlist.txt` holds the shot-list stills, with the steps for each in `steps/`:

```
powershell -ExecutionPolicy Bypass -File scripts\capture\shoot.ps1 -Jobs scripts\capture\jobs-shotlist.txt -OutDir <somewhere>
```

(`-ExecutionPolicy Bypass` applies to that one run only; leave it out if your policy already allows local scripts.)

Options at the end of a job line, as `option=value`:

- **`user=<login>`** signs in as an existing user. `session.php` creates a WordPress session for that user through `scripts/wp` (the same cookies a normal login sets) and ends it when the run finishes; unused, it expires after 30 minutes. No password is read, stored or changed.
- **`widths=1440`** limits the widths (any of 1440, 820, 390).
- **`steps=<file>`** runs steps after the page loads and before each capture: `waitfor <selector>`, `click <selector>`, `type <text>`, `key Enter|Tab|Escape`, `wait <ms>`, `js <expression>`. A selector starting `preview|` looks inside Elementor's editor preview.

A selector of `viewport` captures the screen instead of one element. `-Scale` sets pixel density: 2 by default, so a 1440 px capture is 2880 px wide (`-Scale 1` for the spacing sheets).

In the Elementor editor, select an element with `js $e.run('document/elements/select', { container: elementor.getContainer('<element id>') })`: a synthetic click on the preview only hovers it. Elementor 4's optimized markup has no `.elementor-widget-container`, so click the element itself.

## Why it works this way

- **Exact widths through DevTools.** Headless Chrome's own `--screenshot` will not make its window narrower than about 500 px, so phone shots come out wrong. `shoot.ps1` drives Chrome through its DevTools protocol instead: it sets the viewport (phone width with mobile emulation), reads the section's position with JavaScript, and captures just that box, so nothing needs measuring by hand and positions are right after a change.
- **Lazy-loaded backgrounds.** Elementor does not load a section's background images until the section has scrolled into view (it adds `e-lazyloaded`). A capture never scrolls, so dark cards come out white. `shoot.ps1` adds `e-lazyloaded` to every top-level container before capturing, which is the state a visitor sees after scrolling.
- **Not the browser pane for checks either.** The same lazy loading means a hidden Claude browser pane shows those backgrounds as missing too: it does not render, so the observer never fires. That is not a site bug.
- **Overflow check.** If a page is wider than the viewport, the output line ends in `OVERFLOW scrollWidth=...`.

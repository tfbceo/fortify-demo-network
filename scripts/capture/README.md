# Section screenshots

Before/after screenshots of page sections at desktop (1440 px), tablet (820 px) and phone (390 px), as used for the 2026-11-30 spacing fixes. Windows, Chrome (or Edge), and the LocalWP site running.

1. List the sections in a jobs file: `<name> <url> <css selector> [padding px]` per line. Section IDs such as `#home-hero` are the containers' CSS IDs. `jobs-spacing.txt` is an example.
2. Before changing anything:
   ```
   powershell -File scripts\capture\shoot.ps1 -Jobs scripts\capture\jobs-spacing.txt -OutDir <somewhere>\before
   ```
3. Make the change, then the same with `-OutDir <somewhere>\after`.
4. One sheet per section (rows for the three widths, before beside after):
   ```
   scripts/wp eval-file scripts/capture/compose.php <somewhere>/before <somewhere>/after <somewhere>/sheets "1-hero=1. Homepage hero" "2-compare=2. Comparison"
   ```
   `compose.php` runs through WP-CLI only for the site's PHP, which has GD.

Keep the screenshots out of the repo.

## Why it works this way

- **Exact widths through DevTools.** Headless Chrome's own `--screenshot` will not make its window narrower than about 500 px, so phone shots come out wrong. `shoot.ps1` drives Chrome through its DevTools protocol instead: it sets the viewport (phone width with mobile emulation), reads the section's position with JavaScript, and captures just that box, so nothing needs measuring by hand and positions are right after a change.
- **Lazy-loaded backgrounds.** Elementor does not load a section's background images until the section has scrolled into view (it adds `e-lazyloaded`). A capture never scrolls, so dark cards come out white. `shoot.ps1` adds `e-lazyloaded` to every top-level container before capturing, which is the state a visitor sees after scrolling.
- **Not the browser pane for checks either.** The same lazy loading means a hidden Claude browser pane shows those backgrounds as missing too: it does not render, so the observer never fires. That is not a site bug.
- **Overflow check.** If a page is wider than the viewport, the output line ends in `OVERFLOW scrollWidth=...`.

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
- **`steps=<file>`** runs steps after the page loads and before each capture: `waitfor <selector>`, `click <selector>`, `type <text>` (in double quotes to keep a leading or trailing space), `key Enter|Tab|Escape`, `wait <ms>`, `js <expression>`. A selector starting `preview|` looks inside Elementor's editor preview.
- **`crop=x,y,w,h`** with `viewport`: capture only that box, in CSS pixels from the top left (S01c).
- **`fit=1`** with a selector: crop to the element's width as well as its height (S06, the license block); without it a section capture is the page's full width.

Both scripts inject `capture-hide.css` into every page (capture only, never the site): it hides screen clutter such as the unread count on Elementor's "What's New". A page dialog (Elementor's "leave page?") is accepted. Several jobs for one user share one session. S06 masks the whole license key in the capture (the page itself shows the last four characters), and a step tags the license block so the job can capture it. S07 hides the dashboard's news widgets (WordPress Events and News, Elementor's feed) in the capture. S14 is signed in as `miami-editor`, so the admin bar names the office ("Fortify Miami") with no change to the site. S17 makes the sticky header static before the phone capture.

A selector of `viewport` captures the screen instead of one element. `-Scale` sets pixel density: 2 by default, so a 1440 px capture is 2880 px wide (`-Scale 1` for the spacing sheets).

In the Elementor editor, select an element with `js $e.run('document/elements/select', { container: elementor.getContainer('<element id>') })`: a synthetic click on the preview only hovers it. Elementor 4's optimized markup has no `.elementor-widget-container`, so click the element itself. To type into a Text Editor widget, put the cursor in the panel's TinyMCE (`tinymce.activeEditor`) and fire its `keyup`/`change` afterwards so the preview updates (S08); text typed into the preview's inline editor does not register. A Publish to Sitelets gives every office copy the master's element ids, so steps that name an office element id need updating after one.

## Clips (record.ps1)

```
powershell -ExecutionPolicy Bypass -File scripts\capture\record.ps1 -Script scripts\capture\clips\C04.txt -Out <somewhere>\C04-publish-everywhere.mp4
```

A clip script is a list of steps (see the top of `record.ps1`): `user`, `goto`, `rec on` / `rec off`, `frame`, `move`, `click`, `clicknav`, `waitload`, `dblclick`, `rightclick`, `drag`, `select`, `type`, `key`, `scrollto`, `waitfor`, `wait`, `js`. `move` and `rightclick` take `@dx,dy` for a point measured from the element's top left (a section's background rather than a widget in it); `drag <from> -> <to>` holds the button down between them, and `<to>` can be `+dx,-dy` from `<from>`. Only the time between `rec on` and `rec off` is kept, so page loads are cut. Selectors also take `tinymce|<css>` (inside the panel's text editor) and `text=<label>`. It writes a 1440 x 900, 30 fps MP4 with no audio, cut at the recorded length, plus `-web.mp4` (smaller, fast start). Needs ffmpeg (`winget install Gyan.FFmpeg`, or `-Ffmpeg <path>`). `-KeepFrames` keeps the frames and per-segment files for debugging.

- **Close-ups (`frame`).** Chrome renders at 2x, so `frame x,y,720` (or `frame <selector> 720`, centred on it) before `rec on` makes that segment a sharp 2x close-up of a 720 x 450 box, readable when the clip plays 700 px wide. `frame off` goes back to the full screen. C04 frames every segment.
- **Slow server steps.** `click`, then `rec off`, then `waitload` shows the click and cuts the wait for the next page (C04's save and Publish to Sitelets).

- **Cursor.** Headless Chrome draws none, so the page gets one that glides to each target (animated by the page, so it stays smooth while frames are saved) and pulses on a click; one real mouse move at the end of each glide gives hover effects.
- **Dialogs.** A page dialog (Elementor's "leave page?") is accepted and reported, so a run cannot hang on one.
- **No `rec on`, no video.** `C04-restore.txt` and `publish-local-faq.txt` use this for unrecorded admin steps.
- **C04 changes the demo.** It publishes a new Essentials price to every office. Before: back up the database and Office Home's `_elementor_data`. After: put the data back, run `C04-restore.txt`, run the export and check `content/` shows no changes.
- **C01 changes the demo.** No heading in the demo has a colour-only lock (each locks its whole Style section), so the office half needs one published. Before: `scripts/wp db export <backup>.sql`, then `scripts/wp eval-file scripts/capture/clips/C01-stage.php --user=wpdemo` (Office Home's hero headline: Style section unlocked, Text Color locked; published to Tampa only through Sitelets' own publish routine). The clip switches that lock off unsaved before recording, so the corporate half shows it being switched on. After: `scripts/wp db import <backup>.sql`, clear Elementor's cache on sites 1 and 8, run the export and check `content/` shows no changes.
- **C02 and C03 save nothing.** C02 passes each typed character on to Elementor (keyup/change) so the page updates as the sentence is typed. Wait for the editor's loading screen to clear before `rec on` (C01–C03 do), or the first frame is white.
- **C03's drag is held back.** Dragging a corporate section by its handle is refused by the Sitelets structure lock (the document is unchanged and its notice shows), but before Sitelets 1.1.12 the preview kept the section in its new place until a reload, so a clip would show it moving. C03 is the right-click half until 1.1.12 (the drag no longer starts) is released.
- **Restores after a publish: `css-check.php`.** A clip that publishes to the offices (C04, C07) makes Elementor rebuild those pages' CSS files. Importing the backup puts the old content back but not the old files, so a page can be served with CSS written for other element IDs (unstyled). After every import, run `scripts/wp eval-file scripts/capture/css-check.php` (read-only: lists every CSS file in use that no longer matches its page) and, if it lists any, the same with `fix` (rebuilds only those files with Elementor's own CSS update; nothing is deleted). It should end with `0 differ`.
- **C08 changes the demo.** It adds a site (Fortify Jacksonville) from Network Admin. Before: back up the database. After: import it, run `css-check.php`, run the export and check `content/` shows no changes. The import leaves the new site's upload folder (`wp-content/uploads/sites/<id>`) behind. Admin Email is filled in between segments from the signed-in admin's own profile, so no address is on screen or in the script.
- **C05 changes nothing.** Signed out, on the front end: a ZIP in the home page's hero form, the match on /preview/, then Tampa's home. Backed up and checked anyway.
- **C06 changes the demo.** Phoenix goes from Coming soon to Live on its Offices record (site 1), as a recorded admin step: no script sets an office's status. The status is a native select, whose drop-down the screencast can't show, so the cursor goes to it and the value is set in the page. The last segment hides the admin bar so it matches the signed-out first segment. After: import the backup (Phoenix is coming soon again), run `css-check.php` and the export.
- **C07 changes the demo.** As `tampa-editor`: Office Profile, add a member (marked Sample), save; the Team page lists them; as `wpdemo`: Publish to Sitelets on the Team page (every office); the Team page still lists them. What lasts is the add-on's Office Profile data, not a hand edit, and captions must not suggest the plugin keeps local edits. The first view after the publish rebuilds the page's CSS, so the script loads the page once unrecorded. After: import the backup, run `css-check.php fix` (the publish rebuilt every viewed Team page's CSS), then the export.

## Why it works this way

- **Exact widths through DevTools.** Headless Chrome's own `--screenshot` will not make its window narrower than about 500 px, so phone shots come out wrong. `shoot.ps1` drives Chrome through its DevTools protocol instead: it sets the viewport (phone width with mobile emulation), reads the section's position with JavaScript, and captures just that box, so nothing needs measuring by hand and positions are right after a change.
- **Lazy-loaded backgrounds.** Elementor does not load a section's background images until the section has scrolled into view (it adds `e-lazyloaded`). A capture never scrolls, so dark cards come out white. `shoot.ps1` adds `e-lazyloaded` to every top-level container before capturing, which is the state a visitor sees after scrolling.
- **Not the browser pane for checks either.** The same lazy loading means a hidden Claude browser pane shows those backgrounds as missing too: it does not render, so the observer never fires. That is not a site bug.
- **Overflow check.** If a page is wider than the viewport, the output line ends in `OVERFLOW scrollWidth=...`.

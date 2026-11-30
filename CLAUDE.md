# CLAUDE.md — Fortify demo network

- **Site 1's Elementor editor is the source of content.** After any editing session on site 1, run
  `scripts/wp eval-file scripts/export-content.php` and commit `content/`.
- **Build scripts are guarded.** They refuse to overwrite a page or the kit edited since their last run.
  Never use `FORTIFY_FORCE=1` without first saying what will be overwritten and getting a yes.
- **Test destructive actions on throwaway pages and sites only**, never on the demo's own pages or offices.
- **Mask the Sitelets license key** in anything captured or shared: screenshots, logs, exports, messages.
- **Phoenix and Nashville are coming soon.** No script changes an office's status; the seed
  (`plugins/fortify-offices/data/offices.json`) holds it.
- **Capture tools** for section screenshots are in `scripts/capture` (see its README).
- **For the rest:** `README.md` (layout, rebuild steps, WP-CLI wrapper), `docs/BUILD-SPEC.md` (build spec,
  phases, open tasks), `docs/SHOT-LIST.md` (screenshot list; not written yet).

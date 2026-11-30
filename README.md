# Fortify demo network

The Sitelets demo network: a WordPress Multisite with one Fortify corporate site and one sitelet per market office, built with Elementor and the Sitelets plugin. Fortify is only the demo brand and content source. The live fortifylistings.com stays static HTML and never runs this.

| Repo | Holds |
|---|---|
| this repo | Everything needed to rebuild the demo network: theme, must-use plugins, server config, build docs, the `fortify-offices` plugin, seed scripts, and the exported site 1 content |
| `tfbceo/WP-Sitelets-Plugin-Elementor` | The Sitelets plugin, its code review, merge spec and `docs/TESTING.md` |
| `tfbceo/Fortify-Listings-FE-Website` | The static fortifylistings.com site: the content and design source |

## Layout

```
docs/BUILD-SPEC.md      what is built, in which phase, and why
docs/SEED-PLAN.md       office records, routing and template content to seed
docs/ENVIRONMENTS.md    local test, local demo, online demo; snapshot and reset
themes/fortify-child/   child theme of Hello Elementor
mu-plugins/             fortify-noindex.php: keeps the whole network out of search engines
plugins/fortify-offices/ office registry (post type, ZIP routing, finder, registry widgets) and the per-office Office Profile
  data/                 offices.json (seed records) and office-zips.json (generated ZIP map)
config/                 htaccess-multisite-subdirectory: rewrite rules for Apache
content/                site 1's Elementor content, exported: pages, Sitelet Pages (with their locks), header, footer, kit, logo and favicon
scripts/export-content.php  write site 1's current Elementor content to content/
scripts/import-content.php  restore site 1's content from content/ (dry run unless given `apply`)
scripts/capture/        before/after screenshots of page sections at desktop, tablet and phone widths (see its README)
scripts/apply-kit.php   phase 2: design system on the site 1 Elementor kit
scripts/build-home.php  phase 3: corporate homepage + Theme Builder header and footer
scripts/build-pages.php phase 3: corporate inner pages, legal pages, /preview/ stub
scripts/lib/            element helpers shared by the build scripts
scripts/seed-offices.php phase 4: seed the twelve office records
scripts/build-office-templates.php  phase 5: the six office Sitelet Pages, with the lock map
scripts/create-offices.php  phase 6: create office sites from the registry (one slug, several, or all)
scripts/build-opening-soon.php  the Opening Soon page for coming-soon offices, built on site 1 and published to every office
scripts/tools/build-zip-map.py  regenerate office-zips.json from the Census ZIP-to-county file
scripts/wp              run WP-CLI against the LocalWP site outside Local's site shell (see below)
local.env.example       per-computer settings for scripts/wp; copy to local.env (not committed)
```

Scripts run with `wp eval-file` on site 1.

### Where content lives

**Site 1's Elementor editor is the source of page content and locks** (since 2026-11-30). After editing on site 1 (corporate pages, Sitelet Pages and their locks, header, footer, kit), export and commit:

```
wp eval-file <repo>/scripts/export-content.php
git add content && git commit -m "Content: <what changed>"
```

`content/` is what a rebuild restores. The `build-*.php` scripts and `apply-kit.php` generated the first version of each page; they are kept for reference and for generating new sections, not as the source. They refuse to overwrite a page (or the kit) unless it still holds exactly what a build script last wrote to it, and stop with a message instead. To overwrite anyway, set `FORTIFY_FORCE=1` for that run (`FORTIFY_FORCE=1 scripts/wp eval-file scripts/build-home.php`); then re-check the page in the editor and export.

### Running WP-CLI outside Local's site shell

Every `wp` command below assumes Local's site shell, which sets up PHP, the php.ini and the database port. From any other shell (Git Bash, or Claude), use `scripts/wp` from the repo root instead of `wp`, with the same arguments:

```
scripts/wp site list --fields=blog_id,url
scripts/wp eval-file scripts/create-offices.php tampa
```

One-time setup on each computer: copy `local.env.example` to `local.env` and set `SITE_PATH` and `WP_CLI_PHAR`. The site ID, PHP version and database port are read from LocalWP's own site records (`%APPDATA%\Local\sites.json`), so they stay right after an import gives the site a new ID. `local.env` can override any of them. The site must be running in Local.


## Rebuild from a fresh LocalWP site

Current network (2026-11-30): WordPress 7.1.5, PHP 8.5, Elementor 4.4.2, Elementor Pro 4.4.0, Hello Elementor 3.5.2, Sitelets 1.1.11. The rebuild steps were last run end to end on Elementor 4.4.1 and Sitelets 1.1.4.

1. **Create the site in Local.** Name `fortify-demo` (domain `fortify-demo.local`), custom environment, web server **Apache**, a current PHP and MySQL/MariaDB. Set an admin user of your own.
2. **Convert to subdirectory multisite.** In Local's site shell:
   ```
   wp core multisite-convert --title="Fortify Listings"
   ```
   Check that `wp-config.php` now has `MULTISITE` true, `SUBDOMAIN_INSTALL` false, `DOMAIN_CURRENT_SITE` `fortify-demo.local` and `PATH_CURRENT_SITE` `/`. Also add `define( 'WP_ENVIRONMENT_TYPE', 'local' );`.
3. **Replace `app/public/.htaccess`** with `config/htaccess-multisite-subdirectory`. WordPress does not write this file on multisite. Without it `/wp-json/` returns 404 and the block editor cannot save. Details in `docs/ENVIRONMENTS.md`.
4. **Install plugins and theme.**
   - Hello Elementor (from WordPress.org), then network-enable it.
   - Elementor and Elementor Pro, network-activated. Activate the Elementor Pro license.
   - Sitelets: upload the current release, `sitelets-for-multisite.1.1.11.zip` as of 2026-11-30 (1.1.4 is the minimum: it is required for corporate pages on office sites), network-activate.
5. **Copy this repo's code into the site** (copy, or symlink from `wp-content` for active development):
   - `themes/fortify-child` to `wp-content/themes/fortify-child`
   - `mu-plugins/fortify-noindex.php` to `wp-content/mu-plugins/fortify-noindex.php` (create the folder)
   - `plugins/fortify-offices` to `wp-content/plugins/fortify-offices`, then network-activate it (Network Admin → Plugins)
6. **Activate the child theme.**
   ```
   wp theme enable fortify-child --network
   wp theme activate fortify-child
   ```
   New sitelets copy the main site's theme, so do this before creating any office.
7. **Activate the Sitelets license.** Network Admin → Sitelets License, using the Professional (25-site) key. It should read "Currently using: 0 of 25".
8. **Check the environment.**
   - `http://fortify-demo.local/wp-json/` returns 200 JSON.
   - The home page source has `<meta name='robots' content='noindex, nofollow' />` and the response has an `X-Robots-Tag: noindex, nofollow` header.
   - The page loads `fortify-child/style.css`.
9. **Seed the registry** (from `app/public`, in Local's site shell):
   ```
   wp eval-file <repo>/scripts/seed-offices.php
   ```
10. **Restore site 1's content** from `content/`. Look at the dry run first, then apply:
    ```
    wp eval-file <repo>/scripts/import-content.php
    wp eval-file <repo>/scripts/import-content.php apply
    ```
    This creates the corporate pages, the seven Sitelet Pages (Office Home, Service Area, Team, Reviews, Local FAQ, Visit Us, Opening Soon) with their locks, the Theme Builder header and footer, the kit settings, the logo and favicon, the static front page and the Sitelets home page (Office Home). Running the dry run again afterwards should report 0 changes.
11. **Create the offices** (phase 6): `wp eval-file <repo>/scripts/create-offices.php all` (not `--all`: WP-CLI rejects it as an unknown flag), then set each `{slug}-editor` password in Network Admin → Users. Sitelets' new-site sync gives each office the Sitelet Pages (Opening Soon included), the header, footer and kit. Coming-soon offices show Opening Soon as their home and their six office pages redirect to it; live offices redirect `/opening-soon/` to their home. Switch an office by changing its status in the registry.
12. **Continue with the build phases** in `docs/BUILD-SPEC.md` section 10. Phase 1's gating checks have been passed on Sitelets 1.1.3 and do not need repeating on a rebuild.

Before 2026-11-30, step 10 was `apply-kit.php`, `build-home.php`, `build-pages.php`, `build-office-templates.php` and, after the offices, `build-opening-soon.php`. That still produces the pages as first generated, but not later edits made on site 1.

## Working rules

- Every throwaway subsite counts against the Sitelets license until it is deleted. After deleting one, drop its leftover `wp_N_e_*` tables and `uploads/sites/N`, and open the license screen so the count is cleaned up.
- The network is no-index in every environment. Remove `fortify-noindex.php` only for a real production launch.
- Automatic updates are off: `define( 'AUTOMATIC_UPDATER_DISABLED', true );` in `wp-config.php`, and no plugin has auto-updates enabled (Network Admin → Plugins). Update Elementor, Elementor Pro, WordPress and Sitelets on purpose only, then re-run the plugin's TESTING.md §3a and §3b. If an update is interrupted, delete the leftover `.maintenance` file in the WordPress root; while it exists every user sees "An automated WordPress update has failed to complete".
- No analytics (Tag Manager, Clarity, Meta Pixel) and no Google Maps or Places keys. See BUILD-SPEC.
- Edit content on site 1 in Elementor, then run `export-content.php` and commit `content/` (see "Where content lives"). To push a changed Sitelet Page to existing offices, use Sitelets' Publish to Sitelets on site 1.

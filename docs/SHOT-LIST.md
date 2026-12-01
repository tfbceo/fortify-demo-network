# Sitelets Marketing Captures: Shot List

Version 1.1, 1 December 2026. Repo location: `fortify-demo-network/docs/SHOT-LIST.md`.

Changes from version 1: S18 is unblocked, stills reuse the existing capture tools, and section 3 now records which captures come from the Sitelets plugin and which from the Fortify demo add-on, demo add-on captures are kept out of "What ships today", and still sizes follow the capture script's section-by-section widths.

Purpose: screenshots and short clips of the Sitelets plugin for sitelets.com, captured from the Fortify demo network. The stills fill the website now. The clips become the raw material for a 2 to 3 minute walkthrough video.

This list is organized by the point each capture makes, not by website section. sitelets.com could not be opened while writing it, so matching shots to page sections is a later step.

## 1. Source and state

- **Source:** the local demo network (office model, sample data), not the future live Fortify site.
- **Plugin version:** 1.1.11 or later. Confirm the installed version before capturing.
- **The Fortify name may appear.** Approved for public Sitelets marketing.

Before capturing, the network must be clean:

| Check | Why |
|---|---|
| PHP error display off | No warnings in any frame |
| The failed-update notice cleared, automatic updates off | No admin notices in any frame |
| Test content removed (the real-name team entry and photo on Tampa, test pages, test templates) | Only labelled sample content appears |
| Plan prices at their original values | Clip C4 changes one and must start from the real figure |
| Display names set: "Corporate Admin" for the network admin, "Tampa Editor" for the office user | The role is readable in the admin bar |
| License key masked | Already the case after activation |

## 2. Capture rules

- **Scripted and re-runnable.** Stills reuse the tools already in `scripts/capture/` (`shoot.ps1`, `compose.php`), so every shot can be regenerated after a UI change. Those tools cover stills only: add the clip recording method beside them. Signed-in captures use a session created through `scripts/wp` for an existing user (`scripts/capture/session.php`), so no password is stored or used.
- **Stills:** PNG, page content only, no browser chrome. `shoot.ps1` captures section by section at exact widths (desktop 1440 px, tablet 820 px, phone 390 px), not a fixed-height viewport. The viewport and pixel density for each still will be confirmed when the shots are delivered.
- **Clips:** 1440 x 900, 30 frames per second, no audio, 15 to 30 seconds each. Visible cursor, unhurried movement, a one-second pause before and after each action. Deliver MP4, plus a web-optimized version for looping on the site.
- **No baked-in annotations.** Deliver clean frames. Callouts and captions are added on the website so they can change without recapturing.
- **File names:** `S01-corporate-lock-toggles.png`, `C04-publish-everywhere.mp4`, and so on.
- **Each file ships with** one line of alt text and one caption, in a `captions.md` beside the captures.
- **Sample labels stay visible** wherever sample people, reviews or listings are in frame.

## 3. What may and may not be shown

Show only what works in the demo today. Not all of it ships in the Sitelets plugin: see "Where each capture comes from" below.

| Fair to show | Not yet |
|---|---|
| Per-setting locks in the corporate editor | Local page edits surviving a corporate publish |
| Locked settings absent in the office editor | Real-time updates without a publish |
| Corporate sections that cannot be deleted, moved or copied | Approval workflow for office pages |
| Templates, header and footer closed to office users | Copying an existing sitelet |
| Publish to Sitelets | Pushing header or footer changes to existing offices |
| Office Profile content surviving a publish | Office-managed user accounts |
| Location finder and ZIP routing | |
| Corporate pages served inside each office | |
| Coming-soon to live status switch | |
| New office receiving all pages at creation | |

### Where each capture comes from

The table above lists what works in the demo. Not all of it is in the Sitelets plugin. The offices registry, finder, ZIP routing, Office Profile and the coming-soon switch come from the Fortify demo add-on (`fortify-offices`).

| Source | Captures |
|---|---|
| Sitelets plugin | S01, S02, S03, S06, S07, S08, S09, S14, S18, C01, C02, C03, C04, C08 |
| Fortify demo add-on | S04, S05, S10, S11, S15, S17, C05, C06, C07 |
| Both (finished office pages) | S12, S13, S16 |

Record the source of each capture in `captions.md`. Captions for demo add-on captures must not present them as plugin features.

- **"What ships today" takes plugin captures only.** Demo add-on captures (S04, S05, S10, S11, S15, S17, C05, C06, C07) stay out of that section of sitelets.com. S12, S13 and S16 use both, so they too need captions that do not credit the add-on's parts to the plugin.
- **C07 must not imply that the plugin preserves local edits.** The plugin still overwrites hand edits on publish. What survives in C07 is content stored by the demo add-on's Office Profile.

## 4. Stills

### Corporate control

| ID | Shot | What must be in frame |
|---|---|---|
| S01 | Lock toggles in the corporate editor | Office Home open in Elementor on the main site, a heading selected, its panel showing lock toggles with style locked and text unlocked |
| S02 | Container availability | A container's Sitelet Controls section showing the "Available on" choice |
| S03 | Publish to Sitelets | The Sitelet Pages list on the main site, row actions visible on one page, the "Sitelet Home" label on Office Home |
| S04 | Offices registry | The list of twelve offices with state, MLS and status, including the two marked coming soon |
| S05 | One office record | The edit screen for a single office with its fields filled |
| S06 | License and capacity | Network Admin license screen reading 12 of 25 |

### The office user's experience

| ID | Shot | What must be in frame |
|---|---|---|
| S07 | A simpler admin | The Tampa admin as the office user: short left menu, no Templates or Theme Builder |
| S08 | Editing what is theirs | Local FAQ in the office editor, an answer being edited, the panel offering the text field and nothing else |
| S09 | Corporate content protected | A corporate section selected in the office editor with its right-click menu open, delete and duplicate unavailable |
| S10 | Office Profile | The profile screen with market intro, team members and reviews, sample flags visible |

### What visitors see

| ID | Shot | What must be in frame |
|---|---|---|
| S11 | Location finder | The finder after a ZIP search: map, matched office, result list |
| S12 | An office home page | Tampa's home, top of page, header through hero |
| S13 | Same brand, local detail | Tampa and Miami home pages captured at the same scroll position, for a side-by-side |
| S14 | Corporate page inside an office | Miami's Plans page, showing the corporate content in the office's own header |
| S15 | Opening soon | Phoenix's opening-soon home with the interest form |
| S16 | Phone, office home | Tampa's home at phone width |
| S17 | Phone, finder | The finder at phone width after a search |
| S18 | Shared brand assets | The Elementor image picker's Sitelet Media tab showing corporate images |

## 5. Clips

| ID | Title | Sequence | Point it makes |
|---|---|---|---|
| C01 | Lock a setting | Corporate editor: select a heading, switch on the lock for its color. Cut to the office editor: the same heading, color setting absent | Corporate decides what is editable, setting by setting |
| C02 | Text, not design | Office editor: click into an FAQ answer and type. Open the Style tab: nothing to change | Offices edit content without touching the brand |
| C03 | Structure stays put | Office editor: right-click a corporate section, delete unavailable. Try to drag it: it does not move | Corporate layout cannot be removed or rearranged |
| C04 | Publish once | Corporate editor: change one plan price, update. Sitelet Pages list: Publish to Sitelets. Three office pages reload showing the new price | One change reaches every location |
| C05 | Find your market | Corporate home: type a ZIP, submit, land on the matching office | Visitors are routed to their location |
| C06 | Open a location | Offices registry: switch Phoenix from coming soon to live. Phoenix's home changes from the opening-soon page to the full office | Launching a location is a status change |
| C07 | Local content that lasts | Office Profile: add a team member, save. Team page shows them. Corporate publishes the Team page. Reload: the team member is still there | Content kept in the Office Profile (demo add-on) survives corporate updates. Not a plugin feature: hand edits are still overwritten |
| C08 | Add a location (optional) | Network Admin: add a new site. Open it: all pages, header, footer and styling already in place | A new location starts complete. Capture only if it runs cleanly from the admin screens |

After C04 and C06, the script restores the original price and sets Phoenix back to coming soon.

C07 must use the Office Profile, not a hand edit in Elementor. A hand edit would be erased by the publish.

## 6. Walkthrough video outline

Two to three minutes, assembled from the clips with captions or narration.

1. Open on branded office pages from an example network (S12, S13), labelled as an example network.
2. How corporate keeps control: lock a setting (C01).
3. What the office can and cannot do (C02, C03).
4. One change, everywhere (C04).
5. A new location starts complete (C08, only if it runs cleanly).
6. Close on the license screen (S06).

Narration script to follow once the first clips are reviewed.

### Example network clips (not in the walkthrough)

C05, C06 and C07 show the Fortify demo add-on, not the Sitelets plugin, so they stay out of the walkthrough. Any use of them is labelled as an example network built on Sitelets.

| ID | Shows |
|---|---|
| C05 | Location finder and ZIP routing |
| C06 | Coming-soon to live status switch |
| C07 | Office Profile content surviving a publish. Must not imply the plugin keeps local edits |

## 7. Review order

Capture these five first and stop for review before running the full list: S01, S08, S11, S12 and C04. They cover the three audiences (corporate, office, visitor) and the headline action, so any problem with framing, size or pacing shows up early.

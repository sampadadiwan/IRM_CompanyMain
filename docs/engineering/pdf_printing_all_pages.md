# PDF printing for every page — brief

Written 2026-12-15 for the agent building it. The look to copy is the Support Assistant conversation PDF, which the
user approved ("the PDF formatting is great").

## 1. The goal

Any page in the app can be saved as a well-formatted, colourful PDF: the page's own content, laid out for A4,
in the theme's colours, without the app's chrome (sidebar, top bar, buttons, filters, chat bubble).

## 2. The look to copy

The reference is `app/packs/ai/support_assistant/views/support_assistant_transcripts/print.html.erb` (its `<style>`
block) and `SupportAssistantTranscriptPdf` (A4, margins, footer with page numbers). What makes it work:

| Element | Print style |
|---|---|
| Page title | A band with a primary→info gradient, white title, small kicker line above |
| Facts under the title | Three tinted boxes (`#F6F9FC`, 1px `#E5EAEF` border, radius 8px), label small and muted, value bold |
| Cards | 1px `#E5EAEF` border, radius 8px, `break-inside: avoid` (not when it holds a long table) |
| Stat cards | A 3px coloured top edge, cycling primary → info → success → warning |
| Tables | Header row in the primary tint (`#ECF2FF`) with a 2px primary bottom line; striped rows; rows never split across pages |
| Status words | Rounded pills in the subtle tint of success / danger / warning / secondary |
| Headings | One size (10.5pt, 600), `break-after: avoid` so a heading never ends a page |
| Colours | The Modernize theme's only: primary `#5D87FF`, info `#539BFF`, success `#13DEB9`, warning `#FFAE1F`, danger `#FA896B`, and their subtle tints. Never invented colours (memory: one type scale, subtle theme colour) |

## 3. Recommended approach: one print stylesheet + one Print button

```mermaid
flowchart LR
  B["Print button<br/>(_breadcrumbs, beside the heart)"] --> C["page_print_controller.js"]
  C -->|before print| G["every ag-Grid → domLayout 'print'<br/>(all rows, no scrolling)"]
  C -->|before print| D["open details, keep the active tab only"]
  C --> P["window.print()<br/>browser: Save as PDF"]
  S["print.css (@media print)<br/>the transcript's look,<br/>chrome hidden"] --> P
  P -->|afterprint| R["grids and details restored"]
```

1. **`app/assets/stylesheets/print.css`, all under `@media print`**, loaded by every layout that shows app pages
   (`modernize`, `application`; check the others listed in CLAUDE.md for `javascript_importmap_tags`).
   - `@page { size: A4; margin: 14mm 12mm 16mm; }` and `print-color-adjust: exact` on `body`, so tints and bands print.
   - Hide the chrome: sidebar, top header, breadcrumb buttons, filters and search boxes, action buttons and dropdowns,
     pagination, the chat bubble and window, toasts and modals.
   - Turn the breadcrumb's last item (the page title) into the band; style `.card`, stat cards, `.table`, `.badge`,
     `.nav-pills` (show the active tab's name as a heading) as in section 2.
   - Page-break rules: cards, table rows and stat-card rows never split; headings never end a page.
2. **A Print button in `app/packs/core/base/views/layouts/_breadcrumbs.html.erb`**, beside the favourites heart, with the
   same round-icon style as its neighbours (`ti ti-printer`, tooltip "Print or save as PDF"). One place, so every page
   with breadcrumbs gets it.
3. **`app/javascript/controllers/page_print_controller.js`**:
   - before printing, switch every ag-Grid on the page (`base_ag_grid.js` / `ag_controller.js`) to
     `domLayout: 'print'`, so all rows print rather than the scrolled window of them; open every `<details>`;
   - call `window.print()`;
   - on `afterprint`, put the grids and details back as they were.
   - Charts (chart.js canvases, Highcharts) print as drawn; give them a fixed height in print so they do not stretch.

### Why not render every page on the server, as the transcript does

- **Grids and charts are drawn by JavaScript.** Server-side Chrome given the HTML has no origin of its own, so the
  app's ES modules would need CORS headers; the transcript avoids this only by embedding chart.js in its own page.
- **The page is the user's.** Server-side Chrome would have to load the page as the user (their session cookie in a
  server browser), and a web request waiting on Chrome that calls back into the same Puma can run out of threads.
- **Cost.** One Chrome render per click on any page; the browser's own print is free and always shows what the user
  sees, permissions included.

A later phase can add a server-rendered "Download PDF" for chosen record pages (in a background job, as other
expensive work is), reusing `print.css`.

## 4. Rules for this work

- **Do not change the Support Assistant files** (`support_assistant_transcripts/*`, `SupportAssistantTranscriptPdf`).
  Copy the styles from them into `print.css`.
- **No functional change** to any page on screen: everything new is under `@media print`, plus the one button and its
  controller.
- **Reuse the existing styling** (memory: reuse existing UI styling) and the theme colours only.
- **Inline comments** inside every method and CSS block that is not obvious.
- **Do not run Cucumber**, and do not edit app code while any Cucumber run is live (`pgrep -af "parallel_cucumber|bin/cucumber"`).
- **Do not commit.** Leave the work in the working tree on `main`; the user decides.
- `bundle exec rubocop` on your own Ruby files only, never `-a` on files you did not write.
- The local database holds production data: read only, never change it.

## 5. How to check it

Print real pages from the local database with the dev-DB screenshot method (memory: Dev-DB screenshots via Warden):
a runner script that starts the app in-process with Capybara and Playwright, signs in with Warden `login_as`, opens each
page, clicks the Print button's preparation (or calls the controller's prepare step), then saves `page.pdf(format: 'A4',
print_background: true)`. Playwright's `page.pdf` uses the same print media as the browser's Save as PDF.

Check at least these pages, and convert each PDF to PNG (`pdftoppm -png -r 70`) and look at every page:

| Page | Why |
|---|---|
| A fund's show page (`/funds/:id`) | Stat cards, tabs, a grid |
| A capital call's show page | The reference show page (journey, stats, remittances grid) |
| Capital commitments list | A long ag-Grid: every row must print, not just the visible ones |
| An investor's show page | Mixed cards and tabs |
| A fund dashboard with charts | Charts must print at a sensible size |
| An allocation run page | Wide tables |

Report back with: the files changed, the PDF and PNG paths, what each page looks like, and anything that did not
print well.

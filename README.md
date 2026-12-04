<div align="center">

# Redmine Canvas Gantt

A fast, low-risk, Canvas-based Gantt chart plugin for Redmine 6.0, 6.1, and 7.0.

## Why this plugin?

Built for Redmine projects that need **faster Gantt rendering**,
**interactive scheduling**, and a **low-risk installation without database migrations**.

## Key benefits

**Performance** — Fast Canvas rendering with smooth scrolling and zooming
**Editing** — Drag, resize, dependency editing, and inline issue editing
**Operations** — No database migration and easy uninstall
**Compatibility** — Redmine 6.0 compatibility; Redmine 6.1 and 7.0 full support

Listed on Redmine Plugins Directory:
https://www.redmine.org/plugins/redmine_canvas_gantt

[![License](https://img.shields.io/github/license/tiohsa/redmine_canvas_gantt)](LICENSE)
[![CI](https://img.shields.io/github/actions/workflow/status/tiohsa/redmine_canvas_gantt/ci.yml?branch=main\&label=CI)](https://github.com/tiohsa/redmine_canvas_gantt/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/tiohsa/redmine_canvas_gantt)](https://github.com/tiohsa/redmine_canvas_gantt/releases)
[![Redmine](https://img.shields.io/badge/Redmine-6.0%20%7C%206.1%20%7C%207.0-red)](#requirements)
[![Ruby](https://img.shields.io/badge/Ruby-See%20Redmine%20requirements-cc342d)](#requirements)
[![Node.js](https://img.shields.io/badge/Node.js-20%2B-339933)](#requirements)

[日本語 README](README_ja.md) · [Releases](https://github.com/tiohsa/redmine_canvas_gantt/releases) · [Issues](https://github.com/tiohsa/redmine_canvas_gantt/issues)

</div>

---

## Overview

Redmine Canvas Gantt renders the timeline on HTML5 Canvas while keeping the left task list editable. It is designed for projects where the default Redmine Gantt view becomes hard to read or slow to operate.

Baseline snapshots are stored in Redmine's plugin settings (`Setting.plugin_redmine_canvas_gantt`), not in browser storage and not in a separate table. Each project has one snapshot; saving a new snapshot replaces the previous one.

## Highlights

- Fast Canvas rendering with smooth scrolling and zooming
- Drag tasks to move them, resize date ranges, and create dependencies from task endpoints
- Dependency management with create, update, and delete operations
- Inline quick edit for subject, assignee, status, progress, due date, and custom fields
- Drag and drop in the sidebar to change parent-child relationships
- Bulk child task creation from multiple subject lines
- Baseline snapshots for visual comparison, saved for either the current filtered view or the whole project
- Saved queries, Redmine query editing, and round-tripping back to the issue list with supported filters
- Filters by subject text, project, tracker, target version, assignee, and status; tracker filters round-trip through saved and Redmine queries
- Grouping by project or assignee; target-version headers are a display toggle, not a grouping mode
- Workload pane, export to PNG or CSV, full screen mode, and toolbar controls for zoom, row height, and font size
- Per-issue Work Timer with 5/10/15/30/60-minute targets, optional auto-stop, multi-tab synchronization, and Redmine standard time-entry recording
- Display settings stored per project or shared across all projects in the same browser profile (not across Redmine users)
- Version headers, progress line, hierarchy lines, orphan date points, task titles, and dependency-based organization

Date changes in a batch are saved atomically. If another request has updated any of the issues, the entire batch is cancelled and every local draft is retained. The conflict panel lists all issues with revision conflicts; issues whose save was only cancelled with the batch remain unsaved without being marked as conflicts.

Canvas Gantt requires `view_canvas_gantt` on the opened project. Descendant issues follow Redmine's issue visibility rules; the child project does not need its own Canvas Gantt permission. Issue spent hours, spent-hours sorting, mutation responses, and actual workload include only time entries visible to the current user. These totals can differ from Redmine's `Issue#spent_hours`. The "member projects only" filter lists visible active member projects within the opened project and its descendants (all visible active projects in that tree for administrators); URL selections outside the tree cannot expand the issue scope.

For date conflicts, row buttons only select the server version or local dates. **Apply this group** validates and commits the original schedule operation together with its dependencies and hierarchy. Inconsistent combinations are blocked. The server also checks the final Redmine callback result and rolls back if it changes a selected date. If Redmine would adjust dates, the panel lists every affected issue, including dependencies without a conflict card, and requires **Accept adjusted dates and apply** before retrying. The retry succeeds only if the actual final dates match the approved adjustment. Changes to reviewed revisions, relations, delays, hierarchy or calendars require **Refresh comparison and reselect**. Failed applications preserve choices and drafts. Local choices apply only the reviewed date intent; later edits, other fields and unrelated drafts remain unsaved. Automatic and manual saving use the same resolution flow.

## Demo

![Canvas Gantt Demo](./docs/demo.gif)

## Requirements

- Redmine 6.0 (compatibility), 6.1, or 7.0
- A Ruby version supported by the selected Redmine version
- Node.js 20+ only for building the SPA or running frontend development tools; Node.js is not required for normal Redmine operation when prebuilt assets are used
- REST API enabled in Redmine

### Supported browsers

Use a current desktop version of Chrome, Edge, Firefox, or Safari with HTML5 Canvas, ES modules, and `localStorage` enabled. Internet Explorer is not supported. Mobile browsers and embedded webviews are not part of the supported test matrix.

### Security and impact

- Database migration: none
- Added permissions: `view_canvas_gantt`, `manage_canvas_gantt_baseline`
- Uninstall: run the cleanup task from the Redmine application environment before removing the plugin directory. For Docker Compose, run it inside the `redmine` service container. The task deletes the complete Redmine plugin settings row, including stored baselines. Browser `localStorage` remains local to each user and is not removed by the server-side task.

## Installation

1. Clone the plugin into Redmine's `plugins/` directory.

   ```bash
   cd /path/to/redmine/plugins
   git clone https://github.com/tiohsa/redmine_canvas_gantt.git
   ```

2. Restart Redmine.

   Restart your application server after placing the plugin.

### Upgrade

1. Back up the Redmine database and the plugin directory.
2. Replace the plugin directory with the desired release (for example, update the Git checkout or extract the release over it).
3. If you build the SPA from source, run `cd spa && npm ci && npm run build` with Node.js 20+.
4. Restart Redmine and verify the plugin module and permissions.

This plugin does not provide database migrations. Existing baselines in Redmine settings and browser display preferences are retained during upgrades.

### Uninstall

1. Back up the Redmine database if stored baselines or plugin settings may be needed later.
2. Run the idempotent cleanup task while the plugin directory is still present.

   **Standard installation** — run from the Redmine application directory that contains `Gemfile`:

   ```bash
   cd /path/to/redmine
   bundle exec rake redmine_canvas_gantt:uninstall RAILS_ENV=production
   ```

   **Docker Compose** — run inside the Redmine service container:

   ```bash
   docker compose exec -T redmine \
     bundle exec rake redmine_canvas_gantt:uninstall
   ```

   `RAILS_ENV=production` is already configured in this repository's Compose service. To set it explicitly:

   ```bash
   docker compose exec -T -e RAILS_ENV=production redmine \
     bundle exec rake redmine_canvas_gantt:uninstall
   ```

   Do not run `bundle exec` from the host plugin directory when Redmine itself runs only in Docker. The host directory does not contain Redmine's `Gemfile`, so Bundler reports `Could not locate Gemfile or .bundle/ directory`.

3. Remove the `plugins/redmine_canvas_gantt` directory, or remove the corresponding plugin volume or bind mount from the container configuration.
4. Restart Redmine.

The cleanup task deletes the `plugin_redmine_canvas_gantt` row from Redmine's `settings` table, including all baseline snapshots and plugin defaults stored there. It does not clear browser `localStorage`.

## Usage

1. Enable the REST API.
   Go to **Administration** -> **Settings** -> **API** and enable **Enable REST web service**.

2. Enable the project module.
   Open **Project** -> **Settings** -> **Modules** and enable **Canvas Gantt**.

3. Grant permissions.
   In **Administration** -> **Roles and permissions**, grant `view_canvas_gantt` to use Canvas Gantt. Issue actions use Redmine's standard permissions on the target issue's project: `edit_issues`, `delete_issues`, `add_issues`, and `manage_subtasks`. Grant `manage_canvas_gantt_baseline` only to roles allowed to save a baseline.

   When upgrading from a version that used `edit_canvas_gantt`, review affected roles: that retired permission is not migrated automatically. Grant `manage_canvas_gantt_baseline` only where baseline saving should remain available; no Canvas-specific permission is needed for normal Issue actions.

4. Open the chart.
   Click **Canvas Gantt** from the project menu.

5. Use the chart and toolbar.
   - Zoom with Ctrl/Cmd + mouse wheel or the toolbar controls.
   - Drag tasks to move them on the timeline.
   - Drag task edges to resize date ranges.
   - Drag from endpoint dots to create dependencies.
   - Open dependency editing to change the relation type, delay, or remove the relation.
   - Drag a sidebar row onto another task to make it a child issue.
   - Use bulk subtask creation to add multiple child issues at once.
   - Open the workload pane to review capacity and focus filters.
   - Use display settings to save and share UI preferences across projects.
   - Export the current view as PNG or CSV when the layout supports it.
   - Toggle full screen for more workspace when needed.

CSV is intended for people opening it in spreadsheet applications. For untrusted text beginning with a formula marker (`=`, `+`, `-`, `@`, including full-width forms), a tab, or a line break, the export adds a leading tab inside a quoted CSV cell; it also checks past leading spaces and BOM. Numeric task columns remain numeric. This follows the [OWASP CSV Injection guidance](https://owasp.org/www-community/attacks/CSV_Injection) for Excel-oriented viewing. The tab becomes part of the cell data and can affect programmatic imports. A single-quote prefix may be removed when Excel saves and reopens CSV, so it is not used here. Spreadsheet behavior varies; this export cannot guarantee safety in every spreadsheet or import path.

To verify in a spreadsheet, create test issues with subject `=1+1`, parent subject `+1+1`, custom field name `＠SUM(1)`, and custom field value `  -1+1`. Include a value with a quote, comma, and lone carriage return. Export CSV; inspect that dangerous text begins with a tab inside a quoted cell and that embedded quotes are doubled. Open it in the target Excel or Calc version, confirm that all values remain text and cells and rows stay intact, then save and reopen it to check again. Repeat for each supported import route. The automated serializer tests do not perform this spreadsheet check.

### Work Timer

- Enable the **Work Timer** column from column settings. It is hidden by default and does not become a Redmine query column.
- Start a timer on an issue where Redmine grants `log_time`. One active or pending timer is allowed for each Redmine instance and user.
- Choose 5, 10, 15, 30, or 60 minutes. With auto-stop off, measurement continues after the deadline; with it on, measurement stops exactly at the deadline.
- Stop the timer to create pending work, then record it through Redmine's standard time-entry form. Canceling the form or receiving a validation error keeps the pending timer.
- The timer's measured work time is shown in `hh:mm` as well as the seconds-level display. Recorded hours are calculated from measured timestamp segments and rounded to two decimal places. Very short measurements may therefore open the form with `0.00`; Redmine validation remains authoritative.
- While a timer-origin time entry is being edited or submitted, the pending session is reserved and cannot be resumed, extended, discarded, or recorded by another tab. If a reservation is stranded after its owner tab closes, another tab can explicitly recover it; a submission-phase recovery remains unknown until you check Redmine. If the save result cannot be confirmed, the session is retained as unknown until you explicitly mark it recorded or not registered after checking Redmine.

### Baseline snapshots

- Baseline is comparison-only. It is not used for scheduling or CPM calculations.
- Each project stores a single baseline snapshot, and saving a new one replaces the previous snapshot.
- The toolbar lets you save either the current filtered view or the whole project as the baseline scope.
- Baseline bars and diff popovers only render for tasks currently visible in the chart, even when the saved scope was the whole project.
- Viewing baseline comparison requires `view_canvas_gantt`. Saving a baseline requires `manage_canvas_gantt_baseline`.
- Baselines are stored in `Setting.plugin_redmine_canvas_gantt` in Redmine's settings area. Removing the plugin directory alone does not delete them; run the uninstall cleanup task first.
- **Issue history comparison**: pick any past date, and optionally a time, in the same toolbar menu to compare with the state issues had at the end of that day (or at that time, in your Redmine time zone), rebuilt from Redmine's issue journals. Nothing needs to be saved beforehand. It compares start date, due date, progress and status, and needs only `view_canvas_gantt`. Issues created after that day have no comparison. Parent issues' dates and progress, which Redmine recalculates from subtasks without journaling, are rebuilt from their subtasks' past values with Redmine's own rules. Choosing "Stop comparing" returns to the saved baseline.

### Workload, display settings, and export

- **Per-project features**: the Canvas Gantt tab of a project's Settings turns time tracking (workload, work timer, estimated and spent time columns) and versions (version filter, version headers, target version column) on or off. Buttons and columns of a disabled feature are hidden in that project's Canvas Gantt. Changing them needs the Edit project permission; both are on by default. The values are stored in `Setting.plugin_redmine_canvas_gantt`.
- The workload pane compares planned estimates and recorded Time Entries over the visible histogram date range. Peak and total cells show Planned and Actual separately; outlined and filled daily bars share the same capacity threshold and are never stacked.
- Planned hours remain the estimate divided across all working days of the issue. Actual hours belong to the Time Entry worker, including workers with no planned hours. Closed-issue, leaf-issue, and today-onward filters apply to both series.
- Click either series to cycle through its contributing issues. The legend, daily tooltip, and accessible text distinguish both series. Saving a time entry refreshes actuals; loading or failed actual data is shown as `—`, while planned data remains available.
- Actual data respects Redmine Issue/Time Entry visibility and the current project/query scope. Requests are limited to the displayed period (up to 730 calendar dates, including both endpoints) and the configured collection budget; oversized results produce an error rather than partial totals.
- Display settings are stored in the browser's `localStorage`, not on a Redmine user record. Project mode applies to that project; global mode applies across projects in that same browser profile. It does not change settings in other browser profiles, but anyone using the same browser profile will see them. Settings cover zoom level, view mode, chart position, progress line, task titles, hierarchy lines, orphan date points, version headers, baseline visibility, visible columns, column order, dependency-based organization, column widths, sidebar width, custom zoom scales, row height, and font size.
- The configuration screen also supports tracker icon mapping with a JSON object that maps tracker IDs to icon kinds.
- Auto save determines whether edits are committed immediately or kept pending until you save them manually.
- The help dialog documents the current toolbar actions and editing flows if you need a quick refresher in the UI.

## Shared views, filters, and query parameters

URL parameters and saved Redmine queries are the shareable contract for business conditions: status, assignee, project, target version, subproject visibility, grouping, sorting, and visible columns. The subject-text filter and workload focus filters are personal browser state and are not shared. The last resolved query is kept in `localStorage` only as a per-user fallback when a bare Canvas Gantt URL is opened.

Display settings are also browser-profile preferences, not Redmine user settings. “Shared across all projects” means all projects in the same browser profile, not all Redmine users. See [URL and query parameters](QUERY_PARAMETERS.md) for the complete parameter list, Redmine compatibility rules, precedence, and examples.

Canvas Gantt uses Redmine's standard issue list for creating and editing saved queries. The toolbar can open the current query in an iframe or a new tab, and **Open in Canvas Gantt** returns with supported URL state.

## Configuration

Canvas Gantt does not expose a plugin configuration screen. UI defaults are fixed in code, and baseline snapshots are stored internally in `Setting.plugin_redmine_canvas_gantt` without requiring a database migration. The setting is Redmine-wide storage; baseline access is still limited by the project permissions described above.

To use the Vite dev server during development, set `CANVAS_GANTT_USE_VITE_DEV_SERVER=1`.

### Data payload safety limits

The data endpoint rejects an oversized complete payload with HTTP 413 instead of returning a truncated task graph. The built-in finite maxima are 10,000 issues, 50,000 relations, 10,000 auxiliary collection entries, and 25 MiB of encoded JSON. Administrators may lower, but cannot raise, those hard maxima with these environment variables:

- `REDMINE_CANVAS_GANTT_MAX_DATA_ISSUES`
- `REDMINE_CANVAS_GANTT_MAX_DATA_RELATIONS`
- `REDMINE_CANVAS_GANTT_MAX_DATA_COLLECTION_ITEMS`
- `REDMINE_CANVAS_GANTT_MAX_DATA_BYTES`

An administrator can raise the issue maximum on the plugin configuration page (Administration > Plugins > Redmine Canvas Gantt plugin > Configure), up to 100,000. The relation maximum grows to 5 per allowed issue and the JSON maximum to 2 KiB per allowed issue with it; the environment variables above can still lower each limit.

### Parallel loading (experimental)

Redmine usually serves requests from a single Ruby process, so one data request uses one CPU core however many the server has. On the same configuration page, **Parallel workers for loading** (default 0 = off) builds and encodes the task list of views with 2,000 or more issues in that many forked child processes while the request process builds the rest of the payload. The response is identical to the serial one; if forking is unavailable, a worker fails, or the workers take longer than 60 seconds, the request falls back to building the tasks itself. Workers do not write to the database and use extra memory while a large view loads. On a local 20,000-issue project with 2 workers, the data request went from about 3.0 s to 2.2 s. Use the number of CPU cores as a starting point.

### Performance at scale

The data endpoint builds the whole task graph in one response, so its cost is
driven by the number of visible issues rather than by what is on screen. A few
deployment details matter once a project reaches a few thousand issues.

**Asset delivery.** Build output is served by `CanvasGanttsController#asset`
rather than from `public/plugin_assets`, so every request passes through the
Rails stack. Responses carry a long `Cache-Control` window and a validator, and
filenames are content-hashed, so a browser fetches the bundle and the font
subsets once. If your deployment terminates requests with a web server that
supports it, set `config.action_dispatch.x_sendfile_header` (`X-Sendfile` for
Apache, `X-Accel-Redirect` for nginx) so the file itself is served outside the
Ruby process.

**Compression.** The data payload is gzipped in-process when the client offers
`Accept-Encoding: gzip` and the body exceeds 4 KiB, because Redmine does not
mount `Rack::Deflater` and whether a reverse proxy compresses is deployment
specific. Anything in front that sees `Content-Encoding` already set will pass
the body through. Set `REDMINE_CANVAS_GANTT_DISABLE_GZIP=1` to turn this off,
for example if a proxy is configured to re-encode responses.

**Ruby YJIT.** Building the payload is plain Ruby work, so it scales with CPU
speed. The official Redmine images start Ruby without YJIT. Enabling it measured
2.2 s -> 1.1 s for a 10,000-issue data request on Redmine 7.0 / Ruby 4.0. On
Redmine 6.0 or later, add this line to `config/additional_environment.rb` and
restart Redmine:

```ruby
config.yjit = true
```

Setting `RUBY_YJIT_ENABLE=1` in the Redmine process environment has the same
effect. YJIT uses some extra memory, typically tens of megabytes per process.

**If the chart is still slow to open**, measure the server first: the data
endpoint should issue a small, constant number of queries regardless of issue
count. A per-issue query count means something in the payload is no longer
preloaded, which is a bug worth reporting rather than a limit to tune around.
Lowering the safety limits above does not make a large project faster; it only
turns an oversized response into an HTTP 413.

The 2026-09-09 investigation of a 10,000-issue hierarchy found a version-progress
N+1 and records the reproducible profile, root cause, and implementation handoff
in [the performance investigation](docs/performance/2026-09-09-10000-issue-investigation.md).

### Business calendars

Canvas Gantt can use named business calendars for weekly non-working days, country holidays, company shutdowns, and substitute working days. The same resolved calendar drives dependency validation, automatic scheduling, critical-path calculations, Canvas background shading, and direct task-date changes. When a non-working day is selected during Gantt drag/resize or sidebar date editing, the start date is normalized forward to the next working day and the due date backward to the previous working day. This feature requires no database migration. Holiday data is read-only runtime configuration stored in external YAML files; it is never stored in `Setting.plugin_redmine_canvas_gantt`.

The default directory is `<Rails.root>/config/redmine_canvas_gantt/business_calendars`. Set `REDMINE_CANVAS_GANTT_CALENDAR_DIR` to use another directory. Copy [the bundled examples](examples/business_calendars/) as a starting point:

```text
business_calendars/
├── settings.yml
├── generated/JP.yml
├── generated/US.yml
└── custom/company-us.yml
```

`settings.yml` selects the Redmine-wide default and assigns calendars by project identifier. A child project inherits the nearest parent assignment.

```yaml
schema_version: 1
default_calendar: company-us
project_calendars:
  us-project: company-us
  japan-project: JP
```

A custom calendar can inherit a generated country calendar. `non_working` adds a company holiday; `working` overrides a country holiday or weekly non-working day.

```yaml
schema_version: 1
calendar:
  id: company-us
  name: US Company Calendar
  base: US
  managed: false
days:
  - date: 2027-08-12
    name: Company summer holiday
    type: non_working
  - date: 2027-09-18
    name: Substitute workday
    type: working
```

Country files can be generated without adding the `holidays` gem to Redmine's production bundle:

```bash
cd tools/holiday_generator
bundle install
bundle exec ruby generate.rb --region us --calendar-id US --name United States \
  --from 2026 --to 2030 \
  --output /path/to/business_calendars/generated/US.yml
```

Keep company changes in `custom/`; `--force` replaces only files marked `calendar.managed: true`. The runtime checks relative path, modification time, and size every 60 seconds and atomically swaps in a fully validated snapshot after a change. Set `REDMINE_CANVAS_GANTT_CALENDAR_RELOAD_INTERVAL` to another non-negative number of seconds. Symlinks that resolve outside the configured calendar root are rejected; symlinked directories are not traversed. A missing directory or `settings.yml` falls back to Redmine's standard non-working weekdays. An invalid configuration logs a warning and continues calendar-dependent relation and auto-schedule operations with that same weekday fallback; a failed reload logs a warning and retains the last valid snapshot.

For Docker, set the directory explicitly and mount the calendar directory. The official Redmine image
changes ownership of the configuration directory during startup, so omit `:ro` when using that image.
The plugin treats holiday data as read-only after startup.

```yaml
services:
  redmine:
    environment:
      REDMINE_CANVAS_GANTT_CALENDAR_DIR: /etc/redmine/business_calendars
    volumes:
      - ./business_calendars:/etc/redmine/business_calendars
```

For Kubernetes, mount one read-only ConfigMap (or another read-only volume) at the same path and set the same environment variable. Every Puma worker keeps an independent in-memory snapshot, and every Pod must see identical files. ConfigMap updates are detected on the next reload check; there is no real-time push.

Uninstalling the plugin does not delete this external directory or ConfigMap. Remove it separately only when its holiday data is no longer needed. This preserves the existing **No database migration** and easy-uninstall behavior.

### Compatibility note

If `redmica_ui_extension` applies Select2 behavior that interferes with Canvas Gantt controls, open **Administration** -> **Plugins** -> **Redmica UI Extension** -> **Configure** and disable searchable select boxes.

## Docker Quick Start

This repository includes `docker-compose.yml` for running a local Redmine 7.0.0 + MariaDB 11.4 environment. Set `REDMINE_IMAGE` to `redmine:6.0.6` or `redmine:6.1.2` to run a compatibility version instead.

GitHub Actions continuously verifies Redmine 6.0.6, 6.1.2, and 7.0.0 with backend specs and Redmine E2E coverage. Redmine 6.0.6 runs the targeted compatibility suite (smoke, business calendar, mutation contract, and baseline permissions). Redmine 6.1.2 and 7.0.0 run the full Redmine Playwright suite. Redmine 7.0.0 is also validated locally with the MariaDB 11.4 Compose database.

To use a custom holiday calendar, add the following settings to the `redmine` service. Place
`settings.yml` and the calendar YAML files under `business_calendars/`, including the `generated/`
and `custom/` directories.

```yaml
services:
  redmine:
    environment:
      RAILS_ENV: production
      REDMINE_CANVAS_GANTT_CALENDAR_DIR: /usr/src/redmine/config/redmine_canvas_gantt/business_calendars
    volumes:
      - ./business_calendars:/usr/src/redmine/config/redmine_canvas_gantt/business_calendars
```

Do not use `RAILS_ENV: development` with the official image unless the `listen` gem is added separately;
the image does not include it by default.

### Start the stack

```bash
docker compose up -d --wait
```

To start Redmine 6.1.2 instead:

```bash
REDMINE_IMAGE=redmine:6.1.2 docker compose up -d --wait
```

For Redmine 6.0.6, use `REDMINE_IMAGE=redmine:6.0.6`.

Open Redmine at [http://localhost:3000](http://localhost:3000).

### Load initial data

```bash
docker compose exec -T -e REDMINE_LANG=en redmine bundle exec rake redmine:load_default_data
docker compose exec -T redmine bundle exec rake db:fixtures:load
```

### Enable Canvas Gantt in a project

1. Open the target project.
2. Go to **Settings** -> **Modules**.
3. Enable **Canvas Gantt**.
4. Ensure the active role has `view_canvas_gantt` and the relevant standard Issue permissions if editing is required. To save baselines, also grant `manage_canvas_gantt_baseline`.

### Stop the stack

```bash
docker compose down
```

## Development

The SPA frontend lives in `spa/`.

```bash
cd spa
npm ci
npm run build
npm run lint
npm run test -- --run
```

For live frontend development:

```bash
cd spa
npm run dev
```

## License and fork status

This repository is a fork of
[tiohsa/redmine_canvas_gantt](https://github.com/tiohsa/redmine_canvas_gantt)
and stays under **GPL-2.0-only**, the same license as upstream and as Redmine
itself. Using and modifying it inside your own organisation carries no
publication obligation; those obligations begin only if you distribute the
plugin outside your legal entity. See [NOTICE.md](NOTICE.md) for the details
and [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) for bundled fonts.

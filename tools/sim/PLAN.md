# simkit — plan

A command-line tool that gives this agent kit (and the people using it) full control of the
iOS Simulator: screenshots, videos, simulator settings, a screen × device × language × appearance
matrix, design diffs with a score, reading what's on screen, tapping and typing, accessibility and
cut-off-text audits, and scripted flows.

> Status: **draft plan — nothing built yet.** `simkit` is a working name; rename before Phase 1.

---

## 1. Why

| Today | Problem |
|---|---|
| Agents run raw `xcrun simctl …` lines copied from `CLAUDE.md` and agent files | Long, error-prone commands; every agent re-learns them; no waiting for the screen to settle |
| `ios-test-engineer` screenshots each screen by hand, then the largest text size, then landscape | Slow, easy to skip a screen, no record of what was covered |
| Design check = `tools/design/side-by-side.swift` pages, judged by eye | No number, no highlight of *where* it differs, can't fail a check automatically |
| `ios-localizer` screenshots Khmer by hand and looks for clipped text | Cut-off text is easy to miss |
| The main session has the simulator MCP (tap, swipe, screenshot) | **Subagents don't** — they can't read or drive the UI at all |
| RocketSim (paid Mac app) has a CLI for agents | Every machine needs it + a Pro licence; closed; not built around this kit's `-StartScreen` / `-MockScenario` / `Design/` conventions |

`simkit` fixes this with one command per job, small output that costs agents few tokens, and
features that know this kit's folders and launch arguments.

**Built from scratch.** No RocketSim code, assets, text or name. Its repo has no app source and a
proprietary licence; we only take the general idea that a simulator CLI for agents is useful.

## 2. Goals and non-goals

**Goals**
- One self-contained tool in `tools/sim/`, shipped with the kit by `tools/install-kit.sh`.
- Agent-first: compact text by default, `--json` for scripts, stable exit codes, no prompts.
- Knows the kit: reads `CLAUDE.md`-style config, `App/DebugLaunch.swift` (`StartScreen` cases
  and their `/// Design/screens/…png` comments), `Design/screens/`, `Screenshots/<feature>/<role>/`.
- Safe for several agents: one agent per simulator at a time (device lock).
- Phase 1 works with **only Xcode installed** — no extra permissions, no private APIs.

**Non-goals (for now)**
- Building the app is still `xcodebuild` (with a thin `simkit app build` wrapper that runs the
  exact `CLAUDE.md` command — it never adds `-derivedDataPath`).
- Real devices. Simulator only.
- Replacing XCUITest. UI tests stay the source of truth for behaviour; simkit is for looking,
  poking, auditing and capturing.
- A Mac app with windows (see Phase 3, optional).

## 3. Design principles

1. **No third-party dependencies** (CLAUDE.md rule). Hand-written argument parsing; Foundation,
   AppKit, CoreGraphics, ImageIO, ApplicationServices only. (Swift Argument Parser would be nicer
   — open decision D3.)
2. **Small answers.** Every command prints the least that is useful, e.g.
   `ok shot Screenshots/fav/test/01-favorites.png 1206x2622 settled=0.8s`. `--json` gives the full
   object.
3. **Wait for the screen to settle** before any screenshot, read or audit: take frames until two in
   a row match (or a timeout), so agents never capture a half-animated screen.
4. **Fail loudly and helpfully.** Errors say what to do next (`no booted simulator → simkit boot
   "iPhone 17 Pro"`).
5. **Never write inside `App/`, `Core/`, `Extensions/`, `Tests/`, `UITests/`** (synchronized
   folders end up in the bundles). Default output root is `Screenshots/`.
6. **Deterministic.** Clean status bar (9:41, full battery) on by default for captures; fixed
   order of matrix runs; output file names derived from inputs, never timestamps.

## 4. Architecture

```
tools/sim/
├── PLAN.md                      this file
├── README.md                    usage (written in Phase 1)
├── simkit                       shell wrapper: builds on first use / when sources change, then runs
├── Package.swift                macOS 14+, Swift 6, no dependencies
├── Sources/
│   ├── simkit/                  main.swift — argument parsing, dispatch, output formatting
│   └── SimKitCore/
│       ├── Shell/               Process runner (timeouts, stdout/stderr capture, background jobs)
│       ├── Simulator/           simctl wrapper: list/resolve/boot devices (JSON from `simctl list -j`), device lock
│       ├── Config/              reads simkit.json + CLAUDE.md fallback (scheme, bundle id, devices, languages)
│       ├── Project/             parses App/DebugLaunch.swift (StartScreen cases ↔ design PNG), Design/screens/
│       ├── Capture/             screenshot, video, wait-for-settle, status bar
│       ├── Environment/         appearance, text size, location, privacy, push, URLs, media, pasteboard
│       ├── Matrix/              matrix planner + runner + index.json + contact sheet
│       ├── Imaging/             load/scale/crop, pixel diff, SSIM, heatmap, contact sheet, side-by-side pages
│       ├── UI/          (P2)    element tree, coordinates (window ↔ device points), input (tap/swipe/type)
│       ├── Audit/       (P2)    accessibility rules, contrast, cut-off text
│       ├── Flow/        (P2)    JSON flow runner, recorder, XCUITest export
│       └── Output/              compact text / JSON rendering, exit codes
└── Tests/SimKitCoreTests/       unit tests + image fixtures
```

- `tools/sim/simkit` is the entry point agents call. It runs
  `swift build -c release --package-path tools/sim` when `.build/release/simkit` is missing or older
  than any source file, then `exec`s it. `.build/` is git-ignored and excluded by `install-kit.sh`.
- **Config** — `simkit.json` at the project root (optional). Missing keys fall back to `CLAUDE.md`
  values (scheme, bundle id, simulator, iPad simulator, languages), then to defaults:

```json
{
  "scheme": "MyApp",
  "bundleId": "com.company.app",
  "devices": { "iphone": "iPhone 17 Pro", "ipad": "iPad Pro 13-inch (M5)" },
  "languages": ["en", "km"],
  "launchArgs": ["-UseMockData", "YES"],
  "outputRoot": "Screenshots",
  "settle": { "timeout": 5.0, "interval": 0.25 },
  "diff": { "ignoreTop": 54, "ignoreBottom": 34, "passScore": 92 }
}
```

- **Device lock** — `simkit` takes a lock file per device UDID (`~/Library/Caches/simkit/locks/<udid>`)
  for commands that change state, so two agents never drive the same simulator. `--wait-lock 60`
  waits instead of failing.
- **Exit codes** — `0` ok · `1` usage error · `2` environment problem (no Xcode, no device, no
  permission) · `3` check failed (diff below threshold, audit errors) · `4` timeout.

## 5. Phase 1 — Capture, environment, matrix, design diff (no permissions needed)

### 5.1 Setup and devices
| Command | Does | Built on |
|---|---|---|
| `simkit doctor` | Xcode version, runtimes, configured devices exist, booted devices, config found, StartScreen cases found, (P2) Accessibility permission | `xcodebuild -version`, `simctl list -j` |
| `simkit devices [--booted]` | Short list: name, UDID, state, runtime | `simctl list devices -j` |
| `simkit boot <name\|iphone\|ipad>` | Boot + wait until ready (`bootstatus`) | `simctl boot`, `simctl bootstatus -b` |
| `simkit shutdown <device\|all>` | | `simctl shutdown` |

`--device <name|udid|iphone|ipad>` works on every command; default = the one booted device, or
the config's iPhone.

### 5.2 App
| Command | Does |
|---|---|
| `simkit app build` | Runs the exact `CLAUDE.md` build command (`-quiet build-for-testing`), prints errors only |
| `simkit app install` | Finds `BUILT_PRODUCTS_DIR` via `-showBuildSettings`, installs the `.app` |
| `simkit app launch [--screen <case>] [--scenario filled\|empty\|error\|loading] [--lang km] [--width 375] [-- <extra args>]` | Terminates, then launches with `-UseMockData YES -StartScreen … -MockScenario … -AppleLanguages "(km)" -AppleLocale km_KH -SimulateWidth …`, waits for settle |
| `simkit app terminate \| uninstall \| container [data\|app]` | |
| `simkit app reset` | Uninstall + reinstall (fresh state without erasing the whole simulator) |
| `simkit screens` | Lists `StartScreen` cases and the design PNG each one maps to (parsed from `App/DebugLaunch.swift`) |

### 5.3 Capture
| Command | Does |
|---|---|
| `simkit shot <out.png> [--no-clean-bar] [--no-settle] [--mask safe-areas]` | Clean status bar → wait for settle → `simctl io screenshot` → restore bar |
| `simkit video start <out.mp4> [--codec h264]` / `simkit video stop` | `simctl io recordVideo` in the background, PID file per device, stop sends SIGINT so the file is finalized |
| `simkit video record <out.mp4> --duration 5` | Start, wait, stop |
| `simkit wait-stable [--timeout 5]` | Just the settle wait, for scripts |
| `simkit sheet <out.png> <img…> [--cols 4] [--labels …]` | Contact sheet of many screenshots, labelled |
| `simkit compare <out.png> <name> <design> <app> …` | Same pages as `tools/design/side-by-side.swift` (moved into SimKitCore; the old script stays as a thin wrapper so agent files keep working) |

### 5.4 Environment
| Command | Built on |
|---|---|
| `simkit appearance light\|dark` | `simctl ui appearance` |
| `simkit text-size <xs…xxxl\|ax1…ax5\|default>` | `simctl ui content_size` (friendly names → `accessibility-extra-extra-extra-large` etc.) |
| `simkit status-bar clean\|reset` | `simctl status_bar override --time 9:41 …` / `clear` |
| `simkit location set <lat,lon\|preset>` / `route <file.gpx\|preset>` / `clear` | `simctl location set/start/clear`; presets: Phnom Penh, Siem Reap, Cupertino, London |
| `simkit privacy grant\|revoke\|reset <service> [--bundle id]` | `simctl privacy` (photos, camera, location, contacts, …) |
| `simkit push <payload.json\|--title "…" --body "…">` | `simctl push` (generates the APNs JSON when given title/body) |
| `simkit open <url>` | `simctl openurl` (deep links, universal links) |
| `simkit media add <files…>` | `simctl addmedia` (photos/videos into the library) |
| `simkit paste <text>` / `simkit clipboard` | `simctl pbcopy` / `pbpaste` |
| `simkit logs [--since 2m] [--level error] [--grep text]` | `simctl spawn log show --predicate 'subsystem == "<bundle id>"'` |
| `simkit keychain reset` | `simctl keychain reset` |

### 5.5 Matrix — the main new feature
```
simkit matrix [--feature Favorites] [--role test]
              [--screens favorites,favoriteDetail | all]
              [--devices iphone,ipad] [--appearance light,dark] [--text-size default,ax5]
              [--lang en,km] [--scenario filled,empty,error]
              [--compare]            # also run design diff for every shot that has a design PNG
              [--dry-run]            # print the plan and the number of shots, run nothing
```
- Plans every combination, orders them to change slow things least often
  (device → language → appearance/text size → scenario → screen), prints the total first.
- Per shot: `app launch --screen <case> …` → settle → `shot`.
- Output: `Screenshots/<feature>/<role>/matrix/<device>/<lang>-<appearance>-<size>/<NN>-<screen>[-<scenario>].png`
- Writes `matrix/index.json` (every shot, its settings, file, diff score) and one contact sheet per
  device/language, so an agent opens a few sheets instead of 60 images.
- Restores appearance, text size, language and status bar when done (also on Ctrl-C).
- `--resume` skips shots that already exist (for long runs that were interrupted).
- Rotation: `simctl` can't rotate; the plan keeps landscape in UI tests (`XCUIDevice.orientation`).
  Phase 2 may add rotation through the Simulator menu (Accessibility permission).

### 5.6 Design diff with a score
```
simkit diff <design.png> <app.png> [--out diff.png] [--ignore-top 54] [--ignore-bottom 34] [--pass 92]
simkit diff --matrix Screenshots/<feature>/<role>/matrix   # every shot with a mapped design
```
1. Scale the app screenshot to the design's width (designs are often 1x/2x/3x web exports).
2. Crop the status bar and home indicator (config) — those never match.
3. Score = 100 × weighted mix of SSIM (structure, 8×8 windows on luma) and the share of pixels
   within a colour tolerance (ΔE in Lab space). Both are cheap, pure CoreGraphics math.
4. Find differing regions: threshold the per-pixel difference, merge into boxes (connected
   components on a downscaled grid), drop tiny ones.
5. Output image: design | app | heatmap overlay with numbered red boxes.
   Compact text: `diff favorites 87.4 FAIL  3 regions: #1 (0,412 390x88) #2 … → diff.png`
6. Exit `3` when any score is below `--pass`, so it can gate a pipeline step.

Known limits written in the README: real data vs. design placeholder text, fonts rendering
differently on web vs. iOS, and content longer than the design screen. The score is a guide for
the agent, not a verdict; the side-by-side pages stay.

### 5.7 Phase 1 done when
- All commands above work on iPhone and iPad simulators on Xcode 26, with unit tests for parsing
  (`simctl` JSON, `DebugLaunch.swift`, config) and imaging (diff fixtures: identical, shifted
  2px, colour change, missing element).
- A full matrix of a sample app (≥ 4 screens × 2 devices × 2 languages × 2 appearances) runs
  unattended, resumes after interruption, and restores the simulator.
- `README.md` with every command and an example output.
- Agent files updated (section 8), and `.claude/settings.json` allows `Bash(tools/sim/simkit *)`.

## 6. Phase 2 — Read the screen, drive it, audit it (needs Accessibility permission)

### 6.1 Spike first (2–3 days, decision D4)
Reading the iOS view tree and sending touches has three possible routes. Build a throwaway
prototype of each, then pick one per job:

| Route | How | Pros | Cons |
|---|---|---|---|
| **A. macOS Accessibility on Simulator.app** | `AXUIElement` of the Simulator window; Simulator bridges iOS accessibility to macOS | Public API; no app changes | Needs Accessibility permission for the terminal; tree may be partial; must map window coords ↔ device points (window size, scale, bezel) |
| **B. Private CoreSimulator / SimulatorKit** (what idb and similar tools use) | Accessibility translation + HID events straight into the simulator | Full tree, real touches, works with the window hidden | Private API — can break with each Xcode; must load frameworks at runtime by path |
| **C. XCUITest runner** | A small UI-test bundle that starts a local HTTP server inside the test runner and answers "tree / tap / type" | Public and stable API, exactly what UI tests see | Needs a test target built per app, slower start, ties up the build folder |

Criteria: tree completeness on 5 test screens (lists, sheets, tab bar, alerts, keyboard), tap
accuracy, speed (read < 150 ms, tap < 500 ms), behaviour with the window in the background,
iPad, and how likely it is to break on the next Xcode. Likely outcome: B for speed with A as
fallback — but the spike decides.

### 6.2 Commands
| Command | Does |
|---|---|
| `simkit elements [--mode nav\|act\|all] [--at x,y] [--json]` | Visible elements: role, label, value, identifier, frame (device points), enabled. `nav` = only things you can go to, `act` = only tappable/typeable. One line each, ids short (`e12`) |
| `simkit find <text\|--id id\|--role button>` | Matching elements only |
| `simkit tap <e12 \| --id favButton \| --label "Save" \| --at x,y> [--long 0.8]` | Taps, waits for settle, prints what changed on screen (new/removed elements, short) |
| `simkit swipe up\|down\|left\|right [--on e12] [--distance 0.5]` / `simkit scroll-to <text\|--id>` | |
| `simkit type "<text>" [--into e5] [--submit]` | Types via HID (or pasteboard + paste for non-Latin text such as Khmer) |
| `simkit button home\|lock\|siri\|volume-up\|volume-down` / `simkit key return\|delete\|…` | |
| `simkit screen` | One-paragraph summary: title, main elements, alerts/sheets present, keyboard up |
| `simkit snapshot <out.png>` | Screenshot with numbered element boxes (so a model can say "tap 7") |
| `simkit rotate left\|right` | Through the Simulator Device menu (if the route supports it) |

### 6.3 Audits
```
simkit audit [--rules …] [--severity error|warning] [--json]       # accessibility
simkit clip-check [--lang km]                                       # cut-off / overlapping text
simkit audit --matrix Screenshots/<feature>/<role>/matrix           # every shot in a matrix run
```
Accessibility rules (each with a suggested SwiftUI fix in the output):
- Interactive element without a label · image without a label or not hidden
- Tap target smaller than 44×44 pt
- Two elements with the same label next to each other / duplicate identifiers
- Text contrast below 4.5:1 (3:1 for large text) — colours sampled from the screenshot inside the
  element frame (text colour = darkest/lightest cluster, background = border pixels)
- Element partly or fully off screen at the current text size
- Score 0–100 and counts, like the rest of the kit's reports.

Cut-off text: `…` at the end of a label's value, a label's text wider than its frame (measured
with the system font at the current text size), overlapping text frames, text under the keyboard
or home indicator. Run per language — the main use is Khmer at large text sizes.

### 6.4 Flows
A flow is a JSON file next to the feature's screenshots (not in `UITests/`):
```json
{ "name": "login", "launch": { "screen": "login", "scenario": "filled" },
  "steps": [
    { "tap": { "id": "emailField" } }, { "type": "test@example.com" },
    { "tap": { "label": "Sign In" } }, { "expect": { "id": "homeTitle", "timeout": 3 } },
    { "shot": "02-home" } ] }
```
| Command | Does |
|---|---|
| `simkit flow run <flow.json> [--video out.mp4] [--touches]` | Runs steps, stops at the first failed `expect` with a screenshot + element list |
| `simkit flow record <flow.json>` | Watches what the user does in the Simulator and writes the steps (needs route B or A events) |
| `simkit flow export <flow.json> --xcuitest` | Prints an XCUITest method for `ios-test-engineer` to paste into `UITests/` (simkit never writes there) |

Demo videos: `--touches` turns on the Simulator's show-touches setting during the recording.

### 6.5 Phase 2 done when
- Spike report written (`tools/sim/docs/phase2-spike.md`) and route chosen.
- `elements`, `tap`, `type`, `swipe`, `audit`, `clip-check`, `flow run/export` work on iPhone and
  iPad in light/dark and English/Khmer.
- `simkit doctor` explains the Accessibility permission step clearly (the user grants it once in
  System Settings — simkit never changes it).

## 7. Phase 3 — Optional, only if needed

| Feature | Plan |
|---|---|
| **Network log** | A Debug-only `URLProtocol` logger in `Core/Networking` (owned by `ios-data-engineer`) writing JSON lines into the app's container. `simkit net [--since 1m] [--failed] [--url /orders]` reads it via `simctl get_app_container`. No proxy, no certificates; covers URLSession only. |
| **Mock switch at runtime** | `simkit mock <scenario>` writes a file in the app container that the Debug app watches, so scenarios change without relaunch. |
| **Design overlay** | Small SwiftUI macOS app: floating, click-through window over the Simulator showing the design PNG with an opacity slider, grid and rulers. |
| **Device frames** | Only with frame images whose licence allows it (e.g. Apple Design Resources terms — check first). |
| **Performance** | `simkit perf launch` (cold launch time over N runs), memory snapshot via `simctl spawn … footprint`. |
| **Crash grouping** | Pipe simulator crash logs into `tools/crash/group-crashes.py`. |

## 8. How the kit uses it

| Role | Today | With simkit |
|---|---|---|
| `ios-test-engineer` | Manual screenshots, manual largest-text pass, eyeballed comparison | `simkit matrix --compare --text-size default,ax5`, then `simkit audit --matrix`; report table filled from `index.json` (P2) |
| `swiftui-developer` | Builds blind until the test engineer checks | Quick self-check: `simkit app launch --screen x && simkit diff …` |
| `ios-localizer` | Manual Khmer screenshots | `simkit matrix --lang en,km --compare` + `simkit clip-check --lang km` (P2) |
| `ios-release-manager` | Manual status bar override + screenshots | `simkit matrix --screens <store list> --devices iphone,ipad` (clean bar is the default) |
| `ios-docs-writer` (user guide) | Manual screenshots | `simkit shot` / `simkit flow run --video` (P2) |
| `ios-debugger` | Reads crash text only | `simkit logs`, `simkit flow run` to reproduce (P2) |
| main session | Simulator MCP | Same, plus matrix and diff |

Changes outside `tools/sim/` (done by the main session after Phase 1, not by simkit itself):
- `.claude/settings.json`: allow `Bash(tools/sim/simkit *)`.
- `CLAUDE.md` "Build & test": short simkit section replacing the long `simctl` lines.
- Agent files above: swap manual steps for simkit commands.
- `tools/install-kit.sh`: copy `tools/sim/` but never `tools/sim/.build/`.
- `.gitignore`: `tools/sim/.build/`.

## 9. Testing simkit itself
- **Unit tests** (`swift test --package-path tools/sim`): argument parsing, config merge,
  `simctl list -j` parsing (fixtures from Xcode 26), `DebugLaunch.swift` parsing, matrix planning
  and naming, diff/SSIM on fixture PNGs, contrast maths, compact output snapshots.
- **Integration script** `tools/sim/scripts/smoke.sh`: boots the iPhone simulator, runs each
  command against Apple's Settings / a small fixture app, checks exit codes and output files.
  Run by hand before each release of the kit (no CI yet).
- **Xcode upgrade check** (Phase 2 route B): `simkit doctor --deep` exercises the private API paths
  and says exactly what broke.

## 10. Milestones

| # | Milestone | Contents | Estimate |
|---|---|---|---|
| M0 | Decisions | Name, D1–D5 below | — |
| M1 | Skeleton | Package, wrapper script, config, shell runner, `doctor`, `devices`, `boot`, output/exit codes, tests | 1–2 days |
| M2 | App + capture + environment | §5.2–5.4, settle wait, device lock | 2–3 days |
| M3 | Matrix | §5.5, index.json, contact sheets, resume, restore | 2–3 days |
| M4 | Design diff | §5.6, move side-by-side into core, fixtures | 2–3 days |
| M5 | Kit integration | README, agent file + CLAUDE.md + settings changes, smoke script | 1 day |
| M6 | Phase 2 spike | Three routes, report, decision | 2–3 days |
| M7 | Read + drive | `elements`, `find`, `tap`, `swipe`, `type`, `screen`, `snapshot` | 4–5 days |
| M8 | Audits | `audit`, `clip-check`, matrix mode | 3–4 days |
| M9 | Flows | `flow run/record/export`, demo videos | 3 days |
| M10 | Phase 3 picks | Only what's chosen | — |

Phase 1 (M1–M5) ≈ 2 weeks of focused work; Phase 2 (M6–M9) ≈ 2–3 weeks.

## 11. Risks

| Risk | Mitigation |
|---|---|
| Xcode updates change `simctl` output or private APIs | Parse `-j` JSON only; private APIs isolated behind one protocol with route A fallback; `doctor --deep` |
| Accessibility permission (Phase 2) blocks agents | Phase 1 needs none; `doctor` explains the one-time grant; commands that need it fail with exit 2 and the steps |
| Two agents fight over one simulator | Device lock; matrix can use a cloned device (`simctl clone`) per agent |
| Builds collide ("database is locked") | `simkit app build` is the same single shared build; it takes a global build lock too |
| Diff scores mislead (placeholder text, web fonts) | Ignore regions, per-screen thresholds in `simkit.json`, side-by-side pages always produced too |
| Settle wait never settles (spinners, animations) | Timeout → capture anyway and print `settled=no`; `--no-settle` |
| Matrix runs take long | `--dry-run` count first, `--resume`, ordering to minimise relaunches and setting changes |

## 12. Open decisions
- **D1 — Name.** `simkit` (working name), or something else.
- **D2 — Default output.** Compact text (recommended for agents) with `--json`, or JSON by default.
- **D3 — Swift Argument Parser.** Apple's package, but still a dependency → needs your approval.
  Plan assumes hand-written parsing.
- **D4 — Phase 2 route.** Decided by the spike (§6.1). Using private simulator frameworks (route B)
  is fast but can break on Xcode updates — your call after the report.
- **D5 — Phase 3.** Which, if any: network log, runtime mock switch, overlay app, frames, perf.

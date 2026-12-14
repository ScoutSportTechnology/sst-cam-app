# SST Cam — current-state UI audit (pass 1)

**Scope:** Android emulator, dev flavor with mock camera and seed switch enabled (some lists remained empty). Screenshots on the Design canvas are observations, not redesigns. One canvas row per bottom-navigation tab; subpages and transient states belong to their parent tab. Findings below distinguish what the emulator shows from source-level concerns. No production device, real camera, or alternate form factor was tested in this pass. The emulator exited with SIGSEGV during repeated connection attempts, so connected-camera states and several seeded navigation paths remain **not captured**.

**Canvas:** `design/sst-cam-current-state/design.json` · screenshots in `design/assets/`.

## Method

- Capture each current screen at the emulator's native viewport and preserve the displayed UI without replacing it with illustration.
- Trace tab and nested navigation with the app's visible controls. Nineteen PNGs were captured; this is **not exhaustive screen coverage**. A screen not reachable in the mock state is marked *not captured*, not invented.
- Audit against ui-ux-pro-max priorities: accessibility and touch first, then layout/feedback, information hierarchy and navigation. Findings should cite the screen and the visible or source-level evidence.

## Cross-screen observations from source (verify visually in captures)

1. **Normal-size muted text may miss contrast.** The theme's `T.ink3` is white at 38% opacity and `T.ink4` at 22% over `#0A0A0A`; their approximate contrast ratios are 3.50:1 and 1.91:1 respectively on the base background, under the 4.5:1 target for normal text. They are used in supporting labels/icons; actual rendered color depends on each surface and must be checked by role. Source: `lib/core/theme/tokens.dart`.
2. **Shared small/medium buttons expose 30dp and 40dp heights.** Android's recommended touch area is 48dp; if their clickable `InkWell` has no enlarged semantic hit area, those sizes risk mistaps. Source: `lib/core/widgets/wf_button.dart:36-40`. Review visual density and actual semantics separately; a screenshot cannot prove a hit region.
3. **Navigation has five destinations.** Main, Teams, Match, Video, Settings are kept mounted in an `IndexedStack`, and the Match destination changes between landing, setup and session without creating another bottom-nav destination. Source: `lib/core/shell/app_shell.dart`, `lib/features/match/match_page.dart`.

## Main

- **Source map:** `MainPage` has one hero camera/preview card, connect or connected controls, a 2×2 telemetry grid and a one-camera note. Its disconnected and connected states differ; do not treat a screenshot of one as evidence for the other. `lib/features/camera/main_page.dart:51-92,144-278`.
- **Captured:** `design/assets/main-no-camera.png` — disconnected, no camera selected (mock dev app). The large striped preview occupies the top half of the content, followed by an unmistakable yellow “Connect camera” action, 2×2 telemetry placeholders and a muted “One camera at a time” note.
- **Visible finding:** “LIVE THUMBNAIL” remains written inside the disconnected placeholder, potentially implying a live feed even though the adjacent status explicitly says DISCONNECTED. This is an interpretation to test with users, not a claim that the camera was live. Connection action is prominent; placeholder dashes are distinct from zero.
- **Captured:** `design/assets/discovery-scanning.png` — discovery while scanning, two mock cameras found. There is a visible Stop action, per-device Connect buttons, and a three-item help card.
- **Visible finding:** the help bullets are low-contrast, small copy inside a darker card; test readability against the actual rendered surface. Scanning status and the nearby results are clear, with room for a busy list.
- **Review focus:** compare connected state for preview controls, status and telemetry; verify tiny status/caption legibility and whether the large blank preview pushes other priorities downward.

## Teams

- **Source map:** search and filters precede the team list; an add FAB opens a team form, and tapping a row opens team detail with roster/matches/stats. `lib/features/teams/teams_page.dart:22-91,434-435`.
- **Captured:** `design/assets/teams-empty.png` — unseeded/empty state with search, All sports filter, “No teams yet” messaging, a full-width “+ Add a new team” CTA and a second plus FAB.
- **Visible finding:** the two simultaneously visible add affordances lead to the same action, so the FAB duplicates the empty-state CTA and increases visual competition. The search/filter remain visible even when there is nothing to search or filter; consider whether they help orientation. This is an observation, not a redesign instruction.
- **Captured:** `design/assets/teams-add-sheet.png` — Add team sheet with the team name focused and Android keyboard open. The sheet is scrollable, but only its first two labels are visible above the keyboard in this state; verify that the Save action remains discoverable after scrolling.
- **Review focus:** search clear target (a 16dp `GestureDetector` icon in source), filter density, list hierarchy, team-detail tabs and form labels. Seeded state/detail pending capture.

## Match

- **Source map:** landing → setup → session within one shell tab. Landing includes search, filters and a plus menu; setup is a review/configuration form; session has stateful controls. `lib/features/match/match_page.dart:126-152`, `lib/features/match/landing_screen.dart:20-104`.
- **Captured:** `design/assets/match-empty.png` — landing with no upcoming matches, search, two filters, a primary Schedule a match CTA, secondary Record a training session action and a plus FAB.
- **Visible finding:** the plus FAB offers actions already exposed in the empty state, echoing the duplicate-CTA pattern in Teams. The explanation sends users to “Video” and “Teams” for past matches; this is helpful cross-tab wayfinding but long muted body copy.
- **Captured:** `design/assets/match-create-sheet.png` — plus FAB opens a two-choice bottom sheet for Training session or Match. The same choices remain visible, dimmed, on the empty landing behind it, confirming redundant entry points in this state.
- **Review focus:** whether setup distinguishes reversible configuration from a live session, recording/streaming state clarity, clock/score hierarchy and safe destructive actions. A screenshot cannot prove the lifecycle; no real recording should be initiated merely for audit. Seeded setup/session pending capture.

## Video / Library

- **Source map:** app bar says *Library* while bottom navigation says *Video*. Search, two filters and a match list/empty state lead to match detail and download UI. `lib/features/video/video_page.dart:44-109,185-214,231-232`.
- **Captured:** `design/assets/library-seeded.png` — seven seeded match rows with team monograms, results, dates and yellow On device badges on some entries.
- **Visible finding:** the Video/Library title mismatch is present in the actual shell. “On device” badges are prominent, but the unbadged rows do not explicitly say whether they are remote, unavailable, or simply not downloaded; compare detail before treating this as a missing-state bug. Long team names wrap and increase row height, while chevrons remain aligned.
- **Captured:** `design/assets/video-detail.png` — one undownloaded match detail: black playback area, bright Download to watch action, event timeline/list with two selected clips, and a second fixed Download · 2 clips action at the bottom.
- **Visible finding:** two primary-yellow download actions compete in the same viewport; their scopes differ (full match vs selected clips), but that distinction is carried by small text and position. The large black preview area communicates unavailable playback without an explicit placeholder illustration; events are selectable by checkbox and highlight. The bottom CTA sits close to the system gesture bar, so inspect safe-area clearance on device.
- **Captured:** `design/assets/video-download-sheet.png` — bottom sheet with Full game, All highlights, Selected highlights, a Burn in scoreboard overlay checkbox, Cancel and Start download.
- **Visible finding:** the sheet reveals that highlight downloads require the full game on device, so the earlier CTA distinction is real. Secondary explanatory text is small and low contrast, and the selected option uses both radio and bright border. The bottom action rests directly above the system gesture region; accessibility/safe-area behavior needs device testing beyond pixels.
- **Review focus:** title mismatch, search clear target (a 16dp `GestureDetector` icon in source), recording provenance/offline state, filter feedback and download status.

## Settings

- **Source map:** camera banner/card followed by a single navigation card for Users, Sport setups, Streaming destinations, Network, Calibration, Auto-stop, Backup & restore, Diagnostics and Developer; a second card shows Theme, Permissions and About. `lib/features/settings/settings_page.dart:42-199`.
- **Captured:** `design/assets/settings-disconnected.png` — disconnected banner and the top of the long settings list; About/Theme/Permissions lie below the viewport and require scrolling.
- **Visible finding:** the “No camera connected” banner asks users to connect to manage users, formats and streaming destinations, but those rows are visible and navigable below even while disconnected. This could imply a stricter dependency than the UI actually enforces. Nine rows of diverse purpose are packed into one card with subtle dividers; Auto-stop's inline value/chevron differs from the page-navigation chevrons.
- **Captured:** `design/assets/settings-users.png` — two visible operator profiles both named “Coach,” with radio selection and delete icon per row; `design/assets/settings-sport-setups-empty.png` — empty state with small, low-emphasis explanatory copy and plus FAB.
- **Captured:** `design/assets/settings-streaming-empty.png` — empty destinations screen with one sentence and plus FAB, same visual pattern as Sport setups.
- **Visible finding:** two identical “Coach” names and monograms are difficult to disambiguate at a glance. In both Sport setups and Streaming destinations the only action is a plus icon separated from small, muted centered guidance; the text says “Tap +” but is visually remote from the FAB.
- **Captured:** `design/assets/settings-network-disconnected.png`, `design/assets/settings-calibration.png`, `design/assets/settings-camera-calibration-disconnected.png` — Network and camera calibration explain their connection prerequisite with centered text; Calibration itself is an index with one row, adding an extra navigation step before the prerequisite message.
- **Visible finding:** disconnected Network and Camera calibration pages are nearly blank after the heading and do not offer a direct connect action; users must backtrack to reach the Settings banner or Main. The calibration index has one entry, which may feel like an unnecessary intermediate level, but preserving its state here is intentional.
- **Captured:** `design/assets/settings-backup.png` — two rows for export and restore, with no explanatory risk copy at this level. Source shows confirmation dialogs downstream; the screenshot alone does not prove whether those warnings are effective.
- **Captured:** `design/assets/diagnostics-disconnected.png` — camera/mic status tiles, disconnected notice, camera/app logs and app version; `design/assets/settings-developer.png` — seed/emulate switches on, endpoint URL fields and a disabled-looking red “Close & restart” button.
- **Visible finding:** Diagnostics represents disconnected camera metrics with dashes and mic states as “Offline,” which communicate absence differently in adjacent tiles. Developer Settings packs long technical descriptions into narrow cards and low-contrast labels; the red restart action looks unavailable in the captured state. These are dev-only screens, not the production workflow.
- **Review focus:** scannability of the long unheaded group, distinction of inert status rows from navigation, inline Auto-stop choice, camera-dependent capabilities, and warning hierarchy for backup/restore. Lower Settings section and logs pending capture.

## Boundaries and next pass

This is an evidence board, not a proposal. **Not captured:** connected Main/preview/telemetry, live Match setup/session, populated Teams/detail/roster/matches/stats, seeded Sport setups, lower Settings index, camera-dependent Network/Calibration/Diagnostics, and any flows requiring a real camera. The emulator SIGSEGV during mock connect interrupted capture; see the open capture-scope decision in Progress. Any redesign variants, behavior change, or implementation are deferred until the user's comments on this pass.

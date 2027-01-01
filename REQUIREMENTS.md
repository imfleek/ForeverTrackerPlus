# RXP ForeverTracker requirements and status (formerly AllTrackerRXP)

## Targets

| Target | Interface | Source pin (Gethe/wow-ui-source) | Status |
|---|---|---|---|
| forever | 16001 | `forever` @ `eac30af597e5aaa43a60f6675ef5fdcea100375f`, version 1.60.1.70790 (plugin snapshot 2026-11-04) | primary; not yet run in the client |
| retail (Midnight) | 120105 | `live` @ `297d7aaaa736f346b3e036f38ee088eaf7f8c07f`, version 12.1.5.70783 | listed in the TOC; not yet run in the client |

Confirm the interface numbers with `select(4, GetBuildInfo())` in each client.

## Requirements

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| QTS-1 | The default Blizzard objective tracker scrolls with the mouse wheel; no custom tracker | Forever: user reported the wheel moved the list in 0.1.1 and `/qts debug` showed `offset=654` in 0.2.0; full list reachable not yet confirmed |
| QTS-2 | AllObjectives RXP's steps scroll together with the tracker | RXP module is re-parented into the clip frame; confirmed present in `/qts debug` ("foreign modules: 1") |
| QTS-3 | Settings window via `/qts config` and a minimap button | implemented; fake-API tests only |
| QTS-4 | Sliders: scale, visible height, scroll speed (layout room removed, automatic) | implemented; fake-API tests only |
| QTS-5 | Checkbox: sort all quests by zone, with zone headers | 0.3.0: watch-list re-sort + header labels; not run in client |
| QTS-8 | Only quests scroll; header and RXP guide fixed | 0.3.0: first module anchor offset under a clipped viewport; not run in client |
| QTS-9 | Scrollbar right of tracker | 0.3.0; not run in client |
| QTS-6 | Checkbox: lock / unlock tracker position | implemented (drag bar); fake-API tests only |
| QTS-7 | Nothing blocked or tainted in combat | 0.2.3: no frame moves, re-parenting or `EnableMouseWheel` calls in combat |

## Source evidence

- `SimpleScriptRegionAPI:EnableMouseWheel` is declared `IsProtectedFunction = true` with `SecretArguments = NotAllowed` on Forever (source-declared; addon access and runtime behaviour unverified). It is therefore called once, at creation, out of combat.
- Blizzard's own `Blizzard_ObjectiveTracker` source for the Forever pin could not be read from this session; layout behaviour (available height, truncation) is inferred from AllObjectives RXP's code and from `/qts debug` output.

- In-game `/qts debug` (0.2.2/0.2.3, Forever): 155 wheel events received, so the wheel reaches the addon. The tracker's top equalled the screen height (1052.05) regardless of the scroll offset, which indicates the tracker was clamped to the screen and pulled back each time it was moved. 0.2.4 turns clamping off (`SetClampedToScreen(false)`, out of combat) and re-applies it if Blizzard re-enables it. Not yet confirmed in the client.

## Open items

- Built-in Settings-menu registration (the plugin's baseline for addon options) is not done; the custom window was requested explicitly.
- Localization catalog not done (English only).
- Controller support for the settings window not assessed.
- Runtime testing route chosen by the user: Witchcraft in-game on WoW Forever. No Witchcraft tools are connected to this session, so the user runs the in-game steps and pastes `/qts debug` output.

## Settings window style (0.8.1)

- Reference: user-supplied ClassicUI Forever screenshot (gold dialog style) as the accepted design, plus the request to look native to Forever.
- Default style "Forever": `DialogBorderTranslucentTemplate` (shared dialog NineSlice, as in Forever's Edit Mode dialog) on a child frame, `GameFontHighlightLarge` title, `UIPanelButtonTemplate`, `UIPanelCloseButton`, `UICheckButtonTemplate`. "Window style" button switches to the classic gold `UI-DialogBox-*` border with title plaque. Each piece falls back to plain textures when its template is missing.
- Evidence: template names come from the plugin's Forever source map (pin 9dc84f0, reviewed 2026-11-08). Not run in a client; template availability in addon context, asset pixels and sizing are unverified. Sliders and the scroll bar are addon-drawn with stock textures (no native MinimalSlider/ScrollBox).
- Not done: controller/gamepad navigation of the window, localization catalog, Settings-menu registration.

## Settings window: native Forever look (0.8.1)

- Composition taken from the plugin's Forever native-art notes (source pin `9dc84f0d`, 1.60.1.70862, reviewed 2026-11-08): `DialogBorderTranslucentTemplate` shell as used by Forever's Edit Mode dialog, `GameFontHighlightLarge` title, `UIPanelCloseButton`, `UIPanelButtonTemplate`.
- Controls switched to native templates: `UICheckButtonTemplate`, `UISliderTemplate`, `SearchBoxTemplate`, `UIPanelScrollFrameTemplate`. Inherited scripts are hooked (`HookScript`), never replaced. Each is created through `pcall`; a missing template falls back to a plain composition.
- Not verified: that each template loads for addons on Forever, the pixels it renders, or controller focus/navigation. Needs a Witchcraft in-game check: open/close/reopen, resize, UI scale, hover/pressed/disabled/checked states, search, scrolling.
- Still open: localization catalog, built-in Settings-menu registration, controller support (focus order, back/close, scroll with a gamepad).

## Merge with AllObjectives RXP (2.0.0)

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| MRG-1 | AllObjectives RXP and AllTracker RXP ship as one addon (`AllTrackerRXP`), one install, Forever 16001 | done: one TOC, `Dependencies: RXPGuides`, AO's `AllowLoadGameType: camelot` and `LoadSavedVariablesFirst: 1` kept |
| MRG-2 | The two halves cannot overwrite each other's state | each half gets a private namespace (`root.objectives`, `root.tracker`); before, both wrote `ns.db`/`ns.say` |
| MRG-3 | Load order unchanged: guide code first, tracker after (tracker hooks run after the guide addon's) | TOC lists `Objectives/` before `Tracker/` |
| MRG-4 | A still-enabled separate AllObjectivesRXP does not draw the guide twice | `OptionalDeps` loads it first; `Bootstrap.lua` turns the built-in copy off and the tracker half uses the separate one; one chat notice |
| MRG-5 | Guide settings kept | copied once from `AllObjectivesRXPDB` into `AllTrackerRXPObjectivesDB` when both are loaded together; otherwise defaults |
| MRG-6 | Textures resolve from the merged folder | all paths built from the addon folder name |

Checks run: `texluac -p` on every file; stub-API load of the whole TOC in order, with and without the separate addon
(namespaces distinct, settings copied, no duplicate slash command). Not run in the client: Witchcraft in-game check of
guide + scrolling together, `/qt debug` line "AllObjectives RXP: built-in copy". No UI was changed, so the mock-up and
controller items above are unchanged.

## 2.1.0: rename, settings tabs, Auctionator, back a step

Choices: mock-up first (accepted: style B, design canvas "AllTracker RXP settings tabs mock-up"); testing route:
Witchcraft in-game (recorded earlier; no Witchcraft tools in this session, the user runs the in-game steps).
Auctionator source read: release 345 (2026-11-10), `Source/API/v1/GetAuctionPrice.lua`, loaded for every game type
including camelot through `Source/Manifest.xml`.

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R21-1 | Addon and branding renamed "RXP ForeverTracker" (folder, TOC, window title, chat prefix, minimap tooltip, frames) | done; old settings copied when the old addon is loaded in the same session (`Bootstrap.lua`); stub test: copied, addon stands down with a chat notice |
| R21-2 | /qt window: side icon tabs (style B), Quest Tracker = quest icon, AllObjectives RXP = Hearthstone icon | done: composed tabs (no verified Forever side-tab template), `Interface\GossipFrame\AvailableQuestIcon`, Hearthstone item 6948 icon (file 134414 fallback); stub test builds both tabs and switches; not run in client |
| R21-3 | AllObjectives RXP tab holds every /ao command and option | toggle, 0-8, quests, arrow, satellites, badge, lock, status (live box + print), welcome, reset; same state/calls as Slash.lua (`Objectives/Settings.lua`) |
| R21-4 | Quest Tracker hint: "/qt off then /reload restores Blizzard's tracker." | done |
| R21-5 | Guide hint: "Same as /ao in chat: toggle, 0-8, arrow, satellites, badge, quests, status." | done |
| R21-6 | Auction house value (Auctionator) in quest tooltips | reward and choice items show "(AH x)" after the vendor value; option under "Tooltips on quests"; link price first, item ID fallback, errors contained; not run in client |
| R21-7 | Back arrow left of the first skip-step box: go back one step | RXP-styled box with "<", `RXP.SetStep(GetGuideProgress() - 1)`, dimmed at step 1, tooltip; that line's use circles move left to make room; stub test: SetStep(4) from step 5, no call at step 1; verified against the user-supplied RestedXP source (GuideWindow.lua `addon.SetStep(n, n2, loopback)`, RXPGuides.lua `addon.GetGuideProgress`): the target skips sticky and above-level steps, which SetStep would forward past |

Controller: every new control is a native Button/CheckButton/Slider reachable by Forever's gamepad cursor. Not done:
shoulder buttons to switch tabs and a Back binding to close (Forever's SmartNavigation entry points and
`EnableGamePadButton`, declared protected, are unverified for addons), focus highlight on the back box. Not run with a
controller.
In-game checks needed: window on both tabs (icons, gold edge, tooltips, resize, text size), every guide option against
`/ao status`, AH value with and without Auctionator, back box position with and without use circles on the first line,
first-login migration message.
Localization: English only (unchanged).

## 2.2.0: change guide from a right-click

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R22-1 | Right-click on the guide in the tracker changes the selected guide; never an empty list or the importer | `Objectives/features/GuideMenu.lua`: RestedXP's own guide part of `RXPFrame:GenerateMenuTable` (as `ShowGuideSelectionMenu`), or, when it holds no guide (IsGuideActive filtering, hidden "*" groups), every guide `LoadGuide` accepts; loads with RestedXP's own click logic (`guide.OnClick` or `LoadGuide`); source: user-supplied RXPGuides (GuideWindow.lua, GuideLoader.lua, UI/V2/Core.lua). Stub test: both cases, farm/internal excluded, no import entry. Not run in client |
| R22-2 | Header Browse Guides button and welcome screen use the same menu | done; the small indicator keeps "Click: browse guides. Right-click: settings." |

## 2.2.1: no AH values without Auctionator

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R221-1 | Without Auctionator, quest tooltips show no AH value and nothing calls into it | `Tracker/Extras.lua` auctionatorAPI(): needs `C_AddOns.IsAddOnLoaded("Auctionator")` and its v1 price functions; the option is not listed in the window without it. Stub test: absent -> no lookups, no option, window builds; present -> link price x count, ID fallback. Not run in client |

## 2.2.2: tracker off screen

User report (/qt debug, 2.2.1): window top -884 with the screen 0..1052, fitCap=100, change log "window.top 815.5 > -884.2"
in frame 2, no saved position. Cause: Blizzard anchors the tracker to a frame whose position depends on the tracker's
height; the tracker is EXTRA (3000) px taller here, which moved that frame, and the window with it, by about half of that.

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R222-1 | The tracker window stays on screen with no saved position | `capture()` turns an anchor to anything but UIParent into a fixed screen position read at Blizzard's own height, and ignores it once the tracker is taller; simulation (fake container that drops by half the tracker height, real Core.lua): previous code top -400, fixed top 812 |
| R222-2 | A window that still ends up off screen (old saved spot, other resolution) comes back | layoutGhost safety net: top right below the minimap, saved spot cleared, one chat line; simulation with an off-screen saved spot: top 812 |
| R222-3 | /qt debug shows Blizzard's anchor | "Blizzard anchor: <point> to <frame> ..." line |

Trade-off: while Blizzard anchors the tracker to such a frame, an Edit Mode move of the tracker is not followed after
login (the window keeps the spot read at login); /qt unlock and drag, or /reload after Edit Mode.

## 2.2.3: no message spam after /reload

User report (2.2.2): the "moved back to the top right" line repeated for ~10 s after /reload, then stopped.
Cause: the off-screen check ran inside every layout pass, while positions during and right after the loading screen
are not final.

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R223-1 | No repeated off-screen messages; no reset caused by load-time positions | check starts 5 s after setup, runs on a 1.5 s timer, needs two off-screen readings in a row, prints at most once per session; simulation over 20 s: load-time glitch (off screen for 3 s) -> 0 messages, on screen; saved spot below the screen -> 1 message, on screen |

## 2.2.4: guide tab wording

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R224-1 | No command lines under the options of the guide tab | grey sub-lines removed (incl. the Ctrl+Right-click hint under "Lock the arrow"), "(/ao 0-8)" dropped from the slider label; the footer hint is unchanged |
| R224-2 | Guide tab named "RestedXP Tracker" | tab tooltip and the section shown when the guide half is inactive |

## 2.2.5: guide menu beside the tracker

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R225-1 | The right-click guide menu does not cover the steps | the menu opens beside the right-clicked guide section, on the side with more room (left of the tracker when it is on the right half of the screen), through the dropdown frame's point/relativePoint/relativeTo fields read by LibUIDropDownMenu/UIDropDownMenu ToggleDropDownMenu (RXPGuides libs/mainline); own dropdown frame, RestedXP's menus unchanged; while it is open, guide submenus open left of their parent too (post-hook on ToggleDropDownMenu, Blizzard's and LibUIDropDownMenu-4.0's). Welcome screen "Browse Guides" stays at the cursor. Stub test: right/left placement, cursor case, submenu re-anchored left. Not run in client |

## 2.2.6

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R226-1 | Login message points to /qt or /qtrxp instead of /aorxp; /qtrxp opens the settings | done (`/ao`, `/aorxp` still work) |
| R226-2 | "Settings window" section first on the Quest Tracker tab | done |
| R226-3 | No duplicated xp/gold on quest titles when hovering other quests | user screenshot: "390xp" repeated ~22x. Blizzard re-sets a title with its decorated text; captured titles are now cleaned of our suffix ("  |c...") and marker indent, and our own text set again is ignored; string test incl. the 22x case, xp orb, coins, marker. Not run in client |

## 2.2.7: duplicate xp, second fix

User video (2.2.6): hovering quests in the world map's quest list still added one "390xp" per hover to the tracked
quest's title. The 2.2.6 cleanup cut at the first "  |c", which that path's text did not match.

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R227-1 | A title never shows its rewards more than once | baseTitle removes every form render() appends (xp, xp orb, gold letters/coins, rep; any spacing; coloured or with colour codes removed) until nothing changes, and render() cleans the stored title before every decoration, so output is always title + one suffix; string test: 22x, single/no space, colour-wrapped, codes removed, xp+gold repeated, orb+coins, marker indent, a title with a number kept. Not run in client |

## 2.3.0: RestedXP Tracker and Quest Tracker scales

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R230-1 | Separate scale sliders for the RestedXP Tracker (guide) and the Quest Tracker | "Size and layering", under General scale, 50-150 %, saved as guideScale/questScale (default 100 %) |
| R230-2 | No conflict between them or with the general scale | both multiply the general scale (which scales the whole tracker frame): quest modules = questScale as children of the tracker; the guide module = tracker scale x guideScale (Tracker.lua place(), which previously forced it back to the tracker scale on every layout). Each module's width is divided by its own factor, so on screen it is exactly as wide as the window; scrolling already converts with each module's effective scale. The old login step that reset these two scales to 1 is removed. Simulation: general 0.8 x quest 1.25 -> module 208 px on screen = tracker 208 px; guide 0.8 x 0.9 with width 260/0.9 -> 208 px |
| R230-3 | Safe in combat | module scales are applied out of combat only and again when combat ends; the guide width only when the module is not protected |
Not run in client: visual check at several combinations, scrolling to the end of a scaled list, pinned guide height at guide scales above 100 %.

## 2.3.1: divider under the last step

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R231-1 | A divider line stays between the last shown step and the "Quests" header | gold line (UI-World-Quest-golden-line, colour fallback) in a 12 px gap, anchored to the window, so it does not scroll; shown while the guide is fixed on top |
| R231-2 | Scrolling quests never cover the last step | the clip edge is measured from the lowest shown point of the guide's rows, lines and use circles (not the module frame, which the last step overhangs), minus the gap; the first scrolling section is pushed down by the same amount at every scroll position (hook, refresh, setOffset), so scroll range and scrollbar stay consistent. Simulation: frame bottom 662, last step 657, divider 653-649, clip edge 645 |
Not covered: while a Blizzard section (e.g. a scenario) sits above the guide, the guide is not fixed and scrolls with the quests, as before; no divider then.

## 2.4.0: all quests, beyond the game's watch limit

User report: 31 quests in the log with "Track all quests", only 20 reachable by scrolling; wants all of them (up to 40).
Cause: the game caps watched quests (Constants.QuestWatchConsts.MAX_QUEST_WATCHES; 20 on Forever by this report) and
Blizzard's tracker draws only watched quests. No addon can watch more.

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R240-1 | Every quest in the log is listed with "Track all quests" | `Tracker/MoreQuests.lua`: a "More quests (the game tracks N)" section under Blizzard's quests lists the unwatched ones (title with level in difficulty colour, objectives, "Ready for turn-in", zone headers when sorting by zone), anchored below the lowest Blizzard section so it scrolls with the list; Core's scroll range includes it; quest scale and width follow; click opens the quest log, Shift-click tracks when there is room. Hidden quests, tasks and the zone filter's hidden quests are left out. Option "Also list quests beyond the game's tracking limit" (on). Stub test: 31 in log, 20 watched -> 11 listed, bottom in the scroll range |
Not in that section: the xp/gold after titles and the quest tooltips (those hook Blizzard's quest blocks). Not run in client.

## 2.4.1: More quests placed after the last quest

User video (2.4.0): "More quests (the game tracks 25)" was drawn over the middle of Blizzard's list. Blizzard's quest
section frame ends above its last quests; the section, and the scroll range, used that frame edge.

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R241-1 | "More quests" is readable and part of the scrolled list | anchored to the section's top, offset down to the lowest shown quest entry (blocks/lines) + 8 px, re-measured every layout pass; stub test: section top 800, last quest 150 -> offset -658 |
| R241-2 | Scrolling reaches the last quest | Core's scroll range uses the lowest shown entry of each section (moduleContentBottom) instead of the section frame's edge; this also explains the earlier "only 20 of 31": the watch limit on Forever is 25 (video), the rest was cut off by the scroll range |

## 2.5.0

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R250-1 | Quest tooltips on the "More quests" section too | the tooltip is built from a quest ID (api.showQuestTooltip: overview, objectives, rewards with vendor/AH value, party progress) and used by both Blizzard's quest blocks and More quests, which adds its "not tracked" lines at the end |
| R250-2 | Tooltip sub-option: coin icons instead of g, s, c | "Coin icons instead of g, s, c" under "Tooltips on quests" (db.tooltipCoins, off); applies to the Gold line and vendor/AH values; the titles keep their own "Show coins instead" |
| R250-3 | Sorting by zone puts the closest zone first | ZoneSort: header names matched to map IDs from the map tree; world centre per zone (dungeons: parent zone); player's world position; order = own zone, same continent by distance, other continents, unknown; re-sorts on ZONE_CHANGED_NEW_AREA; More quests uses the same order. Fake-map test: Tanaris, Zul'Farrak, Desolace, Badlands, Riverglades. /qt debug shows your zone and continent. Not run in client |

## 2.5.1

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R251-1 | Shift+right-click on the RXP tracker opens the /qt window | opens on the RestedXP Tracker tab; again closes it; plain right-click still opens the guide menu. Not run in client |

## 2.5.2: Reset position loop

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R252-1 | "Reset position" puts the window back once and it stays | reset (and Reset to defaults) now saves a fixed position: the tracker's top left as read at login before it is changed (when on screen), else the default spot below the minimap; it no longer switches to following Blizzard's anchor live, the path that looped (user report). Simulation: saved spot, then Reset, 20 s: window top constant, no off-screen messages. Not run in client |

## 2.5.3: default position in the middle of the screen

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R253-1 | First use places the tracker in the middle of the screen | no saved position at login -> saved as CENTER of the screen; Reset position, Reset to defaults and the off-screen safety net use the same spot; a dragged position is kept. Simulation (1052 px screen, 500 px window): top 776 on first use, after Reset (stable 20 s) and after an off-screen spot |

## 2.6.0

Implemented directly from the user's itemised list (no mock-up round: each item named its place and behaviour).

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R260-1 | "More quests" heading removed; the list blends into the quest tracker | Blizzard's fonts, header/dash/text offsets, colours (OBJECTIVE_TRACKER_COLOR) and spacing (fromBlockOffsetY, lineSpacing) sampled from a shown quest block; ZoneSort's zone label style and room; continues from the last tracked zone; stub test |
| R260-2 | xp/gold after More quests titles | shared api.rewardSuffix (Extras.lua), same settings and order as tracked titles |
| R260-3 | Tooltip sub-option: experience orb icon, no space before it | db.tooltipXpOrb; orb texture with no offset right after the number |
| R260-4 | No space behind coin icons in tooltips | tooltip coins joined without spaces |
| R260-5 | "Step X of Y" beside the guide name, right | on the guide title's line, left of the collapse button; the old centred counter removed |
| R260-6 | Quest log count left of the Quests collapse button, coloured | n/max (GetNumQuestLogEntries quests, GetMaxNumQuestsCanAccept or 40); green <=26, yellow 27-36, orange 37-39, red 40 (scaled to max) |
| R260-7 | Scrollbar colour picker under "Show scrollbar" | db.scrollbarColor applied to the thumb |
| R260-8 | "Quest list: only this guide's turn-ins" removed entirely | settings window, footer hint, /ao quests and its help line removed; switched off at login if it was on |
| R260-9 | Zone sort dropdown: alphabetical or closest | "Sort zones (with zone headers)" under the zone-header modes; db.zoneOrder; More quests follows |
| R260-10 | Prompt 8 s after loading when a custom quest tracker is detected | Conflicts.lua: Kaliel's Tracker, BetterQuestList, SorhaQuestLog, QuestGuru_Tracker, Questie (tracker on); disable this addon / the other (reload) / keep both (remembered); Escape does nothing; stub test |
| R260-11 | "Show minimap button" under "Settings window" | moved |
| R260-12 | Font dropdown under "Settings window" for quest tracker, RestedXP Tracker and GUI | Fonts.lua: game default, Friz Quadrata, Arial Narrow, Morpheus, Skurri, LibSharedMedia fonts; Blizzard tracker font objects (size/outline kept, restored for default), guide via ns.textStyle, zone headers, settings window; stub test |
| R260-13 | Y-axis padding slider for the Quests header under the last step | 0-40 px added below the divider; scroll clip and quest list follow |
| R260-14 | Guide tab icon: classic RestedXP logo | RXPGuides\Textures\rxp_logo-64 |
Controller: the new dropdown is a native button with a list of buttons, reachable by Forever's gamepad cursor; not run
with a controller. Nothing above run in the client yet.

## 2.6.1

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R261-1 | No Lua error from the quest count at login | user error: MoreQuests.lua:387 SetFont size nil; `(a and b:GetFont())` kept only the font file. The three values are now read without parentheses, with the game font as fallback; test with another addon's NotoSans font on the header: no error, colours green/yellow/orange/red at 26/27-36/37-39/40 |

## 2.6.2

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R262-1 | The font dropdown changes the quest tracker's quests too | user report: only the Quests header, zone headers and guide changed (Forever's quest titles/objectives do not use the ObjectiveTracker font objects). The chosen font is now set on the tracker's own text (section headers, titles, objective lines, dashes) after every tracker update, originals remembered for "Game default", relayout at most once a second; stub test: Arial applied, re-applied after Blizzard resets a title, default restores Friz with size/outline kept |

## 2.6.3

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R263-1 | "Quests" header Y-axis padding goes down to -50 px | slider -50 to +40; negative values pull the quest list up (the push-down may now be negative); the divider hides once there is no room for it. Simulation (last step bottom 657): +20 -> quests 625, divider 653; 0 -> 645; -30 -> 675, divider hidden; -50 -> 695 |

## 2.6.4

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R264-1 | Coins in tooltips: "40(s) 43(c)": no gap after the number, one space after each coin, none after the last | the text had no spaces there; the gaps were the coin images' empty border, now cropped (texcoords 2..14 of 16, both axes); coins joined by one space. Text check: "(vendor 40[Silver] 43[Copper])"; title cleanup still removes coin rewards. Crop amount not checked in client |

## 2.7.0: Questie integration

Source read: Questie 12.7.0 with QuestieDB (user-supplied; Questie_Forever.toc, Interface 16001). Data through the
global LibQuestieDB (QuestieDB/src/api.lua), Quest/Npc/Object/Item .Get(id, field), field names from QuestieDB/Types;
readiness from Questie.API.isReady / RegisterOnReady (Questie/Public).

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R270-1 | Questie data only while Questie is used, behind a checkbox | "Use Questie data (...)" listed only when Questie and LibQuestieDB are loaded; used only when Questie.API.isReady and the option is on (default on) |
| R270-2 | Quest giver and turn-in in tooltips | name (zone x, y) from startedBy/finishedBy NPC or object spawns (zone with most spawns), item starters by name |
| R270-3 | Objective locations in tooltips | creature/object objectives by spawn zones, item objectives by the zones of what drops them (npcDrops/objectDrops), up to 3 zones |
| R270-4 | Quest chain in tooltips | position and length from preQuestSingle/preQuestGroup back and nextQuestInChain forward (cycle-safe, 25 max), previous and next quest names |
| R270-5 | Better closest-zone sort | zone = objectives' zone, the turn-in's zone once complete, else Questie's zoneOrSort (C_Map.GetAreaInfo names); used for sorting, zone headers and More quests; re-sorted when Questie becomes ready or the option changes |
Fake-database test: giver "Marin Noggenfogger (Tanaris 51.6, 26.9)", turn-in Krazek (Stranglethorn Vale), objectives
Zul'Farrak/Tanaris and the item's dropper zone, chain 3 of 4 with previous/next; zone Zul'Farrak in progress,
Stranglethorn Vale once complete; nothing when not ready or off. Not run in client.

## 2.8.0: Questie chains in tooltips

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R280-1 | Tooltip sub-checkbox: follow-up quest / chain from Questie | "Follow-up quest and chain (Questie)" under Tooltips (listed with Questie only, default on): "Follow-up: <next>", "Chain: quest X of N" |
| R280-2 | Whole chain while Ctrl is held | numbered list, current marked, completed greyed (IsQuestFlaggedCompleted), quest levels; the open tooltip is redrawn on MODIFIER_STATE_CHANGED (Ctrl) |
| R280-3 | Checkbox: the chain's final reward (items, gold) | "Chain's final reward and total experience and gold" (default on): final quest's reward items from Questie's Item.questRewards (reverse index built 1500 items per frame, "loading..." meanwhile, tooltip redrawn when ready) and its gold (GetQuestLogRewardMoney) |
| R280-4 | Combined gold and experience for completing the chain | sum from this quest to the end: experience from Questie's QuestXP (level-adjusted), gold from GetQuestLogRewardMoney (0 where the game has no data for a quest yet) |
Fake-database test: follow-up, chain 3 of 4, Ctrl list, final reward item after the index builds, total 7400 xp 1g 65s.
Not run in client.

## 2.8.1

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R281-1 | "Chain total" only while Ctrl is held | shown with the whole chain under Ctrl; the hint says so; the final reward stays visible; fake-database test |

## 2.9.0

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R290-1 | Star in front of raid attunement quests (sub-checkbox of Elite+ icons, Questie data) | Questie.lua: attunement completions by ID as Questie's files name them (7848, 6502, 6602, 7761, 10888, 13430, 10901, 11052) plus Karazhan/Naxxramas/Hyjal by name (Quest.IdsByName after BuildNameIndexAsync, a coroutine resumed once per frame; English names only); a quest counts when it or its chain forward (nextQuestInChain, childQuests, 300 quests max) reaches one; star (UI-RaidTargetingIcon_1) after the Elite+ indent, also on More quests; title cleanup removes it. Test: chain to 7848 yes, unrelated no, name-resolved follow-up yes after the index builds, cleanup |
| R290-2 | Settings window: no words cut off | buttons widen to their label at any text size/font; dropdown label wraps and its button grows; dropdown rows size to their text (checkboxes, sliders, colours, sections already wrapped) |
| R290-3 | Shift+right-click on the RestedXP tracker opens the Quest Tracker tab | openConfigTab("quests"); again closes it |
Not covered: Blackwing Lair's other chain, Naxxramas/Karazhan/Hyjal on non-English clients, raids whose attunement Questie neither labels nor names as above. Not run in client.

## 2.9.1

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R291-1 | "Chain ends with" only while Ctrl is held | the final reward and chain total show with the whole chain under Ctrl; the reward-item index starts building when the chain tooltip first shows, so it is ready for Ctrl; fake-database test |
| R291-2 | Smoother settings-window scrolling | wheel notches move a target (60 px x text size) and the view eases towards it (rate 14/s, about 0.4 s for two notches at 60 fps), notches add up; scrollbar drag and tab switches cancel the glide; native and fallback scroll frames |
The request's cut-off third line was dropped at the user's instruction.

## 2.9.2

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R292-1 | The closest quest/objective is at the very top of the quest tracker | user report: closest-zone sort not working (it compared zone centres only, and the game's own C_QuestLog.SortQuestWatches could undo it). Per-quest distance now: Questie on → nearest spawn of the quest's objectives (creatures, objects, item droppers, kill credit; turn-in once complete) via Questie ZoneDB area→map and C_Map.GetWorldPosFromMapPos; else C_QuestLog.GetDistanceSqToQuest; else GetNextWaypoint; else zone centre. Zones ordered by their closest quest, quests within a zone closest first (30-yard steps so near ties do not flip). Re-checked every 4 s and after the game's SortQuestWatches; out of combat; max 4 re-orders/10 s; detects a client that adds watches at the front. "Alphabetical" keeps A-Z zones, closest first inside. More quests uses the same order. `/qt debug` lists each tracked quest's distance and source. Stub test prox_test.lua (normal and front-insert clients, Blizzard re-sort, movement, tiny moves ignored); in-game: not run |

## 2.9.3

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R293-1 | One "Star on raid attunement quests" checkbox | two copies (attuneStar and attunementStar, each read by a different file) merged into db.attunementStar; an earlier "off" carries over; one star implementation (Extras.lua, Elite+ icon size) |
| R293-2 | "Size and layering" renamed "Advanced sizing" | Config.lua section title |
| R293-3 | No error turning on More quests | user report MoreQuests.lua:334 concatenate nil: a leftover line added the star a second time, and Questie.lua's copy of the star function returned nil for non-attunement quests. Line removed, the star function always returns a string; stub tests (more_test, attune_test) |

## 2.9.4

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R294-1 | "Icon size" scales only the icons on quest titles, never the layout | Elite+ markers (skull, dungeon, raid, PvP) and the attunement star are no longer inline |T/|A text (which grew the line and pushed the title). Each is a texture centred on a fixed 14 px slot in front of the title; the title is indented by the slots' width at 100 %, so text, line height and the quests below stay put at 50-250 %. Same in More quests. Also removed a second star being added to tracked attunement titles. Stub test icon_test.lua: same indent at 50/100/250 %, icon size and centre per slot, icons hidden when none; in-game: not run |

## 3.0.0

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R300-1 | /qt window redesigned as mock-up Option A (after WoW Forever's Options window) | design canvas https://claude.ai/artifact/LHyRmFEoRHNAvPFcviwaDW. Title bar with gold name and Forever's red close button; left category list with gold group headers (Quest Tracker with the quest icon, RestedXP Tracker with the RestedXP logo, Settings window) and gold page names, open page highlighted; search box above a dark page panel; page title with a red "Defaults" button (resets the page's group: quest settings or guide settings); label-left / control-right rows; bottom bar with version, hint and red "Close"; resizable 720x480 to 1400x1100, default 880x660 (older smaller saved sizes ignored). Pages: Quest list, Zone headers, Quest titles, Tooltips / Guide in the tracker, Waypoint arrow, Guide / Text and font, Advanced sizing, Minimap button (the user's sidebar edit on the canvas). Search lists matches from every page under the page's name |
| R300-2 | Option B's on/off switches | every checkbox is a gold/dark pill switch with a knob; clicking the label toggles too; option sounds |
| R300-3 | Option B's colour swatches plus a custom colour | five presets (green, gold, blue, purple, white) and a custom button opening the game's colour picker; a ring marks the current colour, a non-preset colour shows in the custom button; scrollbar, zone header and experience colours |
| R300-4 | "Only quests in my zone" is a choice of "Track" | Track picker: Game default, All quests, All quests with zone headers, Only quests in my zone, Manually tracked, Manually tracked with zone headers (< > arrows step, the value opens the list). Stub test track_pick_test.lua: every choice sets and reads back; leaving "my zone" clears the filter |
| R300-5 | Pickers and sliders from Option A | < value > pickers with a list; sliders with a thin track, diamond thumb, step arrows, typed value, mouse wheel steps |
| Checks | smoke2 (all modes) builds the window and opens /qt guide and /qt quests; in-game visual comparison with the mock-up and controller navigation: not run (needs the Forever client) |

## 3.0.1

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R301-1 | RXPGuides is no longer a required dependency | TOC: Dependencies line and "Group: RXPGuides" removed; RXPGuides moved to OptionalDeps (still loads first when installed). Without it the guide half stays off (existing rxpAvailable check, every Objectives file returns without ns.rxp) and the RestedXP Tracker page says RestedXP Guides is not available; smoke2 loads and builds the window with no RXPGuides |
| R301-2 | Auctionator prices removed from tooltips | Extras.lua price lookup, the "(AH ...)" text, the setting, its default and the Auctionator optional dependency removed; the saved ahValue key is cleared on login. Supersedes R-Auctionator items from 2.x |
| R301-3 | "(guide: /ao)" removed from the addon list description | TOC Notes now ends "Settings: /qt" and no longer mentions Auctionator |

## 3.0.2

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R302-1 | Cogwheel icon beside the Settings Window header; "Window" capitalized | group header icon Interface\Buttons\UI-OptionsButton (the game's gear), same slot as the quest and RestedXP icons; in-game look: not run |

## 3.0.3

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R303-1 | "RestedXP Tracker" renamed "RXP Tracker" in the settings window | category header, "RXP Tracker scale", the font note |

## 3.0.4

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R304-1 | No scrollbar in /qt on a page with nothing to scroll | layout hides the bar when the range is 0; the template's own re-show is undone (scrollBarHideable + OnShow check) |
| R304-2 | The quest tooltip does not resize when Ctrl shows the chain | on Ctrl the tooltip is redrawn in place (no SetOwner: no hide/re-place) and keeps at least its current width (SetMinimumWidth); only the lines change |
| R304-3 | No transparent black outline around /qt | the outer shadow texture removed |
| R304-4 | Party members' progress instead of "on quest" | counts from this addon's party messages, else from Questie's party sync (QuestieComms.remoteQuestLogs, "Name" or "Name-Realm"): "7/12", "done (12/12)"; "on quest (no progress shared)" only when neither shares counts. Stub test party_test.lua |
| R304-5 | Transparency on every colour picker | every colour row has an Opacity slider (5-100 %) under the swatches; picking another swatch or a custom colour keeps the opacity; saved as the colour's 4th value. Scrollbar (default 85 %), zone headers (text alpha), experience (alpha byte of the |c code: the game may ignore text colour alpha, not verified in-game), background |
| R304-6 | Settings Window > Background | new page: Show a background behind the trackers, Background colour (with opacity, default black 40 %), Space around the trackers (0-30 px). One texture behind the RXP Tracker and quest list (below their frame level), from the window top to the last quest shown or the window bottom |
| R304-7 | Questie integration future-proof | no quest/NPC/zone lists of our own for tooltip data; database = LibQuestieDB or, without it, Questie's QuestieDB module (Query*Single, ItemPointers); zone names from the game or Questie's TrackerUtils; ready = Questie.API.isReady or (no such API) data answering; per-quest caches cleared when Questie reports ready. Stub test questie_test.lua gives identical output through LibQuestieDB and through the QuestieDB module. The attunement star still uses known final quests plus names containing "Attunement" (Questie has no attunement tag) |
| Note | "More Quests" report withdrawn by the user; the 3.0.4 attempt at it was reverted | ZoneFilter/Track/MoreQuests as in 3.0.3 |

## 3.0.5 (performance pass, separate zip)

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R305-1 | Less CPU | /qt debug's layout change log no longer runs every frame (it built a table and formatted strings each frame); it records for 60 s after /qt debug. The content scan (every block, three times per layout: scroll range, scrollbar, background) runs once per frame. Closest-quest re-sort checks only after 20+ yards of movement (or every 30 s). "Track all" stops at once when the watch list is full (most quest updates). Space widths for title icons measured once per font |
| R305-2 | Less memory | the attunement check no longer builds Questie's whole-database quest name index; attunement names are compared while walking a quest's chain. Duplicate attunement code (two implementations, one overriding the other) merged into one |
| R305-3 | Leftover bloat removed | unused api.zoneDistance, api.questDistance, api.attunementStar (text form), api.resetIcons; README rewritten (no Auctionator, no "requires RestedXP", current window layout); REQUIREMENTS.md kept in the project but left out of the distributed zip |
| Checks | all stub tests pass on the optimized copy (smoke2 in three modes, 18 feature tests, questie_test through LibQuestieDB and the QuestieDB module); no new globals. In-game CPU/memory measurements: not run (needs the Forever client: /run UpdateAddOnCPUUsage() with scriptProfile, or the addon memory list) |

## 3.0.6

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R306-1 | Quest tooltip does not grow on each Ctrl press/release | bug in 3.0.4: each redraw set the minimum width to the frame's width, and the frame adds its padding on top, so it grew every time. Now both forms (Ctrl held and not) are measured when the tooltip opens; every redraw sets that one width (content minimum corrected once by the measured frame width). Width lock cleared when the tooltip hides, so other tooltips are unaffected. Stub tests tipwidth_test (padding 20 and 28): same width on open and over three Ctrl down/up cycles; in-game: not run |

## 3.0.7

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R307-1 | Background leaves the usable quest items out and starts just left of the zone titles | left edge = leftmost shown zone header minus "Space around", never further left than the window's left edge (the item buttons sit left of it); without zone headers the window's left edge. Redrawn after the headers are placed. In-game: not run |

## 3.0.8 (second optimization pass)

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R308-1 | More quests list: no redraw when nothing shown changed | the section is first described as data (titles, rewards, objectives, fonts, offsets, width) and compared with the last drawing; quest log updates that change nothing there (most of them) leave every row alone. Settings and other modules force a redraw (api.rebuildMoreQuests); zone header style changes now redraw it too. more_test: 0 SetText calls on an unchanged update |
| R308-2 | Quest titles: no SetText when the decorated title is unchanged | Extras render compares with the current text, so a tracker update that changes nothing does not make the game measure the titles again |
| R308-3 | Party progress sent only when it changed | was sent every few seconds on quest log updates while grouped; now only when the encoded progress differs, plus a full send when the party changes or after a loading screen |
| R308-4 | Font re-apply once per frame | Fonts.lua queued a timer on every tracker update (several per frame); now one per frame, and none with the game's own font |
| Checks | all 19 stub tests and smoke2 (3 modes) pass; no new globals; in-game CPU/memory: not run |

## 3.0.9

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R309-1 | "Space around the trackers" extends the background on every side, also left and down | left edge = 2 px before the zone headers (or the window's edge) minus the space, no longer held at the window's edge; bottom = end of the list (or the window's bottom) minus the space; top and right plus the space. Stub test bg_test.lua (0, 6, 20 px) |

## 3.0.10

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R3010-1 | Changelog covering every version, kept up to date | CHANGELOG.md (shipped in the zip), built from this record; every new version adds its entry before packaging |

## 3.1.0: Forever Style theme

Reference: user screenshot (guide "46-47 Feralas/Azshara", Step 73-76 under "Upcoming Steps"), taken as the accepted
design; implemented directly. Testing route: Witchcraft in-game (user).

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R310-1 | Theme dropdown under Guide in /qt: "RXP Style" (original, default) and "Forever Style" | Config.lua Guide page "Theme" picker; saved as RXPForeverTrackerGuideDB.theme; reset with the guide defaults |
| R310-2 | Forever Style header blends with the game's tracker | the guide module's own Blizzard header (Text, background, collapse button) shows the guide name; RXP logo, class badge, subtitle and "Step X of Y" hidden; buttons ! (browse guides), ? (left /qt Guide page, right RestedXP settings), < back a step, > next step (spellbook page arrows, disabled at the ends); the container header's cog/logo buttons hidden |
| R310-3 | Steps drawn like quests | "Step N" (plus " - title" when RestedXP gives one) as the block header in the header colour; no number lane; upcoming steps at full size and normal colour; first line without dash, later lines with the game's dash; no skip boxes or back box |
| R310-4 | "Upcoming Steps" section header | a copy of the module header's textures, font and collapse button art under the last current step; collapse folds the upcoming steps (db.upcomingCollapsed), expand art used when the client has an "expand" atlas |
| R310-5 | Info icon on upcoming steps | FriendsFrame InformationIcon after the heading; tooltip; click = SetStep(n) |
| Checks | forever_test.lua (both themes, folded header, i click, < > limits); all earlier stub tests and smoke2 pass; no new globals. In-game: not run (header art copy, button art sizes, folded height, scroll range, Fonts.lua on the new header) |
| Controller | new buttons are native Buttons reachable by Forever's gamepad cursor; not run with a controller |

## 3.1.1

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R311-1 | No Lua error when Forever Style is turned on | user report: 636x "CreateTexture(): Couldn't find inherited node "0"" (Rows.lua:293): GetDrawLayer's sublevel was passed as CreateTexture's template argument. Now CreateTexture(nil, layer, nil, sublevel). The header is built once in a pcall; a failure is reported once and the divider line is used. forever_test.lua stub now rejects a template argument as the client does, and checks one error over 5 layouts |

## 3.1.2

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R312-1 | "Upcoming Steps" header above the first upcoming step's heading | user report: overlap. The gap was the first line's spacing inside the upcoming block (below its "Step N" header). Now the last current step's height grows by the header and the header is anchored under its last line; the upcoming block follows. Folded: same growth, no bottomSpacing change. forever_test: row height 20 -> 53, no gap in the upcoming block |
| R312-2 | The i opens the step's quest in the quest log, else sets a waypoint | step = guide.steps[n]; quest = element.questId of complete/turnin/accept elements that is in the log (that order); open with QuestMapFrame_OpenToQuestDetails (classic QuestLog_SetSelection fallback); else first element with zone (uiMapID) and x/y (0-100) or zx/zy -> C_Map.SetUserWaypoint + C_SuperTrack.SetSuperTrackedUserWaypoint, chat line with zone and coordinates; map that cannot be pinned -> coordinates in chat. Shift-click: go to the step. Tooltip says what a click does. Fields from RXPGuides functions.lua (goto/waypoint parsing, its own SetUserWaypoint use). forever_test covers all three; in-game: not run |

## 3.2.0

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R320-1 | Forever Style header shows the guide's sub-selected name, not its group | RestedXP's snapshot: title = guide.subgroup ("Dungeon Guide"), subtitle = guide name when grouped (UI/V2/Core.lua BuildGuideStepsSnapshot); header uses subtitle when set |
| R320-2 | Step action buttons movable only while Ctrl is held: Ctrl+left-drag moves, Ctrl+right-drag resizes (user's follow-up message) | Action.lua: one saved offset (db.circleOffset) and size factor (db.circleScale, 0.5-3, drag up = larger) applied to every step button, so they still follow the steps when scrolling; "ctrl-type*" = "noop" so a Ctrl-click runs no secure action; Ctrl skips the destroy/abandon confirm; out of combat only (secure buttons); "Reset step buttons" in /qt Guide in the tracker. Arrow buttons unchanged. In-game: not run |
| R320-3 | Ctrl+right-click on the RXP Tracker opens a window in the /qt style listing quests that cannot be done for missing prerequisites, with steps to do those | Tracker/Prereqs.lua with Config.lua api.themeKit (same colours, edge, title bar, panel, red buttons; movable, resizable, Esc). Quests = the guide's accept steps from the current step on, not done and not in the log; blocked when a direct prerequisite (Questie preQuestSingle: one of; preQuestGroup: all) is not done and no guide step between now and that step accepts or turns it in. Plan per quest (Questie.lua api.prereqPlan): prerequisites of prerequisites first (depth 12, 30 quests), each with Accept (giver NPC/object/item, zone and coordinates, level needed), objectives (Do: label: zones), Turn in; "in your quest log", "the guide does it at step N", "or one of N other quests" notes; click a pinned step for a waypoint. Without Questie: a message. prereq_test.lua; in-game: not run |

## 3.2.1

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R321-1 | The prerequisites window is called "Prerequisite Journal" | window title, /qt note, comments, changelog |
| R321-2 | A journal icon left of the guide title opens it | Header.lua: INV_Misc_Book_09 button (16 px, highlight, tooltip); RXP Style after the logo with the guide name moved right by the icon; Forever Style at the header text's template position with the name after it; click = api.togglePrereqs. header_test.lua (both styles, subtitle/title choice, click). In-game: not run |

## 3.2.2

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R322-1 | Journal steps say the action instead of "Do:" | Questie.lua objectiveSteps from Questie objectives: creatures/kill credit -> Kill (zones), objects -> Use (place), items -> Buy from vendor when Questie lists vendors and no drops (vendor place, waypoint), else Collect (drop zones), reputation -> Earn reputation (faction name). prereq_test: kill, collect, buy, accept, turn-in kinds and texts |
| R322-2 | Icon instead of "-" per step | Prereqs.lua STEP_ICONS: accept GossipFrame AvailableQuestIcon (!), turn in ActiveQuestIcon (?), kill CURSOR Attack (sword), buy INV_Misc_Bag_08 (bag), collect CURSOR Pickup, use CURSOR Interact, reputation INV_Misc_Note_02; text indented by the icon |
| R322-3 | No journal scrollbar when nothing scrolls | scrollBarHideable + OnShow check (as /qt), visibility set after each render and a frame later |
| R322-4 | "Upcoming Steps" not over the guide name | cause: since 3.2.1 the guide header's text is anchored to the journal book; the copy took that anchor. Copies now anchor only to their own frame; the text uses the template's original position (ns.headerTextPoint) |
| R322-5 | Journal button in Forever's art | Forever source (Gethe/wow-ui-source forever 4cd0ab75, 1.60.1.70888): Blizzard_MicroMenu Mainline LoadMicroButtonTextures(self, "Questlog") -> UI-HUD-MicroMenu-Questlog-Up/Down/Disabled/Mouseover; used at the atlas's proportions (22 px high), book icon fallback without the atlas. header_test. In-game look: not run |

## 3.2.3

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R323-1 | Back-one-step box only in RXP Style | user screenshot: the box shown in Forever Style. Forever never placed it but also never hid one placed before the switch (hide ran only when RXP Style left it unplaced); now hidden on every Forever layout. forever_test checks the hide |

## 3.2.4

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R324-1 | The journal button looks like a journal | user report: 3.2.2's Questlog atlas shows a "!" scroll. Now UI-HUD-MicroMenu-AdventureGuide-* (EJMicroButtonMixin, an open book; EJMicroButton is in Forever's micro menu per Camelot MicroMenuContainerOverrides, source 1.60.1.70888). header_test. In-game look: not run |

## 3.2.5

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R325-1 | Journal: total experience and gold missed if skipped, next to the quest the guide wants, in the title style | total over that quest and every prerequisite in its plan: experience from Questie's QuestXP (level-adjusted), gold from GetQuestLogRewardMoney (as Questie's own QuestXP.GetQuestRewardMoney; 0 where the game has no data). Extras.lua api.formatRewardTotals uses the title settings: db.xpOrb, db.xpColor (with opacity), db.goldCoins. rewardtotal_test.lua (text and icon forms, totals). In-game: not run |

## 3.2.6

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R326-1 | Visible height and Extra width under Scroll speed on Quest list | moved from the sizing page with their note; same settings and calls |
| R326-2 | "Advanced sizing" renamed "Advanced" | page title, README |
| R326-3 | Journal uses the /qt text size and font | Prereqs.lua styleText: each line, title, subtitle, hint and button at its font object's size x configTextSize in api.fontPath(); icons scale too; Config applyFonts calls api.refreshPrereqsFonts. journal_render_test.lua (stub frames: opens, Arial at 150 % = 18, back to 12). That test found build calling applyStaticFonts before its definition (would have errored on open); fixed with a forward declaration |
| R326-4 | Font dropdown fits the screen | Config buildChoice popup: rows in a scroll child; height max(12 rows, 60 % of the screen); mouse wheel, thumb on a track; opens on the current choice; above the box when there is more room. In-game: not run |

## 3.3.0

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R330-1 | Type a font in the dropdown, with auto-fill | Config buildChoice: lists with a font preview or 8+ choices get a type box (focused on open); typing filters (contains), the first choice starting with the typed letters is filled in its own spelling with the rest highlighted; no refill while deleting; Enter picks it (else the first match), Escape closes. dropdown_test.lua drives the real window: "ar" -> "Arial Narrow", one row, Enter picks it |
| R330-2 | Opacity sliders below the swatches | swatches anchored to the row top; Opacity row (size + 10 px x text size) below them |
| R330-3 | General opacity in Advanced for the tracker and its parts, not the GUIs | db.trackerAlpha 10-100 %: viewport (quests and guide inside it), header strip, background, divider, drag handle, scrollbar (its fade x the opacity), More quests, step buttons, the guide when pinned on UIParent. /qt and the Prerequisite Journal untouched |
| R330-3b | Sub-sliders RXP Tracker opacity and Quest Tracker opacity (user's follow-up) | db.guideAlpha on the guide module(s) and step buttons, db.questAlpha on the game's quest modules and More quests; both x general. dropdown_test: 0.5 x 0.5 = 0.25, 0.5 x 0.8 = 0.4, floor 10 % |
| R330-4 | Swatches and switches in higher definition | Textures/CircleHD.tga (256 px, 4x4 supersampled edge) and CircleShadow.tga generated for the addon, tinted with SetVertexColor, trilinear filtering; switch: edge pill + fill pill (whole even pixels), knob shadow and highlight; swatch: ring, dark gap, colour, highlight. In-game look: not run |
| R330-5 | Typed value box always visible | dark box (45 %) with a 1 px edge; 70 % on hover/typing, gold edge while typing |

## 3.3.1

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R331-1 | /qt opacity slider, always left of the Search bar | Config build(): label + slider + value anchored RIGHT to the search box's LEFT (fixed header row, not in the scrolling page); db.configAlpha 30-100 % in 5 % steps, mouse wheel; only the /qt window (dropdown lists, journal and tracker untouched); re-arranged on text size changes. dropdown_test: window opens at a saved 60 %; smoke2 builds in all modes. In-game: not run |

## 3.3.2

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R332-1 | Journal opacity slider beside its close button, on the left | Prereqs.lua: label + slider + value in the title bar, anchored RIGHT to the close button's LEFT; db.journalAlpha 10-100 % (5 % steps, wheel); only the journal; follows the /qt text size; title left-aligned so it never overlaps. journal_render_test: opens at a saved 50 % |
| R332-2 | Minimum 10 % on both window opacity sliders | Prereqs and Config MIN_ALPHA 0.1 |

## 3.3.3

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R333-1 | No Lua error at login | user report: 136x Core.lua:43 attempt to call a nil value. applyQuestAlpha (3.3.0) called questAlpha, a local defined further down, so it read an undefined global. Definitions moved above their use. The stub tests missed it: their environment answers any unknown global with a stub. New check globals_audit.py (every build): global reads of names the file declares local, unusual lowercase global reads, global writes other than the saved variables; it flags this bug in 3.3.2 and is clean on 3.3.3 |

## 3.3.4

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R334-1 | Forever Style: ! and ? left of the journal book; a step count ("4/73") in their place | Header.lua: ! at the template text position, ? after it, the book after ?, the name after the book ending before the count; count = progress/total in the header font, grey as RXP Style's "Step X of Y", right of the name and left of < >. header_test checks the order and "73/200". In-game: not run |

## 3.3.5

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R335-1 | Layer at the bottom of Advanced with a warning | Layer heading, red "Warning: only change this if you know what you're doing." note (what it does, the ranges, that Defaults resets it with every quest tracker setting: api.resetDefaults restores DEFAULTS.layer and calls applyLevel), then the slider, last on the page. smoke2 builds the window |

## 3.3.6

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R336-1 | "Guide" under RXP Tracker renamed "Themes & guide" | Config page title; page key "guide" unchanged, so /qt guide, the ? button and Shift+right-click still open it. smoke2 builds and opens the guide tab |

## 3.3.7

| ID | Requirement | Status / acceptance evidence |
|---|---|---|
| R337-1 | Our own walking paths for the farm route and the quest directions, no other addon needed (user, 26 Dec: "Build paths in"); Shortest Path is no longer used | PathMap0/1/2991.lua (cells of 8.33 yards made from the game files), PathFind.lua (api.pathFind: A*, in the background), PathWalk.lua (api.walkWay, db.walkArrows), FarmRoute.lua, Extras.lua, Config.lua. pathfind_test, pathwalk_test, farmroute_test | Done (3.3.7-dev); not checked in game |
| R337-2 | Slides and jumps down cliffs in the walking paths, not for Hardcore characters (user, 26 Dec) | PathFind.lua (api.pathDrops: needs api.hardcore() to say no; walk.drops), PathMap*.lua (ways down: falls up to 14 yards, 30 into deep water), PathWalk.lua, FarmRoute.lua (not used as the way back). pathfind_test, pathwalk_test, farmroute_test | Done (3.3.7-dev); not checked in game |
| R338-1 | Newer data (user: "Take all", 26 Dec, evening): 16 wowtbc.gg specs, Umbrinoth +278987, 272403 sold by a vendor, gold data, names of 21 raid creatures | BisGuides.lua, LootData.lua, GoldData.lua, ItemSources.lua, all generated. Whole test run | Done (3.3.8-dev); not checked in game |
| R338-2 | Walking paths go round towns of the other faction (user, 26 Dec: "go around towns of the other faction") | PathFoes.lua (squares of 33.33 yards by side), PathFind.lua (FOE = 3 times the way, db.pathFoes, api.pathRules), PathWalk.lua, FarmRoute.lua, Config.lua. pathfind_test, pathwalk_test, farmroute_test | Done (3.3.8-dev); not checked in game |
| R338-3 | Better far and odd walking paths (user, 26 Dec: "Improve our weaker trips") | PathFind.lua (looks at up to 400,000 cells, tables by row), PathMap0/1/2991.lua (missing walkways opened). pathfind_test | Done (3.3.8-dev); not checked in game |
| R338-4 | Rare respawn times, more rares and spots (user, 26 Dec: "Add it") | RareMore.lua (generated), NodeTimers.lua (ns.rareBack), Rares.lua (a rare listed once). nodetimers_test, rarewaypoint_test | Done (3.3.8-dev); not checked in game |
| R339-1 | Newer data (user: "Take all", 27 Dec): gear lists of 3 specs, gold data, 11 leveling items, three Hyjal loot fixes | BisGuides.lua, GoldData.lua, LevelGear.lua, LootForever.lua (generated), LootCore.lua. loot_test | Done (3.3.9); not checked in game |
| R339-2 | Tier 1 set: tokens, dungeon items, pieces, and the source in the Gear Finder (user: "Take all", 27 Dec) | Tier1.lua, GearSources.lua, Config.lua. tier1_test | Done (3.3.9); not checked in game |
| R339-4 | Gold flash for a Tier 1 token or item you need (user: "Add the flash", 27 Dec) | Animations.lua (tier1got), Tier1.lua. tier1_test, animations_test | Done (3.3.9); not checked in game |
| R339-3 | Taldramir guide (user: "Take all", 27 Dec) | Guides.lua (a secret for a list of classes). secrets_test | Done (3.3.9); last steps unknown; not checked in game |
| R3310-1 | A question before you sell gear from a saved set, an offer to buy it back, the set in the delete question (user: "All plus the warning", 28 Dec) | SetGuard.lua (db.setGuard; only C_EquipmentSet.GetItemIDs: GetItemLocations crashes the Forever client), Helpers.lua (api.popupNote), Setup.lua. setguard_test | Done (3.3.10-dev); not checked in game |
| R3310-2 | Newer data (user, 28 Dec): gear lists of 4 specs, gold data, 3 leveling items, XP of quest 5465 | BisGuides.lua, ItemSources.lua, GoldData.lua, LevelGear.lua, LootForever.lua, DungeonQuestData.lua (generated). Whole test run | Done (3.3.10-dev); not checked in game |
| R3310-3 | Four more secrets (user, 28 Dec): Applejack Still, Savory Whimsyfin Delight, The Drunken Dwarf, Sunken Gnomish Submarines (no waypoint: deadly) | Guides.lua. secrets_test | Done (3.3.10-dev); not checked in game |
| R3310-4 | The bag slot flashes red once when the gear set question opens (user: "Add the flash", 28 Dec) | Animations.lua (setsell), SetGuard.lua. animations_test, setguard_test | Done (3.3.10-dev); not checked in game |
| R3311-1 | Weekly "In Demand" quest: a line on the dungeon card, a mark on its bosses, /ftp weekly (user: "All plus weeklies", 29 Dec) | WeeklyDemand.lua (db.weeklyBosses, db.weeklyDemand), DungeonPlus.lua, DungeonBosses.lua, BossNotes.lua, Setup.lua. weeklydemand_test | Done (3.3.11); not checked in game |
| R3311-2 | The room where each Tier 0.5 boss is summoned (user, 29 Dec) | BossNotes.lua. bossnotes_test | Done (3.3.11); not checked in game |
| R3311-3 | Newer data (user, 29 Dec): lists of Arms and Fury, 3 boss drops, boss tactics, 2 rare respawn times | BisGuides.lua, TalentBuilds.lua, ItemSources.lua, LootData.lua, BossTactics.lua, RareMore.lua (generated). Whole test run | Done (3.3.11); not checked in game |
| R3312-1 | The gold scroll pulses softly on the next weekly quest boss (user: "Add the pulse", 29 Dec) | Animations.lua (weeklyboss), DungeonBosses.lua. animations_test | Done (3.3.12-dev); not checked in game |
| R3312-2 | Newer data (user: "Take all", 30 Dec): lists of Marksmanship, paladins and healers, boss drops, Barrow Deeps tactics (Crushing Waters stays Nature, as on Wowhead), gold data, 5 leveling items | BisGuides.lua, ItemSources.lua, LootData.lua, BossTactics.lua, GoldData.lua, LevelGear.lua (generated). Whole test run | Done (3.3.12-dev); not checked in game |
| R3313-1 | Mount Hyjal: Anara Chillwind comes before Elder Minderel, Nythus before The Wild King on the raid card (user, 30 Dec) | LootCore.lua. loot_test | Done (3.3.13-dev); not checked in game |
| R3313-2 | The released walking maps are whole (the packager dropped byte 1): control bytes written as codes, a trial pack is compared before the upload (user: "Fix and release", 31 Dec) | PathMap0/1/2991.lua, release.yml, check_packed.py, lua51_check.py | Done (3.3.13); not checked in game |
| R3314-1 | Every dungeon and raid can be cleared: sets, quest rewards, chests and a vendor are no bosses; bosses not in every run are optional; one fight marks all its entries (user: "Fix them all", 31 Dec) | LootCore.lua (NOT_BOSS, ALSO), BossNotes.lua, DungeonPlus.lua. fixes3314_test | Done (3.3.14-dev); not checked in game |
| R3314-2 | Counts for "Class quests" and "Profession quests" in the list of guides (user, 31 Dec) | Chains.lua (api.chainsClassCount, api.chainsProfCount). fixes3314_test | Done (3.3.14-dev); not checked in game |
| R3314-3 | Umbrinoth is found by his NPC ID (user, 31 Dec) | LootCore.lua. fixes3314_test | Done (3.3.14-dev); not checked in game |
| R3314-4 | No aura error from our quest watch changes: the hidden tracker of the game does not hear QUEST_WATCH_LIST_CHANGED while we make them (user, 31 Dec) | Own/Frame.lua (api.quietWatch), Track.lua, ZoneFilter.lua, ZoneSort.lua, QuestClicks.lua, Own/Rows.lua, QuestFocus.lua. fixes3314_test | Done (3.3.14-dev); cause read from the game's files, not proven in game |
| R3315-1 | Newer data (user: "Take all", 31 Dec): lists of Feral DPS, Feral Tank, Enhancement, Frost Mage and Restoration Druid, 7 boss drops, gold data, item sources | BisGuides.lua, LootData.lua, GoldData.lua, ItemSources.lua (generated). Whole test run | Done (3.3.15-dev); not checked in game |
| R3315-2 | Council of Thorns: 30 yards apart, and the times of Baelin's stun, the treants and Hurricane (user: "Take all", 31 Dec) | BossNotes.lua (over the generated BossTactics.lua). bossnotes_test | Done (3.3.15-dev); not checked in game |
| R3316-1 | Newer data (user: "Take all", 1 Jan): Discipline and Protection Paladin lists, a Retribution preset, 4 boss drops, gold data | BisGuides.lua, TalentBuilds.lua, LootData.lua, GoldData.lua, LootForever.lua (generated). Whole test run | Done (3.3.16-dev); not checked in game |
| R3316-2 | More boss fights tick off on the dungeon card (user: "Take all", 1 Jan) | LootForever.lua fight IDs; LootCore.lua ALSO, our raid fights win. fixes3316_test | Done (3.3.16-dev); the Tier 0.5 fight IDs come from one source; not checked in game |
| R3316-3 | The dungeon card folds while gold per hour stays open (user, 1 Jan: "make it so the dungeon card is collapsable but the GPH tracker stays open") | Dungeon.lua addGold, both looks; GoldFarm.lua: the bag no longer unfolds the card. dungeoncard_test, dungeontrail_test, goldfarm_test | Done (3.3.16-dev); not checked in game |
| R3316-4 | The dungeon card slides when it folds or unfolds (user, 1 Jan: "Add the slide"), with its own switch | Dungeon.lua placeFold/foldRoom, Animations.lua cardfold, DungeonBosses.lua dungeonBossesAlpha. dungeoncard_test, animations_test | Done (3.3.16-dev); not checked in game |
| R3316-5 | 50 more spots of 42 rares, newer gold data with 3 more mobs (user: "Take all", 1 Jan evening) | RareSpots.lua, RareMore.lua, GoldData.lua (generated). fixes3316_test | Done (3.3.16-dev); not checked in game |
| R3316-6 | Skull bosses (999 in the data) show as "Boss", not "Level 999" (user, 1 Jan: "Fix it") | BossNotes.lua, DungeonBosses.lua, GoldFarm.lua; fixes3316_test.lua | Done (3.3.16-dev); not checked in game |

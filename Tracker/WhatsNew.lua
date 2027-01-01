-- 3.2 What's new (user: "a changelog window after an update, in the CurseForge styling, with Ok and Do not show
-- me changes in future"). After an update (the toc's Version is not db.whatsNewSeen) a window lists this version's
-- changes: headings with an icon (the game's fonts have no emoji, so icons stand in for CurseForge's emoji) and
-- bullets. Not on a fresh install (no db.setupDone yet: the setup shows everything). It waits for the setup window.
--   Ok                          : seen; it opens again on the next update
--   Do not show me changes ...  : db.whatsNewOff (also Settings > Basics), seen
-- 3.3.5 (user picked the concept art): a version with an entry in PAGES gets a news page: its biggest change drawn large,
-- two small pictures, then the other notes. Every other version keeps the plain list.
-- /qt news opens it by hand. db.whatsNewSeen and db.whatsNewOff are not in profiles.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db
ns.onLogin[#ns.onLogin + 1] = function() db = ns.db end

local ICON = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\"
-- a version's notes: { "h", icon, heading } a heading, { "b", text } a bullet, { "p", text } a line of text.
-- On a news page: drawn = true: a picture shows it; icon = file: a line with that picture before it
local NOTES = {
	["3.3.17"] = {
		{ "p", "Small fixes and newer data." },
	},
	["3.3.16"] = {
		{ "b", "Fold the dungeon card (click it) and gold per hour stays open under it." },
		{ "b", "The dungeon card ticks off more bosses: Arcanic Enigma, Deathless Marrow, the Sunken Temple and the Tier 0.5 bosses." },
		{ "b", "Newer lists for Discipline Priest and Protection Paladin, more boss loot, and newer gold data." },
		{ "b", "50 more places where rares show up." },
		{ "b", "Raid bosses no longer show as \"Level 999\"." },
	},
	["3.3.15"] = {
		{ "b", "Council of Thorns: keep the druids 30 yards apart, not 20. The boss card also tells when Baelin takes more damage." },
		{ "b", "Newer best in slot lists: Feral DPS, Feral Tank, Enhancement, Frost Mage and Restoration Druid." },
		{ "b", "More boss loot in Blackfathom Deeps and Blackrock Depths, and newer gold data." },
	},
	["3.3.14"] = {
		{ "b", "Dungeon card: many dungeons and raids could never be cleared, because sets, quest rewards and chests counted as bosses. Fixed." },
		{ "b", "Bosses that are not in every run show faded and are not needed for the clear." },
		{ "b", "Guides: Class quests and Profession quests show how many are done." },
		{ "b", "Fixed an aura error that could show in fights." },
	},
	["3.3.13"] = {
		{ "p", "Fixes." },
		{ "b", "Walking arrows and farm routes find the way on foot everywhere again. The walking maps of the last versions were damaged." },
		{ "b", "Mount Hyjal: the bosses on the raid card are in the right order." },
	},
	["3.3.12"] = {
		{ "p", "Small fixes and newer data." },
		{ "b", "The gold scroll pulses softly when the next boss has an item for your weekly quest." },
		{ "b", "New best in slot lists for Marksmanship Hunter and Protection Paladin, and newer ones for paladins and healers." },
		{ "b", "Better tactics for Amethrax and Khalith the Dreadspinner in The Barrow Deeps." },
	},
	["3.3.11"] = {
		{ "p", "Weekly quest bosses, and newer data." },
		{ "b", "Level 60: the dungeon card marks the bosses of this week's \"In Demand\" quest. Talk to Pix Xizzix in Booty Bay once a week." },
		{ "b", "/ftp weekly lists its three bosses and what you have." },
		{ "b", "The Tier 0.5 bosses now say in which room to use the brazier." },
		{ "b", "Newer best in slot lists for Arms and Fury Warrior." },
	},
	["3.3.10"] = {
		{ "p", "A guard for your gear sets, and newer data." },
		{ "b", "You are asked before you sell gear from a set you saved in the game." },
		{ "b", "Sold it another way? Buy it back with one click." },
		{ "b", "Four new entries under Secrets, such as the Applejack Still and The Drunken Dwarf." },
		{ "b", "Newer best in slot lists: a raid list for Restoration Shaman, and changes for druids and rogues." },
	},
	["3.3.9"] = {
		{ "p", "Help with your Tier 1 set, and newer data." },
		{ "b", "New page Tier 1 set: which raid token and dungeon items you need for each piece." },
		{ "b", "The screen's edges flash gold when you get a Tier 1 token or item you need." },
		{ "b", "New under Secrets: Taldramir, the legendary staff for priests, shamans and druids." },
		{ "b", "Newer best in slot lists: Holy and Protection Paladin, Assassination Rogue." },
	},
	["3.3.8"] = {
		{ "p", "Your arrows now know the way on foot." },
		{ "b", "The quest arrows and the farm route go round mountains and walls. No other addon is needed." },
		{ "b", "Newer best in slot lists: warriors most of all, and 16 specs on wowtbc.gg." },
		{ "b", "Every known drop of The Barrow Deeps now has its boss." },
		{ "b", "They also keep out of the towns of the other faction." },
		{ "b", "Respawn times for 34 rares, 11 new rares, and many more rare spots." },
	},
	["3.3.7"] = {
		{ "p", "Small fixes and newer data." },
	},
	["3.3.6"] = {
		{ "p", "Small fixes and newer data." },
		{ "b", "Newer best in slot lists from Wowhead and wowtbc.gg, with a full melee raid list for Survival Hunter." },
		{ "b", "Nine more secrets, such as an 18-slot bag from Mount Hyjal, two secret pets for hunters and a snake form for druids." },
		{ "b", "Hyjal Summit: 15 more boss abilities in the notes." },
		{ "b", "More raid loot: two more items on Umbrinoth, and a mount from The Watchers." },
	},
	["3.3.5"] = {
		{ "p", "A new look for the whole addon, and many new helpers." },
		{ "b", "New look for the whole addon: the tracker, guide steps, Gear Finder, statistics and settings. The dungeon card shows the bosses on a trail.", drawn = true },
		{ "b", "My characters: /ftp chars shows the lockouts, crafters, Legacy points and a race of all your characters.", icon = "Star" },
		{ "b", "Luck meter: a boss drop's tooltip says how many players would have it after your kills. /ftp luck lists them.", icon = "Icons\\Gift" },
		{ "b", "What next: /ftp next ranks the dungeons for you, /ftp bring lists the items your guide needs soon.", icon = "Icons\\Map" },
		{ "b", "XP in the bank: the tracker adds up the experience of your finished quests, and says when it is a new level.", icon = "Icons\\Sparkle" },
		{ "b", "Hardcore helpers: danger warnings, locked dungeons, and a Self-Found Gear Finder. See Helpers > Hardcore.", icon = "Skull" },
		{ "b", "Pick your own gear and enchants in the Gear Finder: click an item in a slot's list, and your sheet shows it.", icon = "Icons\\Armor" },
		{ "b", "Shorter best in slot tooltips: the item's place on your list and who drops it. Hold Shift for the rest." },
		{ "b", "Bug fixes: distance and arrow on more quests, the library rewards, and the battleground result shows once.", icon = "TrailCheck" },
	},
	["3.3.4"] = {
		{ "p", "A new dungeon card and gold card, more raid loot and newer gear lists." },
		{ "b", "New look: the dungeon card shows the bosses on a trail, and the Gold per Hour card has a graph." },
		{ "b", "New icons of our own, with no black squares behind them." },
		{ "b", "The loot bag on the tracker stays in dungeons, and the dungeon card asks if you want to track gold per hour, also in a group." },
		{ "b", "Umbrinoth, the hidden boss of The Barrow Deeps, shows 19 more items." },
		{ "b", "Newer best in slot lists from Wowhead, wowtbc.gg and WoWSims, with raid lists for all three Rogue specs." },
		{ "b", "Battlegrounds: a bar shows when the spirit healer raises the dead next." },
		{ "b", "Seven new secrets on the Secrets page, such as Quel'Shalla, the Perfect Darkness, and a frog pet." },
		{ "b", "Many bug fixes: loading a profile keeps your history, \"Stop tracking\" works, and dungeons count as cleared." },
	},
	["3.3.3"] = {
		{ "p", "The Gear Finder while you level, and small fixes." },
		{ "b", "Below level 60 the Gear Finder shows the best gear for your level: quest rewards, dungeon drops, the auction house and vendors." },
		{ "b", "Items the Darkmoon Faire takes say so in their tooltip: how many, for how many tickets, and when the Faire is open." },
		{ "b", "The Gear Finder's list menu has every gear set of the guides for your spec, such as \"True BiS\" and \"Alternative BiS\", and raid lists (T1) from wowtbc.gg." },
		{ "b", "WoWSims is a new best in slot source in the Gear Finder. Icy Veins is gone, also from the talent presets." },
		{ "b", "The Gear Finder no longer shows gear that only the other faction can get." },
		{ "b", "More from WoWSims: talent presets, stat weights (Quests > Rewards > Stat weights from), and an \"Export to WoWSims\" link in the Gear Finder when the WowSimsExporter addon is on." },
		{ "b", "The small markers for your other RXP steps are bigger, have a light beam, and stay when the main marker is off your screen." },
		{ "b", "In dungeons and raids, mobs your quests need get a gold diamond on their nameplate." },
		{ "b", "The rare arrow points to the rare itself and follows it, not to a spawn spot." },
	},
	["3.3.2"] = {
		{ "p", "Talent presets and small fixes." },
		{ "b", "Talent presets: a menu left of the search box in the talent window. Pick a build from Wowhead, wowtbc.gg or Icy Veins. Planned talents have a blue ring, and an arrow shows the next one. Hover a talent to see when you take it. At each new level a window asks you to apply it. The game's \"unspent Talent points\" bubble is hidden." },
		{ "b", "The RXP Tracker shows the guide name again. A long name shows smaller, on two lines." },
		{ "b", "The RXP Tracker's buttons show flat 2D portraits, not moving 3D models." },
		{ "b", "Keys for the RXP Tracker's first four target buttons: Key Bindings > AddOns. Their pings now say Attack or Assist." },
		{ "b", "The marker in the world says what your RestedXP step wants, like \"Kill Samuel\", not \"Waypoint\"." },
		{ "b", "Small gold markers show where to do your other RXP steps along the way." },
		{ "b", "The game's own level-up message no longer shows over our level-up banner." },
		{ "b", "The Gear Finder knows your spec from your talents, for every class." },
	},
	["3.3.1"] = {
		{ "p", "Fewer stutters." },
		{ "b", "The Gold Journal makes its farm list only while the journal or the Gold per Hour card shows, in smaller steps, and asks the game for items slowly." },
		{ "b", "The Gear Finder draws again less often while item names come in, and crafting no longer reads all your recipes again each time." },
	},
	["3.3"] = {
		{ "p", "Gold per Hour, the Gold Journal and Gear Finder fixes." },
		{ "b", "A loot bag on the Quests header: click for a Gold per Hour card, right-click for the Gold Journal (best farms and crafts by gold an hour)." },
		{ "b", "Alone in a dungeon, the dungeon card asks if you farm gold. Yes: your gold per hour shows on the card." },
		{ "b", "Farm route: Alt-click a Database pin on the world map for the shortest loop through all its spots. Units now show their picture, not a red dot. Ctrl-click takes one spot out." },
		{ "b", "Kill a unit you show on the map: its pin turns grey, with the time until it is back." },
		{ "b", "Enchant buttons beside the Gear Finder slots, and the best in slot enchant first in each list." },
		{ "b", "New Gear Finder look: slots round your character; a click opens the slot's list beside it." },
		{ "b", "New Craftsman's Writs page: every writ, its cost (green: profit, red: loss), its pay, which ones you have done, and which are in your bags." },
		{ "b", "Druids see polearms in the Gear Finder." },
		{ "b", "A \"BiS\" button on the character window opens the Gear Finder (level 60)." },
		{ "b", "Switches to show or hide PvP, reputation and Tier 0.5 items in the Gear Finder. The next item becomes BiS." },
		{ "b", "wowtbc.gg is a new BiS source. A new menu beside the source picks the list: Current BiS, Pre-Raid BiS, or a level." },
		{ "b", "Items you have stay in the Gear Finder lists, with a green check. A red check: it is in your bank." },
		{ "b", "A second ring or trinket place with no second BiS shows a \"BiS Option\"." },
		{ "b", "Unique items show in one slot only. Ironfoe takes the main hand, Persuader the off hand." },
		{ "b", "More raid loot and bosses for Barrow Deeps and Mount Hyjal. Steadier Darkspear Islands timers." },
		{ "b", "Dawn Waker is solved: its last steps are on the Secrets page." },
	},
	["3.2.9"] = {
		{ "p", "Fixes for the Gear Finder." },
		{ "b", "The gear sheet shows auction prices and craft costs, and the standing a battleground reward needs." },
		{ "b", "Enchants: Wowhead's level 60 picks for Balance (Arcanum of Focus on legs), and the strongest armor kit first." },
		{ "b", "A best in slot item of a lighter armor type shows, for example Belt of the Archmage for Balance druids." },
	},
	["3.2.8"] = {
		{ "p", "Wowhead and Icy Veins lists in the Gear Finder, other classes, and more." },
		{ "b", "Gear Finder: a Class dropdown shows another class's best in slot and alternatives. Your tooltips stay yours." },
		{ "b", "Pick TSM or Auctionator for auction prices (/qt > Main). TSM uses Recent Value, or Market Value when Recent Value is missing or far too low." },
		{ "b", "Gear Finder: crafted items show what their reagents cost, next to the auction price." },
		{ "b", "Gear Finder: your best in slot progress, what is still to buy and the chance per run of the suggested dungeon." },
		{ "b", "Gear Finder: every item of a Wowhead row is in the lists, and random suffixes show, for example \"Master's Boots of Shadow Wrath\"." },
		{ "b", "Gear sheet: a best in slot ring or trinket you have fills one place. The off hand next to a two-hand weapon gets a red X." },
		{ "b", "Gear Finder: when the game cannot show a best in slot item, the next item you can get says BiS." },
		{ "b", "Gear Finder: a back arrow from a list to your gear. A guide's item of the other faction becomes your faction's twin, for example Raider Gloves for Theramore Gloves." },
		{ "b", "Gear sheet: a slot where you have the best in slot item shows it with a green check and \"BiS Collected\"." },
		{ "b", "Gear tooltips: the item's place on your list. A new Tooltips section in /qt holds every tooltip setting." },
		{ "b", "Only your faction's items: the other faction's gear, enchants and reputation items are hidden." },
		{ "b", "Gear Finder: rank words next to item names, and every item a guide calls best in slot. The gear sheet shows bosses and drop chances, Reals and PvP costs, ranks and reputation." },
		{ "b", "Gear Finder: choose Wowhead or Icy Veins for your best in slot lists. Their other good items are alternatives now." },
		{ "b", "The guides' own words: \"Offensive BiS\", \"Good\" and more, on the Gear Finder and tooltips." },
		{ "b", "The guides' enchants first in the Gear Finder, marked Defensive, Offensive, Utility or AoE." },
		{ "b", "Spec dropdown: tick more than one spec to use their lists together (replaces Feral Both)." },
		{ "b", "The search bar finds items by stat: type \"stamina, hit\"." },
		{ "b", "Gear Finder level dropdown: Current level or Level 60. The \"Show future content\" setting is gone. Tier 0.5 gear says \"Quest: 0.5 Dungeon Chain\"." },
		{ "b", "Best in slot lists are always our own stored lists: the same with or without other addons." },
	},
	["3.2.7"] = {
		{ "p", "A small update with fixes." },
		{ "b", "Fixed: no tooltip error when you press Shift over a player." },
		{ "b", "Fixed: Mopes, Sabella No-Eyes and Umbra have a portrait and a 3D model on the dungeon card." },
	},
	["3.2.6"] = {
		{ "p", "Our own loot journal, a dungeon card without DungeonJournal, a new look, and fixes." },
		{ "b", "Fixed: the 0.5 chain page shows the whole questline, and settings tabs wrap when they do not fit." },
		{ "b", "Fixed: the Gear Finder with Feral Both shows items for both lists." },
		{ "b", "Best in slot tooltip: a star on the item you hover, Shift for other specs and classes, your best in slot count and your Reals." },
		{ "b", "Fixed: best in slot tooltip items no longer show as item numbers; Feral Both keeps each spec's rings and trinkets together." },
		{ "b", "Item tooltips: Drops from is now at the bottom, under a divider." },
		{ "b", "Best in slot tooltip: spec icons, sources with drop %, and the other specs and classes that use the item." },
		{ "b", "Fixed: quest rewards such as Blackhand's Breadth were missing from best in slot lists for newer races." },
		{ "b", "Druids: a new Feral Both spec in the Gear Finder (Feral DPS and Feral Tank lists together)." },
		{ "b", "Best in slot lines on every gear tooltip, not only the character pane." },
		{ "b", "Fixed: the flight bar no longer flashes empty when you take off." },
		{ "b", "Gear Finder: the suggested dungeon shows each item's drop chance." },
		{ "b", "Gear Finder: a Tier 0.5 piece on your list shows the dungeon of the Tier 0 piece you need for it." },
		{ "b", "Gear Finder: wrapped text, enchants for your spec, and the suggested dungeon lists its items and opens in ForeverDungeonJournal." },
		{ "b", "The Gear Finder is now a /qt page: COLLECTIONS > Gear Finder (/gf still opens it)." },
		{ "b", "Warsong Gulch, Arathi Basin and Darkspear Islands rewards show their gold price and the standing they need." },
		{ "b", "Honor gear shows its honor, mark and rank costs on item tooltips. /gf opens the Gear Finder." },
		{ "b", "Loot history is back in Dungeon runs: drops on the run card, a Loot column in the run log, and its Loot history button (/ftp loothistory)." },
		{ "b", "The loot journal is gone. The Gear Finder stays: the book on the dungeon card, the FTP Gear Finder minimap button, /ftp gear or its key." },
		{ "b", "Best-in-slot lists no longer skip items the game has not loaded yet, like quest rewards." },
		{ "b", "Two-unit bosses on the dungeon card: right-click the icon to swap which one is shown." },
		{ "b", "The Gear Finder no longer suggests items you already own." },
		{ "b", "Hover the gold on the dungeon card: the notable drops of the run and their value." },
		{ "b", "Hover the deaths on the dungeon card: who died and when." },
		{ "b", "Hover a killed boss: what dropped, who rolled what, and who won it." },
		{ "b", "Best in slot lists: your faction's version of PvP items (Defiler's Talisman, not Talisman of Arathor)." },
		{ "b", "Gear Finder: only items your faction can get." },
		{ "b", "Gear Finder: pick your spec. Loot you want: your spec's lists and favourites only. Only items you can equip. One tooltip per part of the card's time line." },
		{ "b", "Gear Finder: your spec's best in slot, then the alternatives, from our lists (no stat scores)." },
		{ "b", "Sharper tile art: newer wide loading screens and dungeon finder pictures." },
		{ "b", "Loading screen tiles: no more bars, frames or Warcraft logos." },
		{ "b", "Gear Finder: a page like your character sheet, with the best drop for each slot and the dungeon with the most upgrades for you (it slides in when you click the arrows)." },
		{ "b", "Fresh data: 21 more rares, and small fixes to boss and quest facts." },
		{ "b", "Loot journal: the dropdowns moved up to the title bar, \"My class\" is now \"Class only\", tidier bottom buttons; hover cut-off text to read it all." },
		{ "b", "Dungeon quests: XP on 104 more quests, 37 fixed. 19 more recipe scrolls show who drops them." },
		{ "b", "Loot journal: Trash drop chances, Forever boss levels, the boss's level and type, and the Dalaran and Krol'dok keys." },
		{ "b", "More boss abilities: 112 more spells on 70 bosses." },
		{ "b", "Items for some classes only are hidden from other classes at once." },
		{ "b", "Gear finder: up to 8 pre-raid alternatives for each slot, with where they drop." },
		{ "b", "Loot journal: a dungeon's page says where the dungeon is; the Way in button sets a waypoint to its entrance." },
		{ "b", "Recipe scrolls: who sells them, which quest gives them, or who drops them." },
		{ "b", "Dungeon quests without Questie: a Quests page for every dungeon, with steps, XP and warnings." },
		{ "b", "Boss tactics: how each fight goes and what each ability does, with role tags." },
		{ "b", "Level-60 best-in-slot lists for your spec." },
		{ "b", "Loot updated to AtlasLoot 1.5.9." },
		{ "b", "Loot journal: the tile pictures keep their shape, also on big tiles." },
		{ "b", "Loot journal: Find items by stats is fast and no longer stuck on \"Still reading\". No Search every dungeon row (Enter in the search box searches everywhere)." },
		{ "b", "The dungeon card asks which run you are doing (Stratholme, Blackrock Spire, Maraudon, Dire Maul, Scarlet Monastery), with a button for each answer." },
		{ "b", "The 3D model panel beside the quest tracker has no black box behind the model." },
		{ "b", "Right-click the dungeon card: change run type, 2D or 3D portraits, card settings, Wowhead URL, hide card." },
		{ "b", "New switch at GENERAL > Animations: \"3D boss portraits move\". Off: the boss models on the dungeon card stand still." },
		{ "b", "Click the gold: the coin flips over. New option: 2D boss portraits on the dungeon card (Quest list > Dungeons)." },
		{ "b", "Dungeon card: the tombstone hops when someone dies. A coin or a money bag left of the gold shows which value it counts." },
		{ "b", "Dungeon card: no boss count; coloured g, s and c; the deaths on the time line with a tombstone; the buttons on the right. No eye button: click the card to hide or show the bosses." },
		{ "b", "The loot journal opens on a page of dungeon tiles (click Raids for the raids). Tabs sit on the right. Click a tile: bosses, abilities and loot side by side." },
		{ "b", "Only what is in WoW Forever now: raids, sets and reputations that are not out yet are hidden, and raid tiles are grey with their open date. Click Future content in the loot journal to see them." },
		{ "b", "About 70 more WoW Forever drops in the loot journal, with the Forever rare bosses and trash. The Forever dungeon bosses show their models and kill marks, and drop chances come from WoW Forever." },
		{ "b", "92 more sets in the loot journal: WoW Forever's Dungeon Set 2 for each spec, Forever Tier 1, smaller dungeon sets, crafted, world and Arathi Basin sets." },
		{ "b", "Upgrades are scored for your spec and level (Geared Forever's stat weights) when Pawn is not loaded: the green arrows and the Gear finder pick better." },
		{ "b", "Our own best in slot lists: at level 60 the Gear finder and Loot you want use our own WoW Forever pre-raid lists for your spec." },
		{ "b", "Boss kills count in every language, and both bosses of a two-boss fight are marked. Missable dungeon quests are marked in Quest list > Dungeons." },
		{ "b", "Loot journal: every tab opens on tiles. PvP goes by class, set, armor type and slot." },
		{ "b", "Loot journal: vendor prices (honor, marks, gold) after you open the vendor once; quartermasters on reputation pages." },
		{ "b", "Loot journal: Merchant's Favor crates and recipes, enchants in the Gear finder, party rolls in the loot history, and a Sort menu." },
		{ "b", "Dungeon card: one outline; long names shrink to fit; rares at half strength until seen; owned items left out of Loot you want; no combat fade." },
		{ "b", "Stratholme asks: Live, Undead or Full Run. The other side's bosses fade out. Click the name to change it." },
		{ "b", "Blackrock Spire asks: LBRS, UBRS or Full Run. The dungeon card shows that part's bosses (a full run: both)." },
		{ "b", "Dire Maul asks: East, West, North or Full Run. The dungeon card shows that part's bosses (a full run: all three)." },
		{ "b", "Maraudon asks: Purple, Orange or Full Run. The inner bosses show in every run." },
		{ "b", "Scarlet Monastery asks: Graveyard, Library, Armory, Cathedral or Full Run." },
		{ "b", "Loot journal: new tabs in the window's own look; a page of 4 tiles or fewer shows them big; battleground tiles use their loading screens." },
		{ "b", "Loot journal: never bigger than your screen; one that was too big comes back to fit." },
		{ "b", "Loot journal: smooth resizing; the tiles fill the width, and a row cut by the bottom edge still shows." },
		{ "b", "Loot journal: every tab's tiles are full pictures now, like the dungeon and raid tiles." },
		{ "b", "Scourge Invasion bosses show only while the event is on. No Atiesh or Darkstone Tablet. Trash is a loot bag. Two-unit bosses use the first unit." },
		{ "b", "Dungeon card: the red dot is left of the timer. Loot you want shows item names. Instances this hour is in the name's tooltip." },
		{ "b", "Loot journal: bosses come first; Trash, Keys, Books and Recipes come after them. Shared loot shows under each boss." },
		{ "b", "Loot journal: a dungeon shows only its own keys. Librams are not recipes. Reals items are sorted by kind." },
		{ "b", "Loot journal: the 3D Model button is gold, and ability text wraps. Scourgestones are not in the loot history." },
		{ "b", "Shift-J and /lj open the loot journal (it asks first if Shift-J is taken). A new minimap button, FTP LootJournal, opens it too." },
		{ "b", "A new look: gold edges on our windows, our tooltips in a dark and gold style with blue click hints, and a line under each zone header." },
		{ "b", "The layer button on the Quests header now works with Layer Anarchy too (LayerSwap still works): click to swap, right-click for Host, shift-right-click for the addon's own window." },
		{ "b", "The flight timer bar keeps the right time after a reload or a logout in the air." },
		{ "b", "Better flight times the first time you fly a route, also without RestedXP." },
		{ "b", "Flight times know the Legacy perk Frequent Flier (20% faster flights)." },
		{ "b", "Waypoints on units sit above the unit's name." },
		{ "b", "New To Train section: the spells at your trainer, an X to skip one." },
		{ "b", "Shift-click a quest in the tracker with chat open: its link in chat." },
		{ "b", "Timed quests show a countdown in the tracker." },
		{ "b", "63 new rare spawn spots and a new rare, from HandyNotes: Rares, Treasures & Secrets Forever." },
		{ "b", "Our own loot journal (the book on the dungeon card, or /ftp loot): every dungeon and raid with drop chances, tier sets, the Tarnished Undermine Reals vendor and PvP gear. Right-click an item to make it a favourite." },
		{ "b", "The dungeon card no longer needs DungeonJournal: its own bosses with 3D portraits, run timer, gold count and reset button." },
		{ "b", "Dungeon card bosses: left-click to target and mark with a skull, shift-click for the 3D model, shift-right-click for its loot." },
		{ "b", "Item tooltips say which boss drops the item, and the drop chance." },
		{ "b", "A sound and a chat line when one of your favourite items drops." },
		{ "b", "The loot journal's \"My class\" shows only what your class can use." },
		{ "b", "The run summary shows trash killed, item value, Need rolls and time outside." },
		{ "b", "Loot journal: level and slot filters, pins (Alt-click), Shared loot and Recipes groups, compare with your gear at once." },
		{ "b", "Loot journal: reputation rewards for each standing, and find items by stats." },
		{ "b", "Loot journal: a key to open it (Key Bindings > AddOns), and drag its corner to resize it." },
		{ "b", "Loot journal: Gear finder (the drops better than what you wear) and Loot history (the boss drops of your runs)." },
		{ "b", "Loot journal: a green arrow on items better than what you wear." },
		{ "b", "Summoned and event bosses: how to summon them, and they no longer block CLEARED." },
		{ "b", "Loot journal: type a name and press Enter to search every dungeon and raid." },
		{ "b", "Upgrades scored with Pawn or your own stat weights (Quests > Rewards)." },
		{ "b", "Dungeon quests in the loot journal: each dungeon's quests, where they start and what you need first (needs Questie)." },
		{ "b", "Hover a slot on your character sheet: the best dungeon drops for it that are better than what you wear; at level 60, your best in slot items." },
		{ "b", "Best in slot tooltip addon support works again, and changes in it show at once." },
		{ "b", "Boss abilities in the loot journal and on the dungeon card's boss tooltip." },
		{ "b", "Run log window: every dungeon run, best times, delete a run (/ftp runs)." },
		{ "b", "New Quest chains pages: 0.5 chain and Dungeon quests." },
	},
	["3.2.5"] = {
		{ "p", "New in 3.2.5 and 3.2.4: a new flight timer bar, a new corpse run window and quest log tabs you can move." },
		{ "h", ICON .. "Book", "Quest log tabs" },
		{ "b", "A Quests tab above the Database tab on the quest log, also when no other Forever addon is loaded. Click it to go back to your quests." },
		{ "b", "Drag the Quests and Database tabs up or down. Right-click a tab to put them back." },
		{ "h", ICON .. "Icons\\Watch", "Flight timer bar (3.2.4)" },
		{ "b", "A new look: the route, the time left in large numbers, and a gold bar that fills as you fly. Under it: the time flown and when you land." },
		{ "b", "Drag it where you want it. It comes back after a reload in the air." },
		{ "h", ICON .. "Icons\\Heal", "Corpse run window (3.2.4)" },
		{ "b", "A new look: the arrow in a round dial, large yards, and a gold bar while you wait to come back." },
		{ "b", "No corpse window and no waypoints in battlegrounds and arenas." },
		{ "h", ICON .. "Icons\\Key", "Secrets (3.2.4)" },
		{ "b", "Chicken Egg and Excitable Slime count as found when you own the pet. Dawn Waker and CLUCK! tips fixed. The level 50 library quest needs 35 books." },
	},
	["3.2.4"] = {
		{ "p", "A small update: a new flight timer bar and corpse run window." },
		{ "h", ICON .. "Icons\\Watch", "Flight timer bar" },
		{ "b", "A new look: the route, the time left in large numbers, and a gold bar that fills as you fly. Under it: the time flown and when you land." },
		{ "b", "Drag it where you want it. It comes back after a reload in the air." },
		{ "h", ICON .. "Icons\\Heal", "Corpse run window" },
		{ "b", "A new look: the arrow in a round dial, large yards, and a gold bar while you wait to come back." },
		{ "b", "No corpse window and no waypoints in battlegrounds and arenas." },
		{ "h", ICON .. "Icons\\Key", "Secrets" },
		{ "b", "Chicken Egg and Excitable Slime count as found when you own the pet. Dawn Waker and CLUCK! tips fixed. The level 50 library quest needs 35 books." },
	},
	["3.2.3"] = {
		{ "p", "A small update: a Database tab on the world map's quest log." },
		{ "h", ICON .. "Book", "Database tab" },
		{ "b", "A Database tab right of the quest log. Click it to search every unit, object, item and quest; click a match to show it on the map. It replaces the search bar on the map, which could hide under a dungeon map." },
		{ "b", "A gold light runs down the Database and Quests tabs when you pick them (GENERAL > Animations)." },
	},
	["3.2.2"] = {
		{ "p", "Our own loot journal, a dungeon card without DungeonJournal, a new look, and fixes." },
		{ "b", "Waypoint to rares: a silver star arrow points to a rare on your map. Close up, a silver star marker sits on the rare. Your quest waypoint stays." },
		{ "b", "Right-click menus on the tracker now always open. They use our own menu, not Blizzard's (it could fail on WoW Forever)." },
		{ "b", "Known spawn spots for 412 rares. Pins on the minimap for tracked things and your rare." },
		{ "b", "Tracked recipes show their colour for your skill. Tracked Legacy steps in your zone come first; click one for a waypoint." },
		{ "b", "Secrets keep done steps, and count your bank. Map pins are safe with a gamepad. Better bug reports (/ftp capture, /ftp perf)." },
	},
	["3.2.1"] = {
		{ "p", "A big update: a database, a search bar on the world map and better map pins." },
		{ "h", ICON .. "Icons\\Letter", "Newer version notice" },
		{ "b", "One chat line tells you when someone in your group or guild has a newer ForeverTrackerPlus." },
		{ "h", ICON .. "Book", "Database" },
		{ "b", "/ftp db (or /db, /db Blood of, or the search bar on the world map): search every unit, object, item and quest (from Questie). Click one to see it on the world map. Many can be on the map at once; shift-click a pin to take it off." },
		{ "h", ICON .. "Icons\\Warning", "Dungeon quest warnings" },
		{ "b", "The dungeon card shows DungeonJournal's warnings for your quests there. Hover the line to read them." },
		{ "h", ICON .. "Icons\\Swords", "Smooth combat fade" },
		{ "b", "With \"In combat\" set to fade or hide, the tracker fades over half a second." },
		{ "h", ICON .. "Icons\\Map", "World map path" },
		{ "b", "Where you went is now a trail of round gold beads, joined by a thin thread. The newest glows." },
		{ "h", ICON .. "Book", "Secrets" },
		{ "b", "New for the Horde: Excitable Slime and Bloody Map. Better tips for the Torch, Dawn Waker, Scarlet Banner, Alcaz and the sleeping bag." },
		{ "h", ICON .. "Icons\\Heal", "New animations" },
		{ "b", "With \"Hide done objectives\" on, a finished objective is struck out before it goes." },
		{ "b", "A gold light runs along the reputation bar when your standing goes up." },
		{ "h", ICON .. "Icons\\Portal", "LayerSwap" },
		{ "b", "Right-click the LayerSwap text on the Quests header to open LayerSwap's window." },
		{ "h", ICON .. "Icons\\Map", "Fixed" },
		{ "b", "The world marker no longer sticks at the top of the screen for a quest in a dungeon you are not in." },
		{ "b", "LayerSwap's mini bar stays invisible when the LayerSwap button shows its text." },
	},
	["3.2"] = {
		{ "p", "Thanks for updating! Here is what changed." },
		{ "h", ICON .. "Icons\\Map", "Our own tracker" },
		{ "b", "A new tracker in its own frame, now the only one. Blizzard's tracker is hidden, so no more \"secret auras\" errors in instances." },
		{ "b", "Battleground timers, Professions, Legacy Challenges (with icons) and the reputation bar in it." },
		{ "h", ICON .. "LootBag", "Big quest item button" },
		{ "b", "Near the place your closest tracked quest's item is used, a big button with it shows at the bottom middle. Ctrl+right-drag moves it (Helpers > On screen)." },
		{ "h", ICON .. "Icons\\Heal", "Animations and helpers" },
		{ "b", "Flashes, slides, glows and a level-up banner. Each one has a switch on GENERAL > Animations." },
		{ "b", "Corpse run helper, a run summary for dungeons, a dead-end alert and a bug report button." },
		{ "b", "A LayerSwap button on the Quests header (with LayerSwap installed)." },
		{ "b", "One switch for all sounds (Basics > Main), and less lag." },
		{ "h", ICON .. "Icons\\Magnifier", "Distance on your 3 closest quests" },
		{ "b", "Only the 3 quests closest to you show the yards and the arrow (Quest titles > Distance)." },
		{ "b", "Optional: how long it takes to get there." },
		{ "h", ICON .. "Book", "Reminders" },
		{ "b", "New trainer spells and unspent talent points, at the top of the tracker." },
		{ "b", "An alert when you loot an item that starts a quest." },
		{ "h", ICON .. "Icons\\Gift", "Better rewards" },
		{ "b", "A green arrow on upgrades, a disenchant icon, and an optional auto pick." },
		{ "h", ICON .. "Icons\\Key", "Dungeon card" },
		{ "b", "Boss splits, your party's quests, a share button and the next boss's abilities." },
		{ "h", ICON .. "Icons\\Scroll", "New guide pages" },
		{ "b", "Attunements, class quests and profession quests." },
		{ "b", "Legacy Challenges: search, progress, category and sort filters. \"Only challenges this character can do\" now hides other classes' challenges. Blizzard's Legacy Challenges window has a Track box on each open challenge." },
		{ "b", "Secrets: each one folds, with a line between them, and a switch for the other faction's secrets. The Cozy Sleeping Bag has its steps too." },
		{ "b", "Library books: every book with its place and a hint, the librarian and your next reward, and the level 60 books. No Questie needed." },
		{ "h", ICON .. "Icons\\Watch", "Run analysis" },
		{ "b", "Time in dungeons, raids and battlegrounds." },
		{ "b", "\"Where the time went\" in groups (Fighting, Travel, NPCs and windows, Doing things, Downtime). Change the order with \"Change the order\"." },
		{ "b", "Camp and rest time, and a session summary at login." },
		{ "b", "Copy for Discord has your character's surname." },
		{ "h", ICON .. "Icons\\Swords", "Also new" },
		{ "b", "Fade or hide the tracker in combat or in a raid, hide done objectives, more sorting, kill counts in tooltips and your path on the map." },
		{ "b", "Hover a setting in /ftp: a tooltip with what it does." },
		{ "b", "RestedXP's NPC automation while it is hidden now only covers what we do not do ourselves." },
	},
}

local function version()
	local fn = C_AddOns and C_AddOns.GetAddOnMetadata or rawget(_G, "GetAddOnMetadata")
	local ok, v = pcall(fn, ADDON, "Version")
	return ok and type(v) == "string" and v or nil
end
-- the notes for v: its own, else the ones for its major.minor ("3.2.1" -> "3.2")
local function notesFor(v)
	if not v then return nil end
	return NOTES[v] or NOTES[v:match("^(%d+%.%d+)")]
end
api.whatsNewNotes = notesFor -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- The news pages: pictures drawn from the toolkit (Trail.lua), at 1x text size; the canvases are scaled
---------------------------------------------------------------------------------------------------------------------
local function lettering(parent, str, size, c)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	local file = api.fontPath and api.fontPath() or GameFontNormal and GameFontNormal:GetFont() or STANDARD_TEXT_FONT
	if file then fs:SetFont(file, size, "") end
	fs:SetWordWrap(false)
	fs:SetShadowColor(0, 0, 0, 1)
	fs:SetShadowOffset(1, -1)
	fs:SetTextColor(c[1], c[2], c[3])
	fs:SetText(str)
	return fs
end
local WHITE, GOLD, QUIET = { 1, 1, 1 }, { 0.94, 0.75, 0.38 }, { 0.66, 0.62, 0.55 }
local PAGES = {
	["3.3.5"] = {
		place = "MountHyjal",
		title = "The bosses stand on a trail", text = "It turns orange as you kill them. The next boss glows.",
		-- the dungeon card, 420 x 116
		hero = function(c, T)
			local name = lettering(c, "Hyjal Summit", 18, WHITE)
			name:SetPoint("TOPLEFT", 14, -12)
			local count = lettering(c, "9 of 13", 18, GOLD)
			count:SetPoint("TOPRIGHT", -14, -12)
			local row, list = T.row(c), {}
			for i = 1, 13 do list[i] = { state = i < 10 and "done" or i == 10 and "next" or "todo", icon = i > 9 and ICON .. "Skull" or nil } end
			row:Set(list, 396, { size = 22, nextSize = 40, thick = 3 })
			row:SetPoint("CENTER", 0, -2)
			local after = lettering(c, "|cfff0c060Next:|r Tracker Stillwind", 13, WHITE)
			after:SetPoint("BOTTOMLEFT", 14, 10)
		end,
		cards = {
			{ title = "Gold per Hour", text = "A big number, and a graph of your farm.", draw = function(c)
				local bag = c:CreateTexture(nil, "ARTWORK")
				bag:SetTexture(ICON .. "LootBag")
				bag:SetSize(24, 24)
				bag:SetPoint("TOPLEFT", 12, -12)
				local n = lettering(c, "38g 20s", 24, GOLD)
				n:SetPoint("LEFT", bag, "RIGHT", 8, 0)
				local per = lettering(c, "/ hour", 11, QUIET)
				per:SetPoint("BOTTOMLEFT", n, "BOTTOMRIGHT", 6, 2)
				-- the graph: thin strips under a line, as the card draws its own
				local last
				for i, h in ipairs({ 8, 10, 13, 12, 10, 14, 20, 25, 23, 21, 26, 33, 36, 32, 29, 33, 38, 41, 40, 38, 42, 46 }) do
					local t = c:CreateTexture(nil, "BORDER")
					t:SetColorTexture(0.94, 0.75, 0.38, 0.24)
					t:SetPoint("BOTTOMLEFT", 12 + (i - 1) * 8, 8)
					t:SetSize(8, h)
					local top = c:CreateTexture(nil, "ARTWORK")
					top:SetColorTexture(0.96, 0.78, 0.33, 1)
					top:SetPoint("BOTTOMLEFT", 12 + (i - 1) * 8, 8 + math.min(h, last or h))
					top:SetSize(8, math.max(math.abs(h - (last or h)), 2))
					last = h
				end
			end },
			{ title = "Up again in 0:12", text = "When the spirit healer raises the dead next.", place = "ShapersTerrace", draw = function(c)
				local back = c:CreateTexture(nil, "BORDER")
				back:SetColorTexture(0, 0, 0, 0.8)
				back:SetSize(176, 34)
				back:SetPoint("CENTER")
				local fill = c:CreateTexture(nil, "ARTWORK")
				fill:SetTexture(ICON .. "BarFillGreen")
				fill:SetTexCoord(0, 0.38, 0, 1)
				fill:SetSize(66, 32)
				fill:SetPoint("LEFT", back, "LEFT", 1, 0)
				local cross = c:CreateTexture(nil, "OVERLAY")
				cross:SetTexture(ICON .. "Icons\\Heal")
				cross:SetSize(22, 22)
				cross:SetPoint("LEFT", back, "LEFT", 8, 0)
				lettering(c, "Resurrection", 13, WHITE):SetPoint("LEFT", cross, "RIGHT", 8, 0)
				lettering(c, "0:12", 13, WHITE):SetPoint("RIGHT", back, "RIGHT", -8, 0)
			end },
		},
	},
}
api.whatsNewPage = function(v) return PAGES[v or ""] end -- (tests)

local frame
local function build()
	local kit, T = api.themeKit, api.trail
	if not kit then return nil end
	local C = kit.C
	local f = CreateFrame("Frame", "ForeverTrackerPlusWhatsNew", UIParent)
	f:SetSize(520, 460)
	f:SetPoint("CENTER", 0, 40)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "ForeverTrackerPlusWhatsNew") end
	kit.solid(f, "BACKGROUND", C.window, 0.98):SetAllPoints()
	kit.border(f, C.edge, 2, "BORDER")
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(32)
	local barBg = bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	kit.gradient(barBg, C.titleTop, C.titleBottom)
	f.title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	local font = GameFontNormal and GameFontNormal:GetFont() or STANDARD_TEXT_FONT
	if font then f.title:SetFont(font, 16, "") end
	f.title:SetPoint("CENTER")
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -3, -4)

	-- the notes scroll (mouse wheel), between the title bar and the buttons
	local scroll = CreateFrame("ScrollFrame", nil, f)
	scroll:SetPoint("TOPLEFT", 22, -46)
	scroll:SetPoint("BOTTOMRIGHT", -22, 58)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(476, 10)
	scroll:SetScrollChild(child)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local max = self:GetVerticalScrollRange() or 0
		self:SetVerticalScroll(math.min(math.max((self:GetVerticalScroll() or 0) - delta * 40, 0), max))
	end)
	f.scroll, f.child, f.parts = scroll, child, {}
	local barLine = kit.solid(bar, "BORDER", C.titleLine or C.edge)
	barLine:SetPoint("BOTTOMLEFT"); barLine:SetPoint("BOTTOMRIGHT"); barLine:SetHeight(1)

	-- the pictures of a news page, made once a version; returns their height
	local pages = {}
	local function canvas(parent, w, h, draw)
		local c = CreateFrame("Frame", nil, parent)
		c:SetSize(w, h)
		c:SetFrameLevel((parent:GetFrameLevel() or 1) + 3)
		draw(c, T)
		return c
	end
	local function newsPage(v, page, k, width)
		local g = pages[v]
		if not g then
			g = CreateFrame("Frame", nil, child)
			g:SetPoint("TOPLEFT")
			pages[v] = g
			g.picture = T.picture(g)
			g.picture:SetPoint("TOPLEFT")
			g.card = CreateFrame("Frame", nil, g)
			g.card.edge = T.card(g.card) -- (sizes the rounded card)
			g.card:SetFrameLevel((g:GetFrameLevel() or 1) + 3)
			g.hero = canvas(g.card, 420, 116, page.hero)
			g.hero:SetPoint("CENTER")
			g.words = CreateFrame("Frame", nil, g) -- (above the picture's own frame)
			g.words:SetAllPoints()
			g.words:SetFrameLevel((g:GetFrameLevel() or 1) + 4)
			g.title = kit.text(g.words, "GameFontHighlightLarge", 1.5, C.gold)
			g.title:SetText(page.title)
			g.text = kit.text(g.words, "GameFontHighlight", 1.05, C.label)
			g.text:SetText(page.text)
			for _, fs in ipairs({ g.title, g.text }) do fs:SetJustifyH("LEFT"); fs:SetWordWrap(true) end
			g.line = kit.solid(g.words, "ARTWORK", C.edge)
			g.line:SetHeight(1)
			g.cards = {}
			for i, info in ipairs(page.cards) do
				local card = CreateFrame("Frame", nil, g)
				card.edge = T.card(card)
				if info.place then
					card.picture = T.picture(card)
					card.picture:SetPoint("TOPLEFT", 2, -2)
					card.picture:SetPoint("BOTTOMRIGHT", -2, 2)
				end
				card.info = info
				card.canvas = canvas(card, 200, 104, info.draw)
				card.canvas:SetPoint("CENTER")
				card.title = kit.text(g.words, "GameFontHighlightLarge", 1.1, C.headText or C.gold)
				card.title:SetText(info.title)
				card.sub = kit.text(g.words, "GameFontHighlight", 0.95, C.label)
				card.sub:SetText(info.text)
				for _, fs in ipairs({ card.title, card.sub }) do fs:SetJustifyH("LEFT"); fs:SetWordWrap(true) end
				g.cards[i] = card
			end
			if kit.refreshFonts then kit.refreshFonts() end
		end
		local pad = math.floor(24 * k)
		local inside = width - 2 * pad
		local top = math.floor(18 * k)
		local scale = inside / 420
		g.card:SetSize(inside, 116 * scale)
		g.card.edge(inside, 116 * scale)
		g.card:ClearAllPoints()
		g.card:SetPoint("TOPLEFT", pad, -top)
		g.hero:SetScale(scale)
		local y = top + 116 * scale + 34 * k
		local function words(fs, x, w)
			fs:SetWidth(w)
			fs:SetHeight(0)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", x, -y)
			return tonumber(fs:GetStringHeight()) or 14
		end
		y = y + words(g.title, pad, inside) + 4 * k
		y = y + words(g.text, pad, inside) + 12 * k
		g.picture:SetSize(width, y)
		g.picture:SetPlace(page.place)
		g.line:ClearAllPoints()
		g.line:SetPoint("TOPLEFT", 0, -y)
		g.line:SetWidth(width)
		y = y + 14 * k
		local gap = math.floor(18 * k)
		local cw = math.floor((inside - gap * (#g.cards - 1)) / #g.cards)
		local cy, lowest = y, y
		for i, card in ipairs(g.cards) do
			local x = pad + (i - 1) * (cw + gap)
			local ch = 104 * cw / 200
			y = cy
			card:SetSize(cw, ch)
			card.edge(cw, ch)
			card:ClearAllPoints()
			card:SetPoint("TOPLEFT", x, -y)
			if card.picture then card.picture:SetPlace(card.info.place) end
			card.canvas:SetScale(cw / 200)
			y = y + ch + 8 * k
			y = y + words(card.title, x, cw) + 2 * k
			y = y + words(card.sub, x, cw)
			lowest = math.max(lowest, y)
		end
		g:SetSize(width, lowest)
		g:Show()
		return lowest
	end

	f.ok = kit.makeButton(f, "Ok", 110, function()
		if db then db.whatsNewSeen = version() end
		f:Hide()
	end)
	if f.ok.setGold then f.ok.setGold(true) end
	f.ok:SetPoint("BOTTOMRIGHT", -20, 16)
	f.never = kit.makeButton(f, "Do not show me changes in future", 260, function()
		if db then db.whatsNewOff = true; db.whatsNewSeen = version() end
		if api.refreshConfig then pcall(api.refreshConfig) end
		f:Hide()
	end)
	f.never:SetPoint("BOTTOMLEFT", 20, 16)
	-- closed with the X or Escape: seen, as Ok
	f:SetScript("OnHide", function() if db then db.whatsNewSeen = version() end end)

	function f.fill(v, notes)
		f.title:SetText("|cffffd100Forever|r|cfff0cf86TrackerPlus|r  |cffb0a99cWhat's new in|r |cfff0c060" .. tostring(v or "") .. "|r")
		for _, p in ipairs(f.parts) do p:Hide() end
		for _, g in pairs(pages) do g:Hide() end
		local k = kit.ts and kit.ts() or 1
		-- a version with pictures: a taller window, its pictures from edge to edge
		local page = T and PAGES[v or ""] or nil
		local winW, winH, inset = 520, 460, 22
		if page then winW, winH, inset = 470 * k, 690 * k, 2 end
		f:SetSize(winW, winH)
		f:SetScale(math.min(1, math.max(((UIParent:GetHeight() or 768) - 20) / winH, 0.5)))
		scroll:ClearAllPoints()
		scroll:SetPoint("TOPLEFT", inset, page and -35 or -46)
		scroll:SetPoint("BOTTOMRIGHT", -inset, 58)
		local used, y, width, left = 0, 0, winW - 2 * inset, 0
		child:SetWidth(width)
		if page then
			local ok, height = pcall(newsPage, v, page, k, width)
			if ok then
				y, left = height + 16 * k, math.floor(24 * k)
			else -- the pictures failed: the plain list, whole
				geterrorhandler()(height)
				if pages[v] then pages[v]:Hide() end
				page, y, left = nil, 12, 20
			end
			width = width - 2 * left
		end
		local function part()
			used = used + 1
			local p = f.parts[used]
			if not p then
				p = CreateFrame("Frame", nil, child)
				p.icon = p:CreateTexture(nil, "ARTWORK")
				p.text = kit.text(p, "GameFontHighlight", 1.1, C.label)
				p.text:SetJustifyH("LEFT")
				p.text:SetJustifyV("TOP")
				p.text:SetWordWrap(true)
				f.parts[used] = p
			end
			p:Show()
			return p
		end
		local list = {}
		if page then -- the lines with a picture first, then the others; what is drawn above is not said twice
			for _, n in ipairs(notes or {}) do if n.icon then list[#list + 1] = n end end
			for _, n in ipairs(notes or {}) do if not (n.icon or n.drawn or n[1] == "p") then list[#list + 1] = n end end
		else list = notes or {} end
		-- new lines get the player's font and text size before they are measured
		if #f.parts < #list then
			for _ = 1, #list do part() end
			for _, p in ipairs(f.parts) do p:Hide() end
			used = 0
			if kit.refreshFonts then kit.refreshFonts() end
		end
		for _, n in ipairs(list) do
			local p = part()
			p.icon:Hide()
			if not p.line then
				p.line = kit.solid(p, "BORDER", C.panelEdge)
				p.line:SetPoint("TOPLEFT"); p.line:SetPoint("TOPRIGHT"); p.line:SetHeight(1)
			end
			p.line:SetShown(page ~= nil and n.icon ~= nil)
			local least = 0
			p.text:ClearAllPoints()
			if n[1] == "h" then
				y = y + (y > 0 and 14 or 0)
				p.icon:SetTexture(n[2])
				p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				p.icon:SetSize(22, 22)
				p.icon:ClearAllPoints()
				p.icon:SetPoint("TOPLEFT", 0, 0)
				p.icon:Show()
				p.text:SetPoint("TOPLEFT", 30, -3)
				p.text:SetWidth(width - 30)
				p.text:SetText("|cfff0c060" .. n[3] .. "|r") -- 3.2.6: theme gold
			elseif page and n.icon then
				least = 40 * k
				p.icon:SetTexture(ICON .. n.icon)
				p.icon:SetTexCoord(0, 1, 0, 1)
				p.icon:SetSize(26 * k, 26 * k)
				p.icon:ClearAllPoints()
				p.icon:SetPoint("LEFT", 0, 0)
				p.icon:Show()
				p.text:SetPoint("LEFT", 40 * k, 0)
				p.text:SetWidth(width - 40 * k)
				p.text:SetText(n[2])
			elseif n[1] == "b" then
				p.text:SetPoint("TOPLEFT", 14, 0)
				p.text:SetWidth(width - 14)
				p.text:SetText("|cfff0c060\226\128\162|r  " .. n[2])
			else
				p.text:SetPoint("TOPLEFT", 0, 0)
				p.text:SetWidth(width)
				p.text:SetText(n[2])
			end
			p.text:SetHeight(0)
			local h = math.max(n[1] == "h" and 24 or 0, math.ceil(tonumber(p.text:GetStringHeight()) or 14) + (n[1] == "h" and 3 or 0))
			if least > 0 then h = math.max(h + 14 * k, least) end
			p:ClearAllPoints()
			p:SetPoint("TOPLEFT", child, "TOPLEFT", left, -y)
			p:SetSize(width, h)
			y = y + h + 6
		end
		child:SetHeight(math.max(y, 10))
		scroll:SetVerticalScroll(0)
	end
	f:Hide()
	frame = f
	return f
end

-- force: /qt news (shows even when turned off or seen)
function api.showWhatsNew(force)
	local v = version()
	local notes = notesFor(v)
	if not notes then
		if force then DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r no notes for this version.") end
		return
	end
	if InCombatLockdown and InCombatLockdown() then
		local wait = CreateFrame("Frame")
		wait:RegisterEvent("PLAYER_REGEN_ENABLED")
		wait:SetScript("OnEvent", ftpTimed("Tracker/WhatsNew", function(self) self:UnregisterAllEvents(); api.showWhatsNew(force) end))
		return
	end
	if not frame and not build() then return end
	frame.fill(v, notes)
	frame:Show()
	if db then db.whatsNewRead = v end -- 3.2: read (the settings' What's new button stops glowing)
	if api.refreshConfig then pcall(api.refreshConfig) end
end

-- after an update: once, not on a fresh install, not while the setup window is open
function api.whatsNewDue()
	if not db then return false end
	local v = version()
	if not v then return false end
	if db.whatsNewSeen == nil and not db.setupDone then
		db.whatsNewSeen = v -- a fresh install: the setup shows everything
		db.whatsNewRead = v
		return false
	end
	if db.whatsNewSeen == v then return false end
	if db.whatsNewOff then db.whatsNewSeen = v return false end
	return notesFor(v) ~= nil
end
-- 3.2 (user): this version's notes not opened yet (the What's new button glows; Animations.lua animNewsGlow)
function api.whatsNewUnread()
	if not db then return false end
	local v = version()
	return v ~= nil and db.whatsNewRead ~= v and notesFor(v) ~= nil
end
local function showWhenFree()
	if not api.whatsNewDue() then return end
	local setup = rawget(_G, "ForeverTrackerPlusSetup")
	if setup and setup:IsShown() then
		if not setup.qtWhatsNewHooked then
			setup.qtWhatsNewHooked = true
			setup:HookScript("OnHide", function() C_Timer.After(0.5, showWhenFree) end)
		end
		return
	end
	api.showWhatsNew(false)
end
ns.onLogin[#ns.onLogin + 1] = function()
	-- the setup opens 4 s after login; this a little later, so it can wait for it
	C_Timer.After(6, showWhenFree)
end

if api.addSlash then api.addSlash("news", "what is new in this version", function() api.showWhatsNew(true) end) end

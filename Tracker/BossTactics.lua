-- ForeverTrackerPlus 3.2.6: boss tactics for the dungeon card and the loot journal (used with permission). Generated: do
-- not edit by hand. ns.bossTactics[boss name] = { notes = { text }, fight = how the fight starts, abil = { { id = spell
-- ID (nil: a mechanic with no spell), name, text = what it does, flags = { "Tank", "Healer", "Interruptible", ... } } } }
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
ns.bossTactics = {
	["Agathelos the Raging"] = {
		fight = "A ward closes his cave. Kill the two Death's Head Ward Keepers standing in front of it: the ward goes down when both are dead.",
		abil = {
			{ id = 8555, name = "Left for Dead", text = "Every 21 to 35 seconds he strikes a player other than his target, who falls as if dead and can neither attack nor cast. Moving ends it.", flags = { "Important" } },
			{ id = 8285, name = "Rampage", text = "Every 25 to 31 seconds: hits everyone near him and stuns them for 2.5 seconds.", flags = { "Tank", "Healer" } },
			{ id = 8269, name = "Enrage", text = "At 60% health, and again at 40%, he attacks 60% faster and hits harder for 2 minutes.", flags = { "Enrage", "Tank" } },
		},
	},
	["Aggem Thorncurse"] = {
		abil = {
			{ id = 8286, name = "Summon Boar Spirit", text = "Calls a Boar Spirit to fight beside him every 30 to 45 seconds (1.5-second cast). Kill each one before the next comes.", flags = { "Damage" } },
			{ id = 14900, name = "Chain Heal", text = "Below 75% health he heals himself, and the heal jumps to two allies near him (2.5-second cast). Interrupt it.", flags = { "Interruptible", "Important" } },
		},
	},
	["Aku'mai"] = {
		notes = { "The hydra at the end of the Deeps, and the hardest fight here: keep a steady tank and healer on it." },
		fight = "Once Twilight Lord Kelris is dead, light the four Fires of Aku'mai in his room, one after the other. Each one brings a wave of creatures. When all are dead, the door to Aku'mai opens.",
		abil = {
			{ id = 3815, name = "Poison Cloud", text = "Nature damage every 5 seconds for 45 seconds to everyone nearby.", flags = { "Poison", "Healer" } },
			{ id = 3490, name = "Frenzied Rage", text = "Below 30% health: bursts of attacks 75% faster, over and over.", flags = { "Enrage", "Tank" } },
		},
	},
	["Amethrax"] = {
		abil = {
			{ id = 1305867, name = "Geode Pulse", text = "Arcane damage to the whole raid, then more over time: heal through it. Each loop brings a pair of them close together: refill the raid's health in the gap.", flags = { "Damage", "Healer" } },
			{ id = 1304518, name = "Amethyst Attunement", text = "He spends 3 seconds drawing on the amethyst around him. His three Crystal Breakers come next, so get the tanks ready.", flags = { "Important" } },
			{ id = 1322304, name = "Crystal Breaker", text = "Three times a loop he punches the cone ahead of him, throwing back whatever it hits. With a wall at his back the tank goes nowhere; nobody else belongs in that cone.", flags = { "Tank", "Deadly" } },
			{ id = 1303673, name = "Jagged Wounds", text = "Each Crystal Breaker leaves its target 50% more open to the next for 15 seconds, stacking: pass him to the other tank after each punch.", flags = { "Tank" } },
			{ id = 1305127, name = "Amethyst Expulsion", text = "Another 3-second cast, right after the last Crystal Breaker, letting out what he drew in: a giant crystal now stands somewhere in the room.", flags = { "Important" } },
			{ id = 1306262, name = "Unstable Amethyst", text = "Arcane damage each second to anyone close to the giant crystal.", flags = { "Damage" } },
		},
	},
	["Amnennar the Coldbringer"] = {
		abil = {
			{ id = 12642, name = "Summon Frost Spectres", text = "Calls three Frost Spectres into the fight, twice per fight. Kill them quickly.", flags = { "Important" } },
		},
	},
	["Anara Chillwind"] = {
		abil = {
			{ id = 1271351, name = "Lunar Mark", text = "Arcane damage on five players until the mark is removed; once dispelled, it leaves a collapsing star where they stand. Carry it to the room's edge before anyone dispels you.", flags = { "Magic", "Damage", "Important" } },
			{ id = 1271352, name = "Umbral Mark", text = "Shadow damage on three players until the mark is removed; once dispelled, it leaves a void where they stand that drags in anyone near it. Get 20 yards or more from everyone before you are dispelled.", flags = { "Magic", "Damage", "Important" } },
			{ id = 1270650, name = "Lunar Fire", text = "Cast at the tank over 1.5 seconds: Arcane damage at once and through the next 20 seconds, then a blast on all players near the tank as it ends. The other tank taunts, and the marked one leaves the group before the blast.", flags = { "Tank", "Magic", "Important" } },
			{ id = 1270651, name = "Umbral Fire", text = "Cast at the tank over 1.5 seconds: Shadow damage at once and through the next 20 seconds, then a blast on all players near the tank as it ends. The other tank taunts, and the marked one leaves the group before the blast.", flags = { "Tank", "Magic", "Important" } },
			{ id = 1286114, name = "Starfall", text = "Stars fall on players' spots after 2.5 seconds. Keep a few yards between players, and everyone sidesteps the same way at once.", flags = { "Damage" } },
			{ id = 1271632, name = "Astral Bulwark", text = "After a 2-second cast, physical hits on her are absorbed for up to a minute, burning her mana in their place. Spells still hurt her; physical attacks are wasted.", flags = { "Important" } },
			{ id = 1288388, name = "Lunar Cascade", text = "Three stars crash down where she stands, dealing Arcane damage and knocking back those nearby. Heal the raid to full beforehand.", flags = { "Damage" } },
			{ id = 1293989, name = "Singularity", text = "A gravity well at her spot pulls everyone in and deals Shadow damage: move against the pull.", flags = { "Deadly" } },
			{ id = 1271414, name = "Collapsing Star", text = "What a dispelled Lunar Mark leaves: Arcane damage and a slow for those inside. Step out.", flags = { "Damage" } },
			{ id = 1294928, name = "Gravity Well", text = "The singularity's pull deals Shadow damage. As soon as she begins casting it, move away from her.", flags = { "Deadly" } },
		},
	},
	["Ancient of Decay"] = {
		abil = {
			{ id = 1258277, name = "Putrid Strike", text = "A heavy blow on his tank, on top of his normal swings.", flags = { "Tank" } },
			{ id = 1315237, name = "Breath of Decay", text = "Nature damage to everyone near him, and for 30 seconds after, Nature hits them harder. The tanks trade him each time it lands on one of them.", flags = { "Tank", "Damage", "Healer" } },
			{ id = 1258572, name = "Rotting Breath", text = "Nature damage to anyone in front of him, who also gets less healing for 30 seconds. Only his tank should be standing there.", flags = { "Tank", "Healer" } },
			{ id = 1258971, name = "Mycosis", text = "Nature damage each second until someone cures this disease, and curing it leaves a fungus patch on that spot. Step out to the border of the clean area, well away from the boss, before you ask for a cure. Druids can't remove it; priests, paladins and shamans can. Treading on a patch gives you the disease too.", flags = { "Disease", "Deadly", "Important" } },
			{ id = 1315458, name = "Spore Explosion", text = "A fungus patch starts a 5-second cast, then bursts on everyone beside it: move away from it.", flags = { "Damage" } },
			{ id = 1258973, name = "Putrefaction", text = "Lasts 8 seconds after its 3-second cast. Everyone moves as one to fresh ground, the tanks bringing the boss along.", flags = { "Important" } },
			{ id = 1258041, name = "Marked for Detonation", text = "It fixes on one player.", flags = { "Important" } },
		},
	},
	["Antu'sul"] = {
		abil = {
			{ id = 11894, name = "Antu'sul's Minion", text = "Calls Servants of Antu'sul, basilisks that join the fight." },
		},
	},
	["Arcane Anomaly"] = {
		notes = { "Focal Blast: after a 3-second cast, a beam sweeps around the room, turning counterclockwise, for 6 seconds. Get out of its path as the cast starts: it kills.", "Stay on the platform: small adds wait at the room's edge." },
		abil = {
			{ id = 1241501, name = "Focal Blast", text = "After a 3-second cast, a beam comes out in front of it for 6 seconds and hits four times a second. Get out of its path as soon as the cast starts.", flags = { "Deadly", "Important" } },
			{ id = 1240682, name = "Arcane Bolt", text = "Its attack on the tank between the beams, a 1.5-second cast.", flags = { "Tank" } },
		},
	},
	["Arcanic Enigma"] = {
		notes = { "Two Mana Phantoms fight beside him: kill them first, their Mana Burn drains whoever they target.", "Manamorph takes a player out of the fight for 8 seconds: dispel it. His Silence hits those close to him, so healers keep their distance.", "He keeps calling Arcane Manalings: cleave them down." },
		abil = {
			{ id = 1240869, name = "Manamorph", text = "Turns a player into an animal for 8 seconds. It is magic: dispel it.", flags = { "Magic", "Important" } },
			{ id = 8988, name = "Silence", text = "Silences for 10 seconds. Healers, keep your distance from it.", flags = { "Healer" } },
			{ id = 1304455, name = "Summon Manaling", text = "It keeps calling small Arcane Manalings. Kill them with area damage.", flags = { "Damage" } },
		},
	},
	["Arcanist Doan"] = {
		notes = { "His Arcane Explosion hits everyone close to him, and Detonation hits harder still: keep your distance when he readies it." },
		abil = {
			{ id = 9435, name = "Detonation", text = "At half health he shuts himself in an Arcane Bubble for 8 seconds and casts it (5-second cast): heavy Fire damage to everyone within 30 yards. Get out of range before it goes off, then come back.", flags = { "Deadly", "Important" } },
			{ id = 9438, name = "Arcane Bubble", text = "At half health he becomes immune to all attacks and spells for 8 seconds, while he casts Detonation.", flags = { "Important" } },
			{ id = 13323, name = "Polymorph", text = "Turns a player other than his target into a sheep for up to 20 seconds (1.5-second cast). Interrupt it, or dispel it from the player.", flags = { "Interruptible", "Magic" } },
			{ id = 8988, name = "Silence", text = "Silences everyone within 15 yards for 10 seconds (1.5-second cast). Healers, stand further back.", flags = { "Healer", "Interruptible" } },
			{ id = 9433, name = "Arcane Explosion", text = "Every few seconds, Arcane damage to everyone within 10 yards. Ranged players, keep your distance.", flags = { "Damage" } },
		},
	},
	["Archaedas"] = {
		abil = {
			{ id = 10252, name = "Awaken Earthen Guardians", text = "Wakes the small Earthen Guardians to fight for him.", flags = { "Damage" } },
			{ id = 10258, name = "Awaken Vault Warder", text = "As his health drops, he wakes the elite Vault Warders to join the fight.", flags = { "Damage", "Important" } },
		},
	},
	["Archmage Arugal"] = {
		notes = { "Waits at the top of the keep. When Fenrus the Devourer dies, he appears for a moment to call four Voidwalkers.", "Arugal's Curse turns a player into a worgen who attacks their own group." },
		abil = {
			{ id = 7588, name = "Void Bolt", text = "A 3-second Shadow bolt on the tank, over and over. Interrupt it.", flags = { "Interruptible" } },
			{ id = 7621, name = "Arugal's Curse", text = "Turns a player other than the tank into a Shadowfang Glutton that fights for him for 10 seconds. Remove the curse.", flags = { "Curse", "Important" } },
			{ id = 7587, name = "Shadow Port", text = "He teleports between his ledge, the upper ledge and the stairs.", flags = { "Important" } },
			{ id = 7803, name = "Thundershock", text = "When the tank reaches him: Nature damage and a 5-second stun around him.", flags = { "Tank" } },
		},
	},
	["Arugal's Voidwalker"] = {
		notes = { "Four of them come after Fenrus the Devourer dies: Arugal appears for a moment and calls them." },
		fight = "Four of them come after Fenrus the Devourer dies: Arugal appears for a moment and calls them.",
		abil = {
			{ id = 7154, name = "Dark Offering", text = "Heals another voidwalker. Bring them down one at a time.", flags = { "Damage" } },
		},
	},
	["Atrexis the Grave Knight"] = {
		notes = { "At the ritual circle in the sewers, with Kirin Tor Necromancers around him.", "Raises skeletons through the fight: kill them, and give the tank time to build threat before using area damage.", "A test of the tank: he hits hard, disarms, and his Unholy Frenzy speeds his attacks by 75% for 20 seconds. Purge or dispel the frenzy, and tanks should bring a shield." },
		fight = "He stands at a ritual circle in the sewers, with Kirin Tor Necromancers around him.",
		abil = {
			{ id = 1303264, name = "Unholy Frenzy", text = "He speeds up his attacks by 75% for 20 seconds. It is magic: a shaman's Purge or a priest's Dispel Magic takes it off him.", flags = { "Tank", "Magic" } },
			{ id = 3391, name = "Thrash", text = "Now and then he swings twice more at once, and Strike adds damage to his next hit: the tank takes heavy blows.", flags = { "Tank" } },
			{ id = 1303266, name = "Raise Dead", text = "Skeletons keep rising around the circle during the fight. They are weak: kill them as they come.", flags = { "Damage" } },
			{ id = 6713, name = "Disarm", text = "He takes the tank's weapon away for about 6 seconds.", flags = { "Tank" } },
		},
	},
	["Azshir the Sleepless"] = {
		fight = "About one run in three, one of the graveyard's three rares stands at one of the six places on the map: Azshir the Sleepless, Fallen Champion or Ironspine.",
		abil = {
			{ id = 5137, name = "Call of the Grave", text = "After 60 seconds, Shadow damage to the player (2-second cast). A mage or a druid can remove it before then.", flags = { "Curse" } },
			{ id = 7399, name = "Terrify", text = "Makes a player flee in fear for 4 seconds.", flags = { "Magic" } },
			{ id = 9373, name = "Soul Siphon", text = "Below half health he drains a player and the player nearest to them for 12 seconds, and heals himself.", flags = { "Healer" } },
		},
	},
	["Balnazzar"] = {
		abil = {
			{ id = 17288, name = "Balnazzar Transform", text = "Dathrohan reveals himself as the dreadlord Balnazzar and restores his health." },
			{ id = 17399, name = "Shadow Shock", text = "Instant Shadow damage. Keep your distance from him if you can." },
		},
	},
	["Baron Aquanis"] = {
		fight = "Click the Fathom Stone in the water: he rises from it.",
		abil = {
			{ id = 15043, name = "Frostbolt", text = "He keeps his distance to cast it: Frost damage and a slow.", flags = { "Interruptible", "Magic" } },
			{ id = 15531, name = "Frost Nova", text = "Roots everyone near him for up to 8 seconds.", flags = { "Magic" } },
		},
	},
	["Baron Silverlaine"] = {
		abil = {
			{ id = 7068, name = "Veil of Shadow", text = "Curses a player: healing on them is 75% weaker for 15 seconds. Remove it, above all from the tank.", flags = { "Curse", "Healer" } },
		},
	},
	["Bazil Thredd"] = {
		notes = { "The ringleader of the uprising, found in one of three places." },
		abil = {
			{ id = 7964, name = "Smoke Bomb", text = "Stuns everyone near him for 4 seconds.", flags = { "Important" } },
			{ id = 9128, name = "Battle Shout", text = "More attack power for him and his allies for 2 minutes." },
		},
	},
	["Bazzalan"] = {
		notes = { "A satyr on the walkway above Jergosh's chamber." },
		abil = {
			{ id = 744, name = "Poison", text = "His blows poison: Nature damage over time. Cure it if you can.", flags = { "Poison" } },
			{ id = 14873, name = "Sinister Strike", text = "Extra damage on the tank every 5 to 15 seconds.", flags = { "Tank" } },
		},
	},
	["Bjork"] = {
		notes = { "He knocks players back: clear the packs around him first, or you land in one.", "Anti-Magic Shield guards him against spells for a while, and he hits hard: keep the tank topped up." },
		abil = {
			{ id = 1301635, name = "Anti-Magic Shield", text = "Shields himself against spells for a while.", flags = { "Magic" } },
		},
	},
	["Blackmaw Behemoth"] = {
		notes = { "A huge dire furbolg. Clawbert, a furbolg shaman, fights beside it and keeps healing it: kill him first.", "When Clawbert dies, the Behemoth heals and enrages." },
	},
	["Blazeroar"] = {
		notes = { "The last boss: Zarla Ober, one of the prisoners, fights first with Fireball and Flamestrike. At about 30% health she shows her true form and is fought again at full health as the dragon Blazeroar. Fire did nothing to her in the first fights, so fire casters should switch to frost.", "As the dragon: Flame Breath hits the tank very hard, Searing Scales burns the whole group, and a fear sends everyone but the tank running (a Tremor Totem helps).", "After the fight, look for the note about King Varian Wrynn, past her: both sides' quests about the King need you to read it." },
		abil = {
			{ id = 1271593, name = "Fear", text = "Sends everyone but the tank running in fear for about 4 seconds." },
			{ id = 1275847, name = "Reveal Form", text = "A 2-second cast: she drops her disguise and becomes the dragon, healed to full health.", flags = { "Important" } },
		},
	},
	["Blind Hunter"] = {
		fight = "A rare bat, not there on every run. When it is, it waits in a small recess in the wall of the bat cave near Charlga Razorflank.",
	},
	["Bloodmage Thalnos"] = {
		abil = {
			{ id = 8814, name = "Flame Spike", text = "A pillar of flame where a player stands (3-second cast): Fire damage, then more every 3 seconds for 9 seconds. Step out of it.", flags = { "Damage" } },
			{ id = 12470, name = "Fire Nova", text = "Fire damage to everyone within 10 yards of him.", flags = { "Damage" } },
			{ id = 8053, name = "Flame Shock", text = "Fire damage to a player, then more every 3 seconds for 12 seconds. A Magic dispel removes it.", flags = { "Magic" } },
			{ id = 9613, name = "Shadow Bolt", text = "He keeps his distance to cast it. Interrupt it.", flags = { "Interruptible" } },
		},
	},
	["Bolt"] = {
		notes = { "A lightning raptor. It takes no Nature damage.", "Don't stand close together: Chain Lightning jumps from player to player.", "Players say Bolt's Charged Eyeball, the trinket it drops, does three times the damage to dinosaurs." },
		abil = {
			{ id = 15588, name = "Thunderclap", text = "Nature damage to everyone near it, then attacks 33% slower and movement 40% slower for 10 seconds.", flags = { "Healer" } },
			{ id = 1310513, name = "Chain Lightning", text = "Lightning that jumps between up to 4 players.", flags = { "Healer" } },
		},
	},
	["Bonesnout the Unbroken"] = {
		notes = { "An undead boar guarded by four Legashi Ritualists. Each one still alive makes Bonesnout take a quarter less damage, so while all four stand it can't be hurt: kill them first.", "Drops the Tusks of the Unbroken for Claws That Rend, Tusks that Gore." },
	},
	["Bossman Toof"] = {
		notes = { "A series of add waves comes at you as you make your way to him. Bossman Toof himself is a warrior, with Mortal Strike, Thunderclap and Demoralizing Shout.", "Two Krol'dok Shamans and two Krol'dok Brutes fight beside him. The shamans cast Lightning Bolt and put Bloodlust on him: purge it if you can." },
	},
	["Bruegal Ironknuckle"] = {
		notes = { "A rare spawn with two possible locations: not every run meets him." },
	},
	["Cannon Master Willey"] = {
		abil = {
			{ id = 17279, name = "Summon Crimson Rifleman", text = "Calls Crimson Riflemen to shoot at the group." },
		},
	},
	["Captain Dreadrise"] = {
		notes = { "Captain of the Saltseer pirates whose ship crashed into the city. His crew, three Saltseer Murderers and a Manhunter, fights beside him, and he joins a few seconds in: kill them first.", "He traps a player in a drowning bubble: break it fast. Interrupt Waterbolt Volley.", "A glowing pearl after the fight opens the way on." },
		abil = {
			{ id = 1282842, name = "Embrine", text = "Traps a random player near him in a bubble of water: they can't move or act, and slowly drown.", flags = { "Important" } },
			{ id = 1282860, name = "Waterbolt Volley", text = "A 3-second cast: Frost damage to everyone near him.", flags = { "Interruptible", "Healer" } },
		},
	},
	["Captain Greenskin"] = {
		notes = { "Holds the top of the ship with two of his crew." },
		abil = {
			{ id = 5208, name = "Poisoned Harpoon", text = "A 2-second cast: a hit, then Nature damage for a minute. Cure the poison.", flags = { "Poison", "Interruptible" } },
			{ id = 5532, name = "Cleave", text = "Hits his target and the player nearest to it.", flags = { "Tank" } },
		},
	},
	["Captain Kromcrush"] = {
		abil = {
			{ id = 22860, name = "Call Reavers", text = "At half health he calls reavers to fight beside him.", flags = { "Important" } },
		},
	},
	["Celebras the Cursed"] = {
		abil = {
			{ id = 21968, name = "Corrupt Forces of Nature", text = "He keeps calling in helpers during the fight; kill him first, then the helpers." },
		},
	},
	["Charlga Razorflank"] = {
		notes = { "The Kraul's leader, at the end of the thorn maze." },
		abil = {
			{ id = 8292, name = "Chain Bolt", text = "She keeps her distance and casts it again and again: lightning that jumps to up to 3 players (2.5-second cast). Interrupt it.", flags = { "Interruptible" } },
			{ id = 8361, name = "Purity", text = "Every 9 to 15 seconds she is immune to all attacks and spells for 2 seconds.", flags = { "Important" } },
			{ id = 6077, name = "Renew", text = "Heals a wounded ally, or herself, over 15 seconds. A priest or a shaman can remove it.", flags = { "Magic" } },
		},
	},
	["Chillhowl"] = {
		fight = "He is fought on the move, all over the cavern: clear its ice elementals first, the ones by the walls too, or they join in.",
		abil = {
			{ id = 1302987, name = "Stalagmite Upheaval", text = "A stalagmite bursts up under a player and hits everyone within 5 yards of them: spread out.", flags = { "Damage", "Healer" } },
			{ id = 1302623, name = "Rime Slam", text = "His Frost strike on the tank, adding a Bitter Cold each time. Frost resistance is worth most on the tanks.", flags = { "Tank" } },
			{ id = 1302609, name = "Bitter Cold", text = "Rime Slam hits 2% harder per stack, and the stacks never fade. Trade him between two tanks at 8 to 10 stacks, and keep cooldowns for the top of each turn.", flags = { "Tank", "Important" } },
			{ id = 1302770, name = "Snowlder Toss", text = "He hurls a snow boulder where a player stands: Frost damage and a knockback within 5 yards of it. Its shadow marks the spot: move off it before it lands.", flags = { "Damage" } },
			{ id = 1302882, name = "Frigid Squall", text = "Ten seconds of being reeled in toward him, inside his Blizzard. Walk against the pull from the first second, tanks with everyone else, and wait out of reach until it stops.", flags = { "Important", "Deadly" } },
			{ id = 1311628, name = "Blizzard", text = "His storm for as long as Frigid Squall lasts, ticking Frost every 2 seconds on anyone caught inside.", flags = { "Damage" } },
			{ id = 1304936, name = "Furious Smash", text = "Frost on all within 20 yards of where he lands. The leap comes as each Frigid Squall ends, so walking out for the squall should leave you beyond that already.", flags = { "Damage", "Important" } },
			{ id = 1305338, name = "Snowdrift", text = "Snow churned up where he lands, hurting whoever is on it with Frost every 2 seconds, and it lingers. Settle on one direction around the cavern before you start; the tank walks him off each patch that way.", flags = { "Tank", "Damage" } },
		},
	},
	["Cho'Rush the Observer"] = {
		fight = "Each fight he takes one of three sets of spells, at random: a priest's, a shaman's or a mage's.",
	},
	["Cinder"] = {
		notes = { "A fire raptor. Fire Resistance helps against the heat around it.", "Stay clear of a player Conflagration sets on fire: the flames burn the allies near them. When it lands on the tank, Cinder turns on someone else for a few seconds." },
		abil = {
			{ id = 1310267, name = "Radiating Heat", text = "Fire damage every 2 seconds to everyone within 7 yards of it.", flags = { "Healer" } },
			{ id = 1310512, name = "Conflagration", text = "Sets a player on fire for 4 seconds: Fire damage, and they run in panic. While they burn, the flames hurt their allies near them.", flags = { "Important" } },
		},
	},
	["Commander Springvale"] = {
		notes = { "A fallen paladin who heals himself and shields himself from harm." },
		abil = {
			{ id = 1026, name = "Holy Light", text = "Heals himself or an ally (2.5-second cast). Interrupt it.", flags = { "Interruptible" } },
			{ id = 642, name = "Divine Shield", text = "Makes him immune to all damage and spells for 10 seconds.", flags = { "Important" } },
			{ id = 5588, name = "Hammer of Justice", text = "Stuns a player for 4 seconds.", flags = { "Magic" } },
		},
	},
	["Cookie"] = {
		notes = { "The ship's cook, found aboard the juggernaut." },
		abil = {
			{ id = 6306, name = "Acid Splash", text = "Nature damage every 5 seconds for 30 seconds to everyone near him.", flags = { "Healer" } },
			{ id = 5174, name = "Cookie's Cooking", text = "Below half health he heals himself (2-second cast). Interrupt it.", flags = { "Interruptible" } },
		},
	},
	["Council of Thorns"] = {
		fight = "Each of the four druids needs its own tank, and they must stay 20 yards or more apart: close together they boost each other through their auras and hit much harder. All four draw on a single health pool.",
		abil = {
			{ id = 1289128, name = "Barkskin", text = "For 30 seconds, damage on that druid is cut by 75%. Their health is one pool, so move to a different druid.", flags = { "Important" } },
			{ id = 1289135, name = "Lunar Guidance", text = "Druids closer than 20 yards to one another deal more damage: keep them apart.", flags = { "Important" } },
			{ id = 1289139, name = "Savage Guidance", text = "Druids closer than 20 yards to one another take less damage: keep them apart.", flags = { "Important" } },
			{ id = 1288558, name = "Enfeeble", text = "After 10 seconds this curse bursts for Shadow damage and weakens the player's damage: mages and druids decurse before it does.", flags = { "Curse" } },
			{ id = 1288559, name = "Bloom", text = "Poison ticking Nature damage each second for 30 seconds: cure it right away.", flags = { "Poison" } },
			{ id = 1279523, name = "Remove Protection", text = "Players can strip a member's warding magic.", flags = { "Important" } },
			{ id = 1286050, name = "Crystallize", text = "Frozen in ice, they take more Fire damage.", flags = { "Important" } },
		},
	},
	["Crowd Pummeler 9-60"] = {
		abil = {
			{ id = 10887, name = "Crowd Pummel", text = "Hits everyone near it and interrupts their spells. Casters and healers, keep your distance.", flags = { "Important" } },
			{ id = 8374, name = "Arcing Smash", text = "Hits everyone in a cone in front of it.", flags = { "Tank" } },
			{ id = 5568, name = "Trample", text = "Hits everyone standing close." },
		},
	},
	["Crystal Fang"] = {
		abil = {
			{ id = 16416, name = "Summon Spire Spiderling", text = "When she dies, she bursts into four Spire Spiderlings.", flags = { "Important" } },
		},
	},
	["Dark Iron Ambassador"] = {
		abil = {
			{ id = 10870, name = "Summon Burning Servant", text = "Calls two Burning Servants at the start of the fight.", flags = { "Damage" } },
			{ id = 9053, name = "Fireball", text = "He keeps his distance to cast it. Interrupt it.", flags = { "Interruptible" } },
			{ id = 184, name = "Fire Shield II", text = "Fire damage to everyone near him for a minute. A priest or a shaman can remove it.", flags = { "Magic" } },
		},
	},
	["Death Speaker Jargba"] = {
		abil = {
			{ id = 14515, name = "Dominate Mind", text = "Takes control of a player other than his target for 15 seconds (2-second cast). Interrupt it, or dispel it from the player.", flags = { "Important", "Interruptible", "Magic" } },
			{ id = 9613, name = "Shadow Bolt", text = "He keeps his distance to cast it. Interrupt it.", flags = { "Interruptible" } },
		},
	},
	["Deathless Marrow"] = {
		notes = { "Deathless Guardians, Sorcerers and Watchers keep coming while it lives. Each one killed makes the boss take 20% more damage, so kill them as they come, the Guardians first (they stun). It has a lot of health.", "Drops the Ancient Gurubashi Idol, for the Horde's Ancient Gurubashi Idol and the Alliance's Ancient Gurubashi Secrets." },
		abil = {
			{ id = 1283034, name = "Bloodbolt", text = "A 3-second cast that hits every player.", flags = { "Healer", "Interruptible" } },
			{ id = 1283027, name = "Poisoned Blood", text = "Stacks on the Marrow: each stack makes it take more damage from everything. Up to 6 were seen.", flags = { "Damage" } },
		},
	},
	["Deathsworn Captain"] = {
		notes = { "A rare spawn: not every run meets him." },
		abil = {
			{ id = 15496, name = "Cleave", text = "Hits his target and the player nearest to it.", flags = { "Tank" } },
			{ id = 9080, name = "Hamstring", text = "Slows his target's movement for 10 seconds.", flags = { "Tank" } },
		},
	},
	["Del'lynar Songwood"] = {
		notes = { "Needs Honored with The Watchers before it can be fought. The raid's trash raises it to Friendly; the first five bosses and the Unsullied Owl Statuettes do the rest. The key: those five bosses' Corrupted shards make a Corrupted Gemstone, which starts Secret of the Barrow Deeps. With an Intricate Filigree, sold by Nelanna Keeneye at Honored, it becomes the Brooch of the Wardens, which opens the way to the last bosses." },
		abil = {
			{ id = 1297898, name = "Inexorable Advance", text = "His images flank him, then he teleports across his prison firing blasts of Arcane damage.", flags = { "Damage" } },
			{ id = 1297904, name = "Overflowing Mana", text = "He and his images leave pools of arcane essence behind: step out of them.", flags = { "Damage" } },
		},
	},
	["Dextren Ward"] = {
		notes = { "His shout sends nearby players fleeing in fear.", "The prison is tight: a fleeing player can easily run into another cell block and bring it along." },
	},
	["Direhorn Matriarch"] = {
		notes = { "A great direhorn at the east end of the terrace, past the lake.", "Keep everyone at her sides: Tail Lash hits the players behind her, and she charges at players who stand far off. Puncture stacks on the tank and bleeds, so the tank needs more healing as the fight goes on.", "Optional." },
		abil = {
			{ id = 1287872, name = "Tail Lash", text = "Sweeps her tail at the players behind her.", flags = { "Damage" } },
			{ id = 1287876, name = "Trihorn Charge", text = "Charges a player standing away from her: damage and a knockback.", flags = { "Important" } },
			{ id = 1287886, name = "Puncture", text = "Gores the tank: each Puncture after it hurts 10% more, stacking, for 30 seconds.", flags = { "Tank", "Bleed" } },
		},
	},
	["Doctor Theolen Krastinov"] = {
		abil = {
			{ id = 8269, name = "Enrage", text = "Below half health he enrages: faster, harder hits.", flags = { "Tank", "Enrage" } },
		},
	},
	["Dreamscythe"] = {
		notes = { "Appears in the pit with Weaver once Jammal'an is dead. The two fight together." },
	},
	["Durgen Dirgehammer"] = {
		notes = { "At low health he fears the whole group: clear the room first, and bring a way to break fear.", "After the fight, open the room's vaults: about 24 Dwarven Heirlooms for Important Heirlooms, and the stone tablet that starts The Treaty of Understanding." },
	},
	["Dustwraith"] = {
		abil = {
			{ id = 12251, name = "Virulent Poison", text = "A poison that deals Nature damage every few seconds.", flags = { "Poison" } },
		},
	},
	["Earthcaller Halmgar"] = {
		abil = {
			{ id = 8270, name = "Summon Earth Rumbler", text = "A Stone Rumbler stands with him and fights at his side.", flags = { "Damage" } },
			{ id = 9532, name = "Lightning Bolt", text = "He keeps his distance to cast it. Interrupt it.", flags = { "Interruptible" } },
		},
	},
	["Edwin VanCleef"] = {
		notes = { "Waits in the captain's cabin at the top of the ship.", "Stuns, and calls his guards in when his health runs low." },
		abil = {
			{ id = 3391, name = "Thrash", text = "Now and then two extra attacks: heavy hits on the tank.", flags = { "Tank" } },
			{ id = 5200, name = "VanCleef's Allies", text = "Two Defias Blackguards fight beside him from the pull. At half health he calls two more, once.", flags = { "Important" } },
		},
	},
	["Elder Minderel"] = {
		abil = {
			{ id = 1288447, name = "Debilitate", text = "He drains Ala'ro, already wounded at the pull: healers bring Ala'ro to full health.", flags = { "Healer", "Important" } },
			{ id = 1288548, name = "Thorns Aura", text = "He takes almost no damage and reflects it until Ala'ro is at full health: don't attack him before then.", flags = { "Important" } },
			{ id = 1289916, name = "Cyclone", text = "Over 2 seconds he sends a cyclone along his facing, and it returns to him. A player caught by it is tossed up, stunned for 6 seconds and receives less healing: keep an eye on where he faces and leave its path.", flags = { "Important" } },
			{ id = 1331079, name = "Moonfire", text = "Arcane damage, then more over 12 seconds, spread over the raid: heal through it.", flags = { "Healer" } },
			{ id = 1288561, name = "Faerie Fire", text = "For 25 seconds the tank has less armor and lower resistances; tanks trade.", flags = { "Tank" } },
			{ id = 1288558, name = "Enfeeble", text = "After 10 seconds this curse bursts for Shadow damage and weakens the player's damage: mages and druids decurse before it does.", flags = { "Curse" } },
			{ id = 1288559, name = "Bloom", text = "Poison ticking Nature damage each second for 30 seconds: cure it right away.", flags = { "Poison" } },
			{ id = 1288560, name = "Wither", text = "For 10 seconds this disease makes the player 30% slower to move, attack and cast. Cure the tanks first, then anyone who must step out of a cyclone.", flags = { "Disease" } },
			{ id = 1293889, name = "Crystallize", text = "Locked in ice for 10 seconds, he is open to extra Fire damage: hold cooldowns, Fire ones above all, for this window.", flags = { "Important" } },
			{ id = 1306794, name = "Lunar Rage", text = "A 5-second cast: Arcane damage around her, then a Magic burn over time. Melee step away from her until it ends.", flags = { "Damage" } },
			{ id = 1288471, name = "Glaive", text = "A Huntress throws a glaive at a player, and it bounces to others nearby.", flags = { "Damage" } },
			{ id = 1288490, name = "Lucent Beam", text = "After a 1-second cast a beam of light stays on the ground for 20 seconds: Arcane damage to anyone it touches, then more every 3 seconds. Step out of it at once.", flags = { "Magic", "Damage" } },
			{ id = 1331089, name = "Berserk", text = "For 10 seconds a bear swings much faster and far harder. Tranquilizing Shot takes it off.", flags = { "Enrage", "Tank" } },
			{ id = 1307882, name = "Debilitate", text = "The Druids of the Talon drain Ala'ro too, with Nature damage every 3 seconds: kill them fast, or it undoes your healing.", flags = { "Healer", "Important" } },
		},
	},
	["Elder Shaman Bloodmane"] = {
		notes = { "The clan's elder shaman, a caster: bring interrupts.", "Carries the Blackmaw Ritual Totem for Blackmaw Magic, and the Reliquary of Tyr for paladins." },
	},
	["Elder Tangleclaw"] = {
		abil = {
			{ id = 1302131, name = "Chain Lightning", text = "It jumps between players standing close: spread out, ranged 5 yards apart.", flags = { "Damage" } },
			{ id = 1298801, name = "Summon Totem", text = "Two of his four totems at a time. Single-target damage only: area damage is wasted here.", flags = { "Important" } },
			{ id = 1298920, name = "Flame Nova", text = "Fire damage to the whole raid every 3 seconds while the totem stands.", flags = { "Damage", "Healer" } },
			{ id = 1298921, name = "Kindling Flame", text = "Every pulse adds 20% to the next, stacking, so a totem left up soon outpaces the healers.", flags = { "Healer" } },
			{ id = 1299004, name = "Furious Assault", text = "Each of his hits on the tank makes him attack 10% faster, stacking, until the Wind Totem dies.", flags = { "Tank" } },
			{ id = 1301177, name = "Crushing Waters", text = "A water bubble around one player, who can do nothing inside it and takes Nature damage every 1.5 seconds. Only breaking the bubble lets them out, so name one ranged player to break them, healers first.", flags = { "Healer", "Important" } },
			{ id = 1299020, name = "Call of the Earth", text = "Four small earth elementals, and one more every 5 seconds until the totem breaks. Leave them alone: they are weak.", flags = { "Damage" } },
			{ id = 1302496, name = "Totemic Resurgence", text = "Any totem he lacks is summoned, and the ones standing are made whole again: four at once. Spend your cooldowns here, and keep the usual order.", flags = { "Important", "Deadly" } },
		},
	},
	["Electrocutioner 6000"] = {
		abil = {
			{ id = 11082, name = "Megavolt", text = "Nature damage in a cone in front of it (2-second cast). Only the tank in front.", flags = { "Interruptible" } },
			{ id = 11085, name = "Chain Bolt", text = "Lightning that jumps to nearby players (2.5-second cast). Interrupt it.", flags = { "Interruptible" } },
		},
	},
	["Faldrim Anvilmar"] = {
		notes = { "Curses and diseases: bring a way to remove them. Otherwise an easy fight; clear the room before the pull." },
	},
	["Fallen Champion"] = {
		fight = "About one run in three, one of the graveyard's three rares stands at one of the six places on the map: Azshir the Sleepless, Fallen Champion or Ironspine.",
		abil = {
			{ id = 15496, name = "Cleave", text = "Hits his target and the player nearest to it.", flags = { "Tank" } },
			{ id = 7160, name = "Execute", text = "Strikes hard at a target down to 20% health or less. Keep the tank above it.", flags = { "Tank", "Healer" } },
		},
	},
	["Fel Ancient"] = {
		notes = { "He waits behind a barrier in the middle of the city. Kill the Suffused Treants in front of it, then speak to Magus Fansy Goodbringer, just south of the barrier, to bring it down.", "Entangle roots up to two players near him and hurts them: dispel it. Fel Timbers leaves poisonous pools: anyone rooted in one needs Blessing of Freedom or Escape Artist." },
		fight = "He waits behind a magic barrier in the middle of the city, with Suffused Treants in front of it. Kill the treants, then talk to Magus Fansy Goodbringer, just south of the barrier: he brings it down.",
		abil = {
			{ id = 1240692, name = "Fel Timbers", text = "Vines run to a player and hit everyone within 5 yards of them, then leave poisonous fumes on the ground. Move out of the fumes.", flags = { "Poison", "Important" } },
			{ id = 1240687, name = "Trample", text = "He tramples the players next to him for about 100 physical damage.", flags = { "Tank", "Damage" } },
			{ id = 1240688, name = "Entangle", text = "Roots up to two players near him for a few seconds and hurts them over time. It is magic: dispel it.", flags = { "Magic" } },
		},
	},
	["Fel Steed / Shadow Charger"] = {
		abil = {
			{ id = 7139, name = "Fel Stomp", text = "The Fel Steed stuns everyone near it for 3 seconds, and they take more Physical damage. The Shadow Charger has no ability.", flags = { "Healer" } },
		},
	},
	["Fenrus the Devourer"] = {
		abil = {
			{ id = 7125, name = "Toxic Saliva", text = "Nature damage every 6 seconds and drained mana, for 2 minutes. Cure the poison.", flags = { "Poison" } },
		},
	},
	["Gelihast"] = {
		notes = { "A murloc chieftain in his shrine. His followers run for help when they are low on health, so finish them off." },
		abil = {
			{ id = 6533, name = "Net", text = "Roots a player in place for 10 seconds." },
		},
	},
	["Ghamoo-ra"] = {
		notes = { "A giant turtle in the first great pool." },
		abil = {
			{ id = 5568, name = "Trample", text = "Hits everyone standing close.", flags = { "Tank" } },
		},
	},
	["Gharalis the Abyssal"] = {
		fight = "The platform starts empty. Of its four pedestals one already has its pearl; the other three are somewhere in the lake. Fill the empty pedestals and he climbs out to fight. A pearl's blessing lasts only a minute, so split the fetching among several players, and first pull the lake's strong fish packs far away: their bites take 75% of your armor for 20 seconds.",
		abil = {
			{ id = 1263726, name = "Rotting Spit", text = "A 3-second cast: acid splashes down, mostly in front of him, and leaves pools that stay. Step out of them; his tank circles him slowly around the platform, away from old acid.", flags = { "Damage", "Important" } },
			{ id = 1263086, name = "Boiling Scream", text = "A 2-second cast: Physical damage to the raid, then more over 30 seconds. No dispel removes it, so the healers assign one raid-wide cooldown per scream.", flags = { "Healer", "Damage" } },
			{ id = 1263129, name = "Vicious Bite", text = "The tank bleeds for 20 seconds after each bite: tanks trade after every one.", flags = { "Tank", "Bleed" } },
			{ id = 1298627, name = "Reeking Miasma", text = "Slows a player and hurts them and those near them. No dispel removes it, but water washes it off: jump into the lake beside the platform, then come back.", flags = { "Important" } },
			{ id = 1287664, name = "Unstable Possession", text = "His body crumbles: he deals more damage and takes more. Spend potions and damage cooldowns here.", flags = { "Important" } },
			{ id = 1287735, name = "Piercing Wail", text = "Kathris stuns every player for 8 seconds as she breaks away, just before the fight ends.", flags = { "Important" } },
		},
	},
	["Gill"] = {
		notes = { "A rare along the way to the Primeval Elemental in the Deep Archives. He throws dynamite at whoever he is fighting.", "Pull him away from the enemies around him before you fight him." },
		abil = {
			{ id = 1291692, name = "Throw Dynamite", text = "Throws dynamite at whoever he is fighting, most often the tank.", flags = { "Tank" } },
		},
	},
	["Gilnid"] = {
		notes = { "Arrives with three goblin helpers.", "Defeating him opens the door onward." },
		abil = {
			{ id = 5213, name = "Molten Metal", text = "Fire damage every 3 seconds for 15 seconds, with slower attacks and movement. Interrupt the 2-second cast.", flags = { "Interruptible", "Healer" } },
		},
	},
	["Glutton"] = {
		abil = {
			{ id = 12795, name = "Enrage", text = "At low health he enrages, hitting harder and attacking faster.", flags = { "Enrage", "Tank", "Healer" } },
		},
	},
	["Gortek the Apprentice"] = {
		notes = { "A rare, listed here as a best guess. It may spawn near the ramp down to the Blackmaw Behemoth." },
	},
	["Grubbis"] = {
		fight = "Talk to Blastmaster Emi Shortfuse and protect her while she blows up the two cave mouths. Troggs pour out in waves, then Grubbis comes with Chomper.",
	},
	["Hamhock"] = {
		notes = { "An ogre who throws lightning that jumps between players." },
		abil = {
			{ id = 421, name = "Chain Lightning", text = "Lightning that jumps from player to player (2-second cast). Interrupt it.", flags = { "Interruptible" } },
			{ id = 6742, name = "Bloodlust", text = "Speeds up his or an ally's attacks by 30% for 30 seconds. A priest or a shaman can remove it.", flags = { "Magic" } },
		},
	},
	["Hazzas"] = {
		notes = { "Fights together with Morphaz, as one fight." },
	},
	["Herod"] = {
		notes = { "Every 15 to 25 seconds he whirls for 10 seconds, hitting everyone near him: melee, step back until it ends.", "He cleaves, and at 30% health enrages for 2 minutes: much faster and harder blows.", "When he dies, twenty Scarlet Trainees rush in through the hall's door: stay together and use area damage." },
		abil = {
			{ id = 8989, name = "Whirlwind", text = "Every 15 to 25 seconds he spins for 10 seconds, hitting everyone near him. Melee, step back until it ends.", flags = { "Deadly", "Damage" } },
			{ id = 22540, name = "Cleave", text = "Hits his target and the player nearest to it.", flags = { "Tank" } },
			{ id = 8269, name = "Enrage", text = "At 30% health he attacks 60% faster and hits harder for 2 minutes.", flags = { "Enrage", "Tank" } },
		},
	},
	["High Inquisitor Fairbanks"] = {
		notes = { "He lies on the floor of the small room beside the altar, as if dead, and rises when attacked.", "Interrupt his Fear and, at 30% health, his heal. He puts everyone near him to sleep (damage wakes a sleeper), and a mage or a druid can remove his Curse of Blood." },
		fight = "He lies on the floor of the small room beside the altar, as if dead, and gets up when attacked.",
		abil = {
			{ id = 12096, name = "Fear", text = "Makes a player flee in terror for up to 8 seconds (1.5-second cast). Interrupt it.", flags = { "Magic", "Interruptible" } },
			{ id = 8399, name = "Sleep", text = "Puts everyone near him to sleep for up to 10 seconds. Damage wakes a sleeper.", flags = { "Magic", "Important" } },
			{ id = 8282, name = "Curse of Blood", text = "A player takes more Physical damage for 10 minutes (2-second cast). A mage or a druid can remove it.", flags = { "Curse" } },
			{ id = 12039, name = "Heal", text = "At 30% health he heals himself (3-second cast). Interrupt it.", flags = { "Interruptible" } },
			{ id = 15090, name = "Dispel Magic", text = "Removes a helpful magic effect from a player, or a harmful one from himself or an ally." },
		},
	},
	["High Inquisitor Whitemane"] = {
		notes = { "When Mograine falls he is only playing dead: she runs out of the room behind the altar.", "At half health she puts the room to sleep and raises Mograine, who heals her fully: the two fight together.", "Interrupt her Holy Smite and her heals; a priest or a shaman can remove her shield." },
		fight = "When Mograine falls he is only playing dead: she runs out of the room behind the altar and attacks.",
		abil = {
			{ id = 9232, name = "Scarlet Resurrection", text = "At half health she puts everyone in the room to sleep for up to 10 seconds, runs to Mograine and raises him. He heals her fully with Lay on Hands, and the two fight you together.", flags = { "Deadly", "Important" } },
			{ id = 9256, name = "Deep Sleep", text = "Puts everyone near her to sleep for up to 10 seconds, just before she raises Mograine. Plan to wait it out.", flags = { "Important" } },
			{ id = 9481, name = "Holy Smite", text = "Holy damage to her target (2.5-second cast). Interrupt it.", flags = { "Interruptible" } },
			{ id = 12039, name = "Heal", text = "Heals the most wounded of her allies, Mograine included (3-second cast). Interrupt it.", flags = { "Interruptible" } },
			{ id = 22187, name = "Power Word: Shield", text = "Shields her against damage for up to 30 seconds. A priest or a shaman can remove it.", flags = { "Magic" } },
			{ id = 9257, name = "Lay on Hands", text = "Once Whitemane raises him, he heals her fully.", flags = { "Important" } },
			{ id = 14518, name = "Crusader Strike", text = "Hits his target, which then takes more Holy damage; it stacks up to 5 times.", flags = { "Tank" } },
			{ id = 5589, name = "Hammer of Justice", text = "Stuns a player for 5 seconds.", flags = { "Magic" } },
			{ id = 1020, name = "Divine Shield", text = "At half health he becomes immune to all damage and spells for 12 seconds.", flags = { "Important" } },
			{ id = 8990, name = "Retribution Aura", text = "Holy damage to whoever strikes him in melee.", flags = { "Damage" } },
		},
	},
	["Houndmaster Loksey"] = {
		notes = { "His Scarlet Tracking Hounds fight beside him: kill them first. He uses Bloodlust." },
		abil = {
			{ id = 6742, name = "Bloodlust", text = "Speeds up his or an ally's attacks by 30% for 30 seconds. A priest or a shaman can remove it.", flags = { "Magic" } },
			{ id = 11549, name = "Battle Shout", text = "More attack power for him and his hounds for 3 minutes." },
		},
	},
	["Immol'thar"] = {
		abil = {
			{ id = 22899, name = "Eye of Immol'thar", text = "He keeps calling eyes around the room; have one ranged player kill each eye as it appears.", flags = { "Important" } },
		},
	},
	["Impaan the Imprisoner"] = {
		notes = { "A demon the corrupted clan let into its home, fought on the Defiled Peak." },
		abil = {
			{ id = 1243268, name = "Impervious", text = "While any of his imps are alive, Impaan takes almost no damage.", flags = { "Important" } },
		},
	},
	["Interrogator Vishas"] = {
		abil = {
			{ id = 2767, name = "Shadow Word: Pain", text = "Shadow damage to his target every 3 seconds for 18 seconds. A Magic dispel removes it.", flags = { "Magic" } },
		},
	},
	["Ironspine"] = {
		fight = "About one run in three, one of the graveyard's three rares stands at one of the six places on the map: Azshir the Sleepless, Fallen Champion or Ironspine.",
		abil = {
			{ id = 21007, name = "Curse of Weakness", text = "Lowers the Physical damage of everyone within 30 yards for 2 minutes. A mage or a druid can remove it.", flags = { "Curse" } },
			{ id = 3815, name = "Poison Cloud", text = "Nature damage every 5 seconds for 45 seconds to everyone nearby.", flags = { "Poison", "Healer" } },
		},
	},
	["Jammal'an the Prophet"] = {
		abil = {
			{ id = 12480, name = "Hex of Jammal'an", text = "Transforms a player and turns them against their own group." },
		},
	},
	["Jergosh the Invoker"] = {
		notes = { "A Searing Blade warlock; clear the cultists around him first." },
		abil = {
			{ id = 20800, name = "Immolate", text = "Burns a player, then Fire damage every few seconds for 21 seconds. Interrupt the cast or dispel the burn.", flags = { "Interruptible", "Magic" } },
			{ id = 18267, name = "Curse of Weakness", text = "Lowers a player's Physical damage for 30 seconds. A mage or a druid can remove it.", flags = { "Curse" } },
		},
	},
	["Kam Deepfury"] = {
		notes = { "A Dark Iron dwarf held for his part in the Thandol Span attacks." },
		abil = {
			{ id = 8242, name = "Shield Slam", text = "Hits the tank and stuns them for 2 seconds.", flags = { "Tank" } },
		},
	},
	["Katerina the Cleaner"] = {
		notes = { "On the lower floor. Two Alcaz Chaplains fight beside her and heal: crowd-control or kill them first.", "Grievous Garrote hits a random player hard, then bleeds until they are healed above 90%. Dispel Deadly Poison from the tank quickly.", "Leave the prisoners chained around her room alone during the fight." },
	},
	["Kathris the Haunted"] = {
		fight = "She starts with the health her ghost had left at the end of the Gharalis the Abyssal fight, about 40%.",
		abil = {
			{ id = 1269546, name = "Shriek", text = "Stop every cast with a planned order of interrupts: it hits the raid and silences everyone for a few seconds.", flags = { "Interruptible", "Important" } },
			{ id = 1289435, name = "Tortured Mind", text = "A Shriek that gets through brings it: a curse on seven players for 12 seconds; anyone still cursed when it ends is mind-controlled for good. Druids and mages: remove all seven.", flags = { "Curse", "Deadly" } },
			{ id = 1269872, name = "Haunt", text = "A short cast, then 5 seconds of light Shadow damage pulsing around her.", flags = { "Damage" } },
			{ id = 1269404, name = "Shrouding Bolt", text = "Hits the tank hard and doubles the next bolt for 25 seconds: swap tanks after each one.", flags = { "Tank" } },
			{ id = 1269555, name = "Soul Rip", text = "Marks several players, who walk out to one side as a group. Five seconds later each is stunned, and a soul splits off and heads for her.", flags = { "Important" } },
			{ id = 1270498, name = "Soul Tether", text = "Once its 3-second cast ends, every Fragmented Soul in the room makes for her over the next 30 seconds.", flags = { "Important" } },
			{ id = 1270187, name = "Soul Vigor", text = "Her Shadow damage climbs with every soul that reaches her and stays higher for the whole fight.", flags = { "Important" } },
			{ id = 1289433, name = "Shadow Vent", text = "Shadow damage each second on the player it lands on. No dispel removes it: heal through it.", flags = { "Healer" } },
			{ id = 1294620, name = "Aura of Fear", text = "Players near her are feared for 3 seconds now and then: keep fear protection on the tanks.", flags = { "Important" } },
		},
	},
	["Khalith the Dreadspinner"] = {
		abil = {
			{ id = 1308207, name = "Fixate", text = "Slows are the answer to her: she is never tanked, and goes after one player at a time, webbing whoever she reaches. That player loops around Broodweaver Arrax so the raid's cleaves catch both spiders.", flags = { "Important" } },
			{ id = 1308194, name = "Coiled Gallows", text = "The price of being caught: she webs the player she is fixed on, a 4-second cast, and drags them up toward the ceiling. The whole raid turns on the web to break them out.", flags = { "Important" } },
			{ id = 1292327, name = "Dreadful Pierce", text = "Arrax's heaviest blow, a Physical hit on its target after a 2-second cast, roughly four times a minute. The worst of it is when it lands on top of Ruinous Blight: that is where the tank's shields and cooldowns go.", flags = { "Tank", "Deadly" } },
			{ id = 1292328, name = "Ruinous Blight", text = "Arrax's Nature hit on the whole raid, and a poison that keeps ticking for 15 seconds after. The tank keeps one healer, and every other healer cures the poison. Nature resistance blunts it.", flags = { "Damage", "Healer", "Poison" } },
			{ id = 26662, name = "Berserk", text = "For 5 minutes Arrax attacks 150% faster, each hit stronger too. No tank lasts long under it, so a short fight is the only answer.", flags = { "Enrage", "Deadly" } },
		},
	},
	["Kirtonos the Herald"] = {
		abil = {
			{ id = 16467, name = "Kirtonos Transform", text = "Switches between a human form, where he curses and disarms, and a winged gargoyle form." },
		},
	},
	["Kresh"] = {
		notes = { "A giant turtle that will not attack first; killing him is optional." },
		abil = {
			{ id = 26064, name = "Shell Shield", text = "For 12 seconds he takes 60% less damage, and attacks slower but harder.", flags = { "Damage" } },
		},
	},
	["Kroog"] = {
		notes = { "A rare, listed here as a best guess. Where it spawns is not known yet." },
	},
	["Lady Anacondra"] = {
		notes = { "One of the four Fanglords; killing all four lets the Disciple of Naralex begin the ritual." },
		abil = {
			{ id = 5187, name = "Healing Touch", text = "Heals herself or an ally. Interrupt it.", flags = { "Interruptible" } },
			{ id = 700, name = "Sleep", text = "Puts a player to sleep for up to 20 seconds. Damage wakes them, and a Magic dispel removes it.", flags = { "Magic" } },
			{ id = 8148, name = "Thorns Aura", text = "Nature damage to whoever hits her in melee.", flags = { "Damage" } },
		},
	},
	["Lady Sarevess"] = {
		notes = { "A naga sorceress in a side cavern off the pool; optional." },
		abil = {
			{ id = 8435, name = "Forked Lightning", text = "Nature damage in a cone in front of her (2-second cast). Stay out of the cone.", flags = { "Interruptible" } },
			{ id = 865, name = "Frost Nova", text = "Freezes everyone near her in place for up to 8 seconds.", flags = { "Magic" } },
			{ id = 246, name = "Slow", text = "Slows a player's movement and attacks for 10 seconds.", flags = { "Magic" } },
		},
	},
	["Lord Cobrahn"] = {
		notes = { "A Fanglord who turns into a serpent partway through the fight." },
		abil = {
			{ id = 9532, name = "Lightning Bolt", text = "He keeps his distance to cast it. Interrupt it.", flags = { "Interruptible" } },
			{ id = 5188, name = "Healing Touch", text = "Heals himself or an ally (3-second cast). Interrupt it.", flags = { "Interruptible" } },
			{ id = 7965, name = "Cobrahn Serpent Form", text = "He turns into a serpent: faster, heavier blows on the tank.", flags = { "Tank", "Important" } },
			{ id = 744, name = "Poison", text = "His blows poison: Nature damage over time. Cure it if you can.", flags = { "Poison" } },
		},
	},
	["Lord Pythas"] = {
		notes = { "The toughest Fanglord, with heavy melee and a large health pool." },
		abil = {
			{ id = 8147, name = "Thunderclap", text = "Nature damage to everyone near him, then slower attacks and movement for 10 seconds.", flags = { "Healer", "Magic" } },
			{ id = 5187, name = "Healing Touch", text = "Heals himself or an ally. Interrupt it.", flags = { "Interruptible" } },
			{ id = 700, name = "Sleep", text = "Puts a player to sleep for up to 20 seconds.", flags = { "Magic" } },
		},
	},
	["Lord Serpentis"] = {
		notes = { "The last Fanglord, a plain melee fighter with fewer hit points than Pythas." },
		abil = {
			{ id = 6778, name = "Healing Touch", text = "A slow heal (3.5 seconds) on himself or an ally. Interrupt it.", flags = { "Interruptible" } },
			{ id = 700, name = "Sleep", text = "Puts a player to sleep for up to 20 seconds.", flags = { "Magic" } },
			{ id = 9532, name = "Lightning Bolt", text = "He keeps his distance to cast it. Interrupt it.", flags = { "Interruptible" } },
		},
	},
	["Lord Vyletongue"] = {
		abil = {
			{ id = 16100, name = "Shoot", text = "He fires at players from range." },
			{ id = 21655, name = "Blink", text = "He teleports a short distance away." },
		},
	},
	["Lorgus Jett"] = {
		notes = { "A Twilight's Hammer shaman patrolling the tunnels." },
		abil = {
			{ id = 12550, name = "Lightning Shield", text = "Lightning strikes whoever hits him. A priest or a shaman can remove it.", flags = { "Magic" } },
			{ id = 12167, name = "Lightning Bolt", text = "He keeps his distance to cast it. Interrupt it.", flags = { "Interruptible" } },
		},
	},
	["Lyn the Ignored"] = {
		notes = { "Past Atrexis, clear the north-east room with the market stalls and the small pink summoning circle. Whoever carries the tome clicks the circle, and Lyn comes out of the big round grate.", "Shadow Bolt Volley and Curse of Thorns together hurt: remove the curse, melee above all. He raises skeletons as Atrexis does." },
		fight = "He is not there at first. In the sewers, past Atrexis, clear the north-east room, the one with market stalls and a small pink Summoning Circle (not Atrexis's large one). A player carrying the Tome of Dalaran then clicks the circle, and Lyn comes out of the large round grated door. To get the tome, loot the Black Tome on the table in Archmage Arugal's room in Shadowfang Keep, after his kill, then use it at the Leyline Focus, a blue crystal in a back room at Ambermill, in Silverpine Forest.",
		abil = {
			{ id = 17228, name = "Shadow Bolt Volley", text = "Shadow bolts at everyone within 30 yards of him.", flags = { "Damage", "Healer" } },
			{ id = 1304473, name = "Curse of Thorns", text = "A 1.5-second cast: a 3-minute curse that hurts the player now and then when they attack. Remove it.", flags = { "Curse" } },
			{ id = 1303266, name = "Raise Dead", text = "Skeletons rise and fight beside him. Kill them.", flags = { "Damage" } },
		},
	},
	["Magistrate Barthilas"] = {
		abil = {
			{ id = 16791, name = "Furious Anger", text = "He hits harder and attacks faster for a while.", flags = { "Tank", "Enrage" } },
		},
	},
	["Magmatus"] = {
		notes = { "Kill the Dark Iron Summoner first: he keeps bringing adds. Then turn on the elemental.", "His fire hits the whole group, and harder the more of you fight in melee." },
	},
	["Mana Devourer"] = {
		notes = { "By the entrance to the Violet Hold. Clear his room first: anything still alive in it joins the fight.", "Debilitate drains mana from everyone within 45 yards, and Drain Vitality wears down the tank: dispel it. A race before your mana runs out. He is immune to arcane." },
		abil = {
			{ id = 1240750, name = "Debilitate", text = "A 2-second cast: arcane power drains up to 200 mana from everyone within 45 yards of him.", flags = { "Healer" } },
			{ id = 1240738, name = "Drain Vitality", text = "A magic debuff on the tank: around 65 Arcane damage every 2 seconds for 10 seconds. Dispel it.", flags = { "Tank", "Magic" } },
		},
	},
	["Mekgineer Thermaplugg"] = {
		abil = {
			{ id = 10101, name = "Knock Away", text = "Knocks the tank back. Below half health it hits everyone around him.", flags = { "Tank" } },
		},
	},
	["Min'loth the Serpent"] = {
		notes = { "The last boss. A storm gathers over the city during the run, just before this fight.", "When nearly beaten he turns into a giant serpent, heals to full and is fought again. The second phase adds fear, a poison volley on everyone and a bite that heals him: save the healer's cooldowns for it.", "After the fight, a hidden chest waits on the wrecked boat on the small island north of his dais, marked on the map. It isn't locked: anyone can open it for random items and materials." },
		abil = {
			{ id = 1283250, name = "Drench", text = "A 3-second cast: heavy Frost damage to one player, most often the tank.", flags = { "Tank", "Interruptible" } },
			{ id = 1283233, name = "Deluge", text = "Rain falls on the group for about 7 seconds: small Frost hits on everyone, several a second.", flags = { "Healer" } },
			{ id = 1283295, name = "Transform", text = "A 4-second cast: he becomes a giant serpent and heals to full.", flags = { "Important" } },
			{ id = 1283313, name = "Poison Bolt Volley", text = "Nature damage to every player, then more every 2 seconds for a few seconds.", flags = { "Healer", "Poison" } },
			{ id = 1313471, name = "Fear", text = "A 1.5-second cast: one player flees in fear for a few seconds.", flags = { "Interruptible" } },
			{ id = 1283327, name = "Fatal Bite", text = "Bites the tank, and he heals for up to twice the damage done.", flags = { "Tank" } },
		},
	},
	["Miner Johnson"] = {
		abil = {
			{ id = 12097, name = "Pierce Armor", text = "Cuts the tank's armor by 75% for 20 seconds.", flags = { "Tank" } },
		},
	},
	["Moontouched Wanderer"] = {
		notes = { "A rare that does not always spawn." },
		abil = {
			{ id = 8599, name = "Enrage", text = "He hits harder and attacks faster for a while.", flags = { "Enrage", "Tank" } },
		},
	},
	["Morphaz"] = {
		notes = { "Fights together with Hazzas, as one fight." },
	},
	["Mr. Smite"] = {
		notes = { "Stomps at 75% and again at 50% health, stunning the whole party. It cannot be interrupted.", "Changes weapons partway through the fight." },
		abil = {
			{ id = 6432, name = "Smite Stomp", text = "At 66% and again at 33% health he stuns everyone around him, then walks to his chest to change weapons.", flags = { "Important" } },
			{ id = 3391, name = "Thrash", text = "With his two axes, from 66% health: extra attacks on the tank.", flags = { "Tank" } },
			{ id = 6435, name = "Smite Slam", text = "With his hammer, below 33% health: a heavy blow that stuns the tank for 3 seconds.", flags = { "Tank" } },
		},
	},
	["Mutanus the Devourer"] = {
		notes = { "With all four Fanglords dead, speak to the Disciple of Naralex at the entrance and escort him to Naralex.", "Guard the Disciple through waves of serpents and then oozes; Mutanus surfaces right after the oozes." },
		fight = "Kill Lady Anacondra, Lord Cobrahn, Lord Pythas and Lord Serpentis, then talk to the Disciple of Naralex at the entrance and escort him to Naralex. Protect him during the ritual: Mutanus comes at the end.",
		abil = {
			{ id = 8150, name = "Thundercrack", text = "Nature damage to everyone near him and a 2.5-second stun.", flags = { "Healer" } },
			{ id = 7967, name = "Naralex's Nightmare", text = "Puts a player to sleep for up to 15 seconds.", flags = { "Magic", "Interruptible" } },
			{ id = 7399, name = "Terrify", text = "Makes a player flee in fear for 4 seconds.", flags = { "Magic" } },
		},
	},
	["Nanaya"] = {
		notes = { "The last boss, a titan keeper of stone. She comes once Cinder, Snowtalon, Bolt and Vitrix are dead: see Good to know, on the Quests tab.", "During the fight she goes to the crystal clusters around the pillar and charges up: her damage rises, and players report she takes on a new element every 25% of her health. Keep on whatever resistance gear you wore for the four raptors. The tank can step away while she charges.", "She drops a Maker's Spark nearly every kill." },
		abil = {
			{ id = 1290463, name = "Powerful Slam", text = "Slams the ground: everyone within 15 yards of her is stunned for 2 seconds.", flags = { "Important" } },
			{ id = 1290464, name = "Sonic Screech", text = "A shockwave that deals Physical damage to everyone in its path.", flags = { "Important" } },
			{ id = 1290506, name = "Energize", text = "She draws on one of the crystal clusters around the pillar: her damage rises and she gains attacks that hit an area.", flags = { "Important" } },
			{ id = 1291167, name = "Blizzard", text = "Ice falls on an area: Frost damage every 3 seconds and 50% slower movement. Move out.", flags = { "Healer" } },
			{ id = 1291176, name = "Blast Wave", text = "Fire damage to everyone near her, and slower movement for 2 seconds.", flags = { "Healer" } },
			{ id = 1291274, name = "Poison Cloud", text = "A cloud of poison. The game gives no text for it: most likely, move out of it.", flags = { "Poison" } },
			{ id = 1291380, name = "Chain Lightning", text = "Nature damage that jumps between up to 5 players, 10% less with each jump. Spread out.", flags = { "Healer" } },
		},
	},
	["Nerub'enkan"] = {
		abil = {
			{ id = 17235, name = "Raise Undead Scarab", text = "Raises an undead scarab to fight beside him.", flags = { "Damage" } },
		},
	},
	["Noxxion"] = {
		abil = {
			{ id = 21707, name = "Summon Noxxion's Spawns", text = "He disappears for a while and summons spawns to fight in his place, then returns." },
		},
	},
	["Nythus the Dreambound"] = {
		fight = "He won't attack until a player talks to him; that conversation begins the fight.",
		abil = {
			{ id = 1296416, name = "Emerald Lightning", text = "After 2 seconds, lightning chains across players close to one another. Split into small clusters of two or three and leave plenty of room between clusters.", flags = { "Damage" } },
			{ id = 1270998, name = "Crushing Brambles", text = "A 3-second cast: a bramble rises and holds a player, who can't move or act. Destroy the bramble before its own cast finishes; stunning it starts that cast over.", flags = { "Deadly" } },
			{ id = 1270643, name = "Unstable Dream", text = "When his energy is full he casts for 5 seconds, then the Dream bursts out of him and hits every player hard. For 30 seconds after, his own mana doesn't come back.", flags = { "Important", "Healer" } },
			{ id = 1270810, name = "Unstable Dream", text = "While the Dream lasts the raid gets mana back much faster and gains haste: healers spend freely.", flags = { "Important" } },
			{ id = 1270648, name = "Dreamless Waking", text = "Pulled out of the dream, he can't act for 10 seconds and takes extra damage: spend all cooldowns here.", flags = { "Important" } },
			{ id = 1319611, name = "Emerald Stasis", text = "Players commune with the Emerald Dream to subdue him.", flags = { "Important" } },
		},
	},
	["Obsidian Sentinel"] = {
		abil = {
			{ id = 10061, name = "Summon Obsidian Shard", text = "As he takes hits, pieces break off him as Obsidian Shards that join the fight.", flags = { "Damage" } },
		},
	},
	["Odo the Blindwatcher"] = {
		abil = {
			{ id = 7481, name = "Howling Rage", text = "At 60%, 40% and 20% health his blows grow stronger.", flags = { "Enrage", "Tank" } },
			{ id = 7483, name = "Howling Rage", text = "The 40% step.", flags = { "Enrage", "Tank" } },
			{ id = 7484, name = "Howling Rage", text = "The 20% step.", flags = { "Enrage", "Tank" } },
		},
	},
	["Oggleflint"] = {
		notes = { "A trogg brute on the main path; a straightforward fight if no other packs join in." },
		abil = {
			{ id = 5532, name = "Cleave", text = "Hits his target and the player nearest to it.", flags = { "Tank" } },
		},
	},
	["Old Gloomlurker"] = {
		fight = "Keep everyone on the shore until the raid is set. His tank wades in ahead of the others to locate him in the mist. Once he is pulled, anybody who climbs out of the lake causes a reset.",
		abil = {
			{ id = 1306438, name = "Mournful Blow", text = "Roughly every 40 seconds his tank is thrown back with all threat lost; the off-tank must taunt immediately.", flags = { "Tank", "Important" } },
			{ id = 1271848, name = "Gruesome Wail", text = "Physical damage to everyone near him: ranged and healers stand just past 30 yards, and healers top up the melee after each one.", flags = { "Damage" } },
			{ id = 1315307, name = "Beseech the Mists", text = "After a 3-second cast he calls up a Mist-Forgotten Horror at some unknown spot in the fog. The first player to find it puts a raid mark on it.", flags = { "Important" } },
			{ id = 1289927, name = "Renewing Fog", text = "Anything near him heals every few seconds: pull his adds away from him.", flags = { "Important" } },
			{ id = 1271816, name = "Unnerving Mist", text = "Fog on the water hides everything beyond a short range, the boss too: raid marks help players find each other.", flags = { "Important" } },
		},
	},
	["Old Serra'kis"] = {
		notes = { "A threshadon in the underwater cave; optional. He only melees." },
		fight = "He waits in an underwater cave below Twilight Lord Kelris's temple, where groups often miss him. Swim under the temple to reach him.",
	},
	["Onyxia"] = {
		abil = {
			{ id = 18435, name = "Flame Breath", text = "Fire in a cone in front of her: keep her turned away from the raid.", flags = { "Damage" } },
			{ id = 15847, name = "Tail Sweep", text = "Knocks back and hurts everyone behind her: never stand at her tail.", flags = { "Important" } },
			{ id = 17086, name = "Breath", text = "Her Deep Breath: from the air she breathes fire across the room; watch where she flies and stand clear of its lane.", flags = { "Deadly" } },
			{ id = 22686, name = "Bellowing Roar", text = "Her roar makes players flee in fear; remove the fear however you can." },
			{ id = 17731, name = "Eruption", text = "Lava bursts from the cracks in the floor: stand between them.", flags = { "Damage" } },
			{ id = 1298428, name = "Blast Nova", text = "Fire around the guard for 5 seconds. Tank them away from the raid, and melee step out while it lasts.", flags = { "Damage", "Important" } },
			{ id = 1298437, name = "Ignite Weapon", text = "For 10 seconds the guard's hits also deal Fire damage to everyone near its target.", flags = { "Tank", "Healer" } },
		},
	},
	["Overlord Ramtusk"] = {
		abil = {
			{ id = 15548, name = "Thunderclap", text = "Every 8 to 14 seconds: Nature damage to everyone near him, and their attacks and movement are slowed for 10 seconds.", flags = { "Tank", "Healer", "Magic" } },
		},
	},
	["Overseer Wrex"] = {
		notes = { "The jail's overseer. He walks the cells and rooms around him, and pulling him brings their jailers and bounty hunters, six to eight of them: clear the rooms first, or draw him out into the corridor and crowd-control the extras.", "Mortal Strike cuts the tank's healing for a few seconds, and he shouts to strengthen his allies as the fight begins.", "What his Overseer's Keyring opens is not confirmed yet." },
	},
	["Panzor the Invincible"] = {
		abil = {
			{ id = 9941, name = "Spell Reflection", text = "Some of the spells cast at him bounce back at the caster. Casters, watch for it: otherwise an easy fight.", flags = { "Important" } },
		},
	},
	["Plunder"] = {
		notes = { "He knocks players across the room: clear the packs nearest him, and tank him by the tunnel so nobody lands in another pack." },
	},
	["Primeval Elemental"] = {
		notes = { "An optional fight under water, in a hidden room reached through the central pool or down the stairs near Var'Taka's room: watch your breath. It shows itself once the offerings in its room are dead." },
		abil = {
			{ id = 1290978, name = "Waterbolt", text = "A 3-second cast on the tank, one after another.", flags = { "Tank", "Interruptible" } },
			{ id = 1290983, name = "Freeze Water", text = "Frost pulses from it once a second for 6 seconds: Frost damage to everyone nearby, and a slow that stacks up to 6 times.", flags = { "Healer" } },
		},
	},
	["Princess Theradras"] = {
		abil = {
			{ id = 21909, name = "Dust Field", text = "Throws up dust that knocks players back." },
		},
	},
	["Rath'mael"] = {
		notes = { "Flamestrike is his main spell, and he can be interrupted and stunned: plan your kicks and stuns.", "The longest fight of the dungeon: a large health pool, so keep the interrupts going." },
		abil = {
			{ id = 13376, name = "Fire Shield", text = "A shield of fire around him that keeps burning everyone close by.", flags = { "Healer" } },
		},
	},
	["Ravus and Darlissa"] = {
		notes = { "Needs Honored with The Watchers before it can be fought. The raid's trash raises it to Friendly; the first five bosses and the Unsullied Owl Statuettes do the rest. The key: those five bosses' Corrupted shards make a Corrupted Gemstone, which starts Secret of the Barrow Deeps. With an Intricate Filigree, sold by Nelanna Keeneye at Honored, it becomes the Brooch of the Wardens, which opens the way to the last bosses." },
		abil = {
			{ id = 1292353, name = "Eternal Bondage", text = "The two share their health.", flags = { "Important" } },
			{ id = 1292369, name = "Ravus Reverer", text = "Followers devote themselves to Ravus, or to Darlissa; with enough of them, that one enrages: kill them.", flags = { "Enrage" } },
			{ id = 1292375, name = "Primal Attraction", text = "Players are forced to walk toward their soulmate; those who reach them become Love Crazed.", flags = { "Deadly" } },
			{ id = 1292387, name = "Shadow Strike", text = "A shadow dagger: Shadow damage over time, slowed and with less armor.", flags = { "Damage" } },
		},
	},
	["Razorclaw the Butcher"] = {
		abil = {
			{ id = 7485, name = "Butcher Drain", text = "Drains 350 mana from his target in melee: a tank with mana feels it.", flags = { "Tank" } },
		},
	},
	["Relic Guardian"] = {
		notes = { "The last boss stands still at the end of the spider trail: click the small panel beside him to wake him.", "His Knock Away throws the tank back and drops his threat: damage dealers, ease off when the tank loses him; tank, take him back at once.", "Drops the Titan Relic that starts each side's relic quest." },
		fight = "He stands still at the end of the spider trail. Click the small panel next to him to wake him.",
		abil = {
			{ id = 10101, name = "Knock Away", text = "He knocks the tank back and turns to someone else: he drops his threat. Damage dealers, slow down when the tank loses him. Tank, take him back at once.", flags = { "Tank", "Important" } },
			{ id = 8374, name = "Arcing Smash", text = "A heavy swing at everyone in front of him. Only the tank should stand there.", flags = { "Tank" } },
			{ id = 8078, name = "Thunderclap", text = "Hits everyone near him and slows their attacks.", flags = { "Damage" } },
		},
	},
	["Rethilgore"] = {
		abil = {
			{ id = 7295, name = "Soul Drain", text = "Roots a player for 10 seconds and drains their health into his. Interrupt the 2-second cast or dispel it.", flags = { "Magic", "Interruptible" } },
		},
	},
	["Rhahk'Zor"] = {
		notes = { "An ogre foreman with heavy armor who hits hard; the first boss inside." },
		abil = {
			{ id = 6304, name = "Rhahk'Zor Slam", text = "Hits the tank hard and stuns them for 3 seconds.", flags = { "Tank" } },
		},
	},
	["Roogug"] = {
		abil = {
			{ id = 8270, name = "Summon Earth Rumbler", text = "A Stone Rumbler stands with him and fights at his side.", flags = { "Damage" } },
			{ id = 9532, name = "Lightning Bolt", text = "He keeps his distance to cast it. Interrupt it.", flags = { "Interruptible" } },
		},
	},
	["Saltspine"] = {
		notes = { "A dust storm hits the whole group now and then, and he slows the tank.", "He roams the marsh near the start among elite crocolisks: clear them first, or pull him away from them." },
		abil = {
			{ id = 1316382, name = "Dust Storm", text = "A storm of dust that hits the group for about 160 to 330 nature damage. Healers, be ready for it.", flags = { "Damage" } },
			{ id = 3604, name = "Tendon Rip", text = "He tears at the tank's legs, slowing them.", flags = { "Tank" } },
		},
	},
	["Scarlet Commander Mograine"] = {
		notes = { "When pulled he calls every Scarlet defender within 80 yards: clear the cathedral first.", "At half health Divine Shield makes him immune for 12 seconds. He stuns with Hammer of Justice, and his aura hurts whoever strikes him in melee." },
		abil = {
			{ id = 14518, name = "Crusader Strike", text = "Hits his target, which then takes more Holy damage; it stacks up to 5 times.", flags = { "Tank" } },
			{ id = 5589, name = "Hammer of Justice", text = "Stuns a player for 5 seconds.", flags = { "Magic" } },
			{ id = 1020, name = "Divine Shield", text = "At half health he becomes immune to all damage and spells for 12 seconds.", flags = { "Important" } },
			{ id = 9257, name = "Lay on Hands", text = "Once Whitemane raises him, he heals her fully.", flags = { "Important" } },
			{ id = 8990, name = "Retribution Aura", text = "Holy damage to whoever strikes him in melee.", flags = { "Damage" } },
		},
	},
	["Shade of the Archmage"] = {
		notes = { "The last boss: Archmage Modera opens the Portal to the Violet Chamber, which leads to him.", "Bounding Mana flies to a player and back, silencing anyone it passes through: don't stand between him and its target. Casters stay 20 yards away from his Arcane Explosion.", "When his mana runs dry he turns the whole group into animals for 8 seconds, then channels Evocation to refill it. Casters can hide behind the wall from the polymorph, but if anyone leaves the room he resets to full health." },
		fight = "Archmage Modera opens the Portal to the Violet Chamber for the group: it leads to him.",
		abil = {
			{ id = 1241523, name = "Bounding Mana", text = "An orb flies to a random player and comes back to him. Anyone it passes through takes Arcane damage and is silenced for 6 seconds: don't stand between him and that player.", flags = { "Important", "Magic" } },
			{ id = 1303598, name = "Mass Polymorph", text = "When his mana runs out, he turns the whole group into animals for 8 seconds, then channels Evocation for 6 seconds to refill it.", flags = { "Important" } },
			{ id = 1303350, name = "Slow", text = "Slows everyone near him for 3 seconds: attacks and casts 30% slower, movement 70% slower.", flags = { "Important" } },
		},
	},
	["Shadetooth"] = {
		notes = { "Kill the raptor matriarch in the tall grass. Her death brings a wave of raptors, and Shadetooth comes once they are dead: finish the whole wave before he arrives.", "Small raptors leap out of the grass as you walk through it, and make you bleed.", "About every 20 seconds he fears up to three players near him: a shaman's Tremor Totem helps. Late in the fight he enrages." },
		fight = "Kill the raptor matriarch in the tall grass. A wave of raptors comes when she dies, and Shadetooth runs in once they are dead.",
		abil = {
			{ id = 14100, name = "Terrifying Roar", text = "About every 20 seconds he roars and fears up to three players near him. A shaman's Tremor Totem helps.", flags = { "Important" } },
			{ id = 13445, name = "Rend", text = "He makes the tank bleed.", flags = { "Tank", "Bleed" } },
			{ id = 1284435, name = "Enrage", text = "Late in the fight he enrages and hits harder: keep the tank's health up to the end.", flags = { "Tank", "Important" } },
		},
	},
	["Skum"] = {
		notes = { "A thunder lizard in the water; killing him is optional." },
		abil = {
			{ id = 6254, name = "Chained Bolt", text = "A lightning bolt that jumps to a second player. Interrupt it.", flags = { "Interruptible" } },
		},
	},
	["Sneed"] = {
		notes = { "Sneed fights from inside the shredder, and climbs out when it is destroyed.", "The shredder ignores burning, bleeding and stun-style concussion effects." },
		abil = {
			{ id = 7399, name = "Terrify", text = "Makes a player flee in fear for 4 seconds.", flags = { "Magic" } },
			{ id = 3603, name = "Distracting Pain", text = "Slows a player's casting by 35% for 15 seconds.", flags = { "Healer" } },
			{ id = 5141, name = "Eject Sneed", text = "When the shredder breaks, Sneed is thrown out and fights on foot." },
			{ id = 6713, name = "Disarm", text = "Disarms the tank for 6 seconds.", flags = { "Tank" } },
		},
	},
	["Sneed's Shredder"] = {
		notes = { "Sneed fights from inside the shredder, and climbs out when it is destroyed.", "The shredder ignores burning, bleeding and stun-style concussion effects." },
		abil = {
			{ id = 7399, name = "Terrify", text = "Makes a player flee in fear for 4 seconds.", flags = { "Magic" } },
			{ id = 3603, name = "Distracting Pain", text = "Slows a player's casting by 35% for 15 seconds.", flags = { "Healer" } },
			{ id = 5141, name = "Eject Sneed", text = "When the shredder breaks, Sneed is thrown out and fights on foot." },
		},
	},
	["Snowtalon"] = {
		notes = { "A frost raptor, best fought away from its cave's crystals: pull it out into the open.", "Frost Resistance helps. Frost Nova roots everyone near it, and Howling Blast slows." },
		abil = {
			{ id = 1310354, name = "Frost Nova", text = "Frost damage to everyone near it, rooting them for up to 8 seconds.", flags = { "Magic" } },
			{ id = 1310514, name = "Howling Blast", text = "Frost damage to everyone within 8 yards of it, and 80% slower movement for 6 seconds.", flags = { "Healer" } },
		},
	},
	["Sonya Darkhallow"] = {
		notes = { "Needs Honored with The Watchers before it can be fought. The raid's trash raises it to Friendly; the first five bosses and the Unsullied Owl Statuettes do the rest. The key: those five bosses' Corrupted shards make a Corrupted Gemstone, which starts Secret of the Barrow Deeps. With an Intricate Filigree, sold by Nelanna Keeneye at Honored, it becomes the Brooch of the Wardens, which opens the way to the last bosses." },
	},
	["Stomper Kreeg"] = {
		abil = {
			{ id = 22833, name = "Booze Spit", text = "Spits booze: players it hits miss more often with their attacks." },
		},
	},
	["Sylvestris Dusksong"] = {
		abil = {
			{ id = 1272371, name = "Everlasting Bond", text = "She shares her health with Stormwraith: damage on either one counts.", flags = { "Important" } },
			{ id = 1272794, name = "Elune's Grace", text = "Elune's blessing leaves her nearly immune to harm for a while: attack Stormwraith until it wears off.", flags = { "Important" } },
			{ id = 1272771, name = "Charged Shot", text = "Her current target, normally the tank, takes a heavy hit after a 4-second cast. Get a shield on them, or have them pop a defensive, before it lands.", flags = { "Tank" } },
			{ id = 1272758, name = "Ricochet", text = "After 2 seconds an arrow leaps across nearby players. Ranged keep apart so it hits as few as possible.", flags = { "Damage", "Healer" } },
			{ id = 1272606, name = "Rain of Arrows", text = "Arrows pour down on a random player's spot: walk out at once.", flags = { "Damage" } },
			{ id = 1272982, name = "Rupture", text = "The bird tears at its tank about every 11 seconds: a hit, then a bleed for 10 seconds.", flags = { "Tank", "Bleed" } },
			{ id = 1272962, name = "Storm Leap", text = "The bird leaps at a player: Nature damage to them and anyone near, and 10 seconds of slower movement. It comes every 15 to 18 seconds, so keep apart.", flags = { "Damage" } },
			{ id = 1272973, name = "Ruination", text = "A curse that bursts for heavy Shadow damage when its 15 seconds run out. Mages and druids remove it before then.", flags = { "Curse", "Important" } },
			{ id = 1307007, name = "Lightning Aura", text = "While she rides, lightning keeps striking random spots around the bird: Nature damage to whoever stands there.", flags = { "Healer", "Damage" } },
		},
	},
	["Taragaman the Hungerer"] = {
		notes = { "A felguard standing in the middle of the lava lake, and the hardest-hitting boss here.", "His Uppercut can throw a player back into lava or into nearby enemies." },
		abil = {
			{ id = 11970, name = "Fire Nova", text = "Fire damage to everyone near him, several times a fight. Healers, keep the melee topped up.", flags = { "Healer" } },
			{ id = 18072, name = "Uppercut", text = "A heavy blow that knocks the tank back.", flags = { "Tank" } },
		},
	},
	["Targorr the Dread"] = {
		notes = { "A Blackrock orc who can be found in one of four cells." },
		abil = {
			{ id = 3391, name = "Thrash", text = "Now and then two extra attacks: heavy hits on the tank.", flags = { "Tank" } },
			{ id = 8599, name = "Enrage", text = "At 30% health he attacks 30% faster for the rest of the fight.", flags = { "Enrage", "Tank" } },
		},
	},
	["Techbot"] = {
		abil = {
			{ id = 10852, name = "Battle Net", text = "Roots everyone near it for 10 seconds.", flags = { "Important" } },
			{ id = 10855, name = "Lag", text = "Slows a player's attacks and movement for 10 seconds, and can stun them.", flags = { "Magic" } },
			{ id = 10858, name = "Summon Dupe Bug", text = "Calls Dupe Bugs to its side. Its Patch kills them and heals it.", flags = { "Damage" } },
		},
	},
	["The Abandoned"] = {
		notes = { "Clear the courtyard, click the statue and survive the waves: she comes after them.", "Frost Nova hits the whole group: healers, pace your mana through the waves." },
		fight = "Clear the courtyard, click the statue and survive the waves: she comes after them.",
	},
	["The Baron"] = {
		notes = { "He hurls the tank into the air, stunned for 5 seconds: damage dealers, watch your threat, the tank holds him only about half the fight.", "Clear his room before the pull: a patrol walks by. His head is looted for Abominable Creatures and Unending Torment." },
	},
	["The Beast"] = {
		abil = {
			{ id = 20477, name = "Summon Player", text = "Pulls a player who runs away back to its side.", flags = { "Important" } },
		},
	},
	["The Questioner"] = {
		notes = { "The prison's torturer. He has far more health than the other bosses: expect a long fight and save cooldowns for it.", "If you want the Alcaz Operative Insignia toy, or the Alliance's Somber News and Shaw Needs To Know, skip him on your way in: his key is for Mason Connery's quest at the end, The Man in the Iron Chains, which they all need." },
	},
	["The Wild King"] = {
		abil = {
			{ id = 1269934, name = "Crown of the Heavens", text = "From then on Convoke the Spirits, Assimilation and Dreamfall stay active until the fight ends.", flags = { "Deadly" } },
			{ id = 1268815, name = "Spider Form", text = "A 3-second cast: he takes a giant spider's form for 30 seconds.", flags = { "Important" } },
			{ id = 1269632, name = "Silken Tomb", text = "A 3-second cast: about five players are wrapped in webs and can't act. The tombs are weak: stack and break them all with area damage. A webbed player can still use a Goblin Sapper Charge.", flags = { "Important" } },
			{ id = 1268826, name = "Thunder Lizard Form", text = "A 3-second cast: he takes a thunder lizard's form for 30 seconds.", flags = { "Important" } },
			{ id = 1269868, name = "Savage Slam", text = "A 3-second cast: he charges a player and slams the ground, hurting and stunning everyone within 15 yards of where he lands: don't bunch up near him.", flags = { "Important" } },
			{ id = 1268774, name = "Dread Raven Form", text = "A 3-second cast: he becomes a dread raven for 30 seconds.", flags = { "Important" } },
			{ id = 1269047, name = "Convoke the Spirits", text = "A Wild Spirit appears every few seconds, closes on a player and explodes.", flags = { "Important" } },
			{ id = 1269532, name = "Assimilation", text = "Players standing in this pool lose health, which heals him. Step out, and move him off it as well.", flags = { "Important" } },
			{ id = 1269045, name = "Dreamfall", text = "Every few seconds the whole raid takes Nature damage.", flags = { "Damage", "Healer" } },
			{ id = 1269585, name = "Dreadful Screech", text = "Players close to him flee in fear; a Tremor Totem helps. Give Wild Spirits extra room so a fear can't send you into one.", flags = { "Important", "Magic" } },
			{ id = 1270178, name = "Cosmic Wrath", text = "A 2-second Nature bolt. Most of this fight's damage is Nature, so Nature resistance helps.", flags = { "Damage" } },
			{ id = 1269603, name = "Dire Laceration", text = "The tank bleeds and receives less healing while it lasts.", flags = { "Tank", "Bleed" } },
			{ id = 1294510, name = "Kingly Conviction", text = "He takes less damage for a while.", flags = { "Important" } },
			{ id = 1298874, name = "Royal Defiance", text = "He draws on Nordrassil for more damage and haste.", flags = { "Important" } },
			{ id = 1269150, name = "Wild Form", text = "He takes a new form with the powers of several Wild Gods. Use the long cast to heal up and get in place.", flags = { "Important" } },
		},
	},
	["Theka the Martyr"] = {
		abil = {
			{ id = 11089, name = "Theka Transform", text = "For 30 seconds Physical and Shadow damage can't hurt him.", flags = { "Important" } },
		},
	},
	["Thunderhoof"] = {
		notes = { "A thunder lizard by the water west of the Pillar of Assimilation, across from the island's green crystals.", "Lightning Cloud takes 3 seconds to cast: agree who interrupts it, and move out of any cloud that lands. Chain Lightning is instant, so spread out.", "Optional." },
		abil = {
			{ id = 6535, name = "Lightning Cloud", text = "A 3-second cast: a storm cloud hangs over an area for 15 seconds, striking everyone under it with Nature damage. Interrupt it, or move out.", flags = { "Interruptible", "Important" } },
			{ id = 8078, name = "Thunderclap", text = "Nature damage to everyone near it, then slower attacks and movement for 10 seconds.", flags = { "Healer" } },
			{ id = 12553, name = "Shock", text = "An instant bolt of lightning at one player.", flags = { "Healer" } },
			{ id = 1310513, name = "Chain Lightning", text = "Lightning that jumps between up to 4 players. Don't stand close together.", flags = { "Healer" } },
		},
	},
	["Tidemistress Ca'zass"] = {
		notes = { "Leader of the Strashaz naga, near the cells not far from the entrance. Her Enchantresses cast Polymorph again and again: kill or interrupt them first; a Grounding Totem soaks it.", "She drops Blizzard on the group: move out of it. Frost Nova roots everyone near her: dispel it so no one is stuck in the Blizzard." },
	},
	["Time-Lost Battalion"] = {
		abil = {
			{ id = 1290729, name = "Fel Kindling", text = "Fire bursts around him, then a Magic burn lands on random players for 20 seconds and scorches anyone beside them: dispel it, and keep away from others until then.", flags = { "Magic", "Damage" } },
			{ id = 1290793, name = "Chaos Brand", text = "8 seconds of Fire damage on a player, who leaves fel fire wherever they walk: take it out to the side.", flags = { "Important" } },
			{ id = 1313148, name = "Fel Fire", text = "The fel fire left on the ground burns those in it: step out, and the tank moves Vaelorian off it.", flags = { "Damage" } },
			{ id = 1291019, name = "Metamorphosis", text = "After a 3-second cast he spends 20 seconds in demon form, swinging with fel power. His tank saves a cooldown for it, and the raid keeps its spacing.", flags = { "Tank", "Important" } },
			{ id = 1294592, name = "Chaotic Attack", text = "Chaos missiles fly at random players, each splashing those near where it lands: stay about 10 yards apart.", flags = { "Damage" } },
			{ id = 1291080, name = "Boulder Toss", text = "On a 2-second cast he throws a rock in a straight line ahead, hard enough to kill. Aim him at empty ground, and nobody crosses the lane ahead of him.", flags = { "Deadly" } },
			{ id = 1291107, name = "Avalanche Wave", text = "His 4-second stomp knocks every player upward, with no way to dodge it. Once everyone is back on the ground, heal the raid to full.", flags = { "Healer", "Damage" } },
			{ id = 1313153, name = "Curse of the Mountain", text = "A curse that pins a player in place and deals Shadow damage for 10 seconds. Mages and druids decurse, starting with anyone held in a boulder's path.", flags = { "Curse" } },
			{ id = 1313330, name = "Arcane Bloom", text = "After 5 seconds it bursts into an arcane pool that throws people up: leave the raid at once, and get dispelled once clear.", flags = { "Magic", "Important" } },
			{ id = 1291149, name = "Prismatic Aegis", text = "A shield that soaks a great deal of damage, and she can't be interrupted while it holds. As long as it is up, Arcane damage rains on the raid and slow orbs float toward players: everybody attacks the shield and sidesteps the orbs.", flags = { "Important", "Damage" } },
			{ id = 1291146, name = "Phasic Rend", text = "Her melee strikes deal Arcane damage to the tank and stack up unstable energy. Healers keep that tank near full.", flags = { "Tank" } },
			{ id = 1294121, name = "Time-Lost Arrow", text = "Shots from the archers in each wave. Use area attacks on the soldiers while your main damage goes into the commander.", flags = { "Damage" } },
			{ id = 1289449, name = "Glaive", text = "The huntresses' glaives hit one player, then bounce to others nearby.", flags = { "Damage" } },
			{ id = 1294189, name = "Poison Spear", text = "The dryads' 2-second cast: Nature damage to a player and anyone beside them, and a poison that slows their movement and attacks for 5 seconds.", flags = { "Poison", "Damage" } },
		},
	},
	["Titanosaur"] = {
		notes = { "A huge devilsaur at the great gate on the west side; it comes out through the gate. It is usually the first big pull: clear the creatures around it first.", "Terrifying Roar sends everyone near it running in fear: a Tremor Totem, Fear Ward or Berserker Rage helps. Stay out from behind it, where its tail knocks players back.", "Optional. It drops two of its items each kill." },
		abil = {
			{ id = 1294312, name = "Mighty Blow", text = "A heavy blow on the tank that knocks them back.", flags = { "Tank" } },
			{ id = 1294313, name = "Terrifying Roar", text = "Everyone near it runs in fear for 5 seconds.", flags = { "Important" } },
		},
	},
	["Tracker Stillwind"] = {
		fight = "Tank him in the middle of the open plateau and keep the raid close to him: in his wind, the edge and the entrance are deadly.",
		abil = {
			{ id = 1288961, name = "Multi-Shot", text = "For 4 seconds he faces a random player and shoots a cone of arrows. Sidestep out of it; staying near him makes that step a short one.", flags = { "Damage" } },
			{ id = 1288850, name = "Freezing Arrow", text = "After a 1-second cast, traps drop beneath several players and go active 3 seconds later. Move off yours in time: one freezes you for 6 seconds. The traps remain until the fight ends. One that breaks leaves a patch of ice, with light Frost damage and slower movement inside it, but Howling Wind pushes you far less while you stand there.", flags = { "Important" } },
			{ id = 1285990, name = "Howling Wind", text = "After 3 seconds a wind pushes the raid, gently and then strongly. Anyone pushed over the edge or through the entrance dies, so gather at the center and walk into the wind. Standing in the ice a broken trap leaves cuts the push by 65%. While the wind lasts he is immune to damage: stop attacking.", flags = { "Deadly" } },
			{ id = 1287976, name = "Serrated Barb", text = "A quick half-second cast that strikes one player and leaves them bleeding for 15 seconds. Heal them through it.", flags = { "Healer", "Bleed" } },
			{ id = 1288908, name = "Pierce Armor", text = "The tank's armor drops by 75% for 15 seconds: swap tanks.", flags = { "Tank" } },
			{ id = 1294274, name = "Frosted Armaments", text = "Frost on his weapon until fire takes its place: his swings can chill the tank, with 15 seconds of Frost damage and slower movement that stack.", flags = { "Tank", "Healer" } },
			{ id = 1294270, name = "Fiery Armaments", text = "Fire on his weapon until frost takes its place: his swings can burst for Fire damage on the tank and anyone beside them.", flags = { "Tank", "Damage" } },
			{ id = 1289375, name = "Biting Chill", text = "The peaks' freezing wind, for the whole fight: light Frost damage and slower movement for everyone. Heal through it.", flags = { "Healer" } },
			{ id = 1288972, name = "Enrage", text = "Late in the fight he enrages: more Physical damage and faster attacks for the rest of the fight.", flags = { "Enrage", "Tank" } },
		},
	},
	["Tunnelweb Matriarch"] = {
		notes = { "A rare spider, listed here as a best guess. Where it spawns is not known yet." },
	},
	["Tuten'kash"] = {
		abil = {
			{ id = 12251, name = "Virulent Poison", text = "Poisons a player for Nature damage every few seconds. Cure it.", flags = { "Poison" } },
		},
	},
	["Twilight Lord Kelris"] = {
		notes = { "Clear the cultists around him one group at a time before pulling him.", "The braziers of the sanctum open the way to Aku'mai; each one lit calls a wave of enemies, so rest between them." },
		abil = {
			{ id = 8399, name = "Sleep", text = "Puts everyone near him to sleep for up to 10 seconds. Damage wakes a sleeper.", flags = { "Magic", "Important" } },
			{ id = 15587, name = "Mind Blast", text = "Shadow damage on a player (1.5-second cast).", flags = { "Interruptible" } },
		},
	},
	["Umbra"] = {
		notes = { "A rare that comes with five Saltscale Murlocs. Their attacks make you bleed, and together they hurt fast.", "Umbra makes its target bleed with Rend, as the murlocs do: kill it quickly, then the murlocs." },
		abil = {
			{ id = 1283423, name = "Rend", text = "Makes its target bleed, as the murlocs' attacks do.", flags = { "Bleed" } },
		},
	},
	["Umbrinoth"] = {
		notes = { "Needs Honored with The Watchers before it can be fought. The raid's trash raises it to Friendly; the first five bosses and the Unsullied Owl Statuettes do the rest. The key: those five bosses' Corrupted shards make a Corrupted Gemstone, which starts Secret of the Barrow Deeps. With an Intricate Filigree, sold by Nelanna Keeneye at Honored, it becomes the Brooch of the Wardens, which opens the way to the last bosses.", "A hidden boss. Defeat Sonya Darkhallow, then resurrect her: once she has spoken, she opens the way to him. The raid's achievement does not count him." },
		abil = {
			{ id = 1295687, name = "Infernal Slash", text = "Fire damage in front of him, split among everyone it hits. Each hit makes those players take 50% more from the next one, stacking, for 20 seconds.", flags = { "Tank", "Damage" } },
			{ id = 1296016, name = "Marks of the Legion", text = "He marks two players at once, one with Mark of Doom and one with Mark of Chaos. The marks last 10 seconds unless removed.", flags = { "Important" } },
			{ id = 1295704, name = "Mark of Doom", text = "A curse: remove it within 10 seconds or the player dies. Removing it sets off a Shadow blast on the players near them, so move away from the raid before it is removed. Mages and druids remove curses.", flags = { "Curse", "Deadly" } },
			{ id = 1295767, name = "Mark of Chaos", text = "For 10 seconds a Legion Flame appears where the marked player stands, every second. When the mark runs out, an Infernal appears there.", flags = { "Magic", "Important" } },
			{ id = 1295719, name = "Rain of Chaos", text = "Fire rains on an area for 6 seconds, hurting everyone in it every half second: move out.", flags = { "Damage" } },
			{ id = 1289125, name = "Berserk", text = "At about 8 and a half minutes he goes berserk for the rest of the fight, attacking much faster and hitting far harder: kill him before then.", flags = { "Enrage", "Deadly" } },
		},
	},
	["Unbound Spirit"] = {
		notes = { "An elemental, fought before Varrox Bleakhoof. Elder Bramblesnap, a friendly furbolg, starts it.", "The Spirit and its three Profane Totems start out immune. Bramblesnap makes the totems breakable one at a time: break each as he does." },
	},
	["Unstable Sentinel"] = {
		notes = { "Malfunction winds up for 2 seconds, then hits everyone within 25 yards every 2 seconds for 6 seconds: ranged stay beyond 25 yards, melee step out as the cast starts.", "Angry Tomes come out of the buildings as you approach: clear them before the fight." },
		abil = {
			{ id = 1241329, name = "Malfunction", text = "A 2-second cast, then for 6 seconds arcane energy hits everyone within 25 yards every 2 seconds, for about 140 damage each time. Ranged players, stay beyond 25 yards; melee, step out during the cast.", flags = { "Deadly" } },
		},
	},
	["Var'Taka"] = {
		notes = { "The Brinescale naga's leader. Two Brinescale Priestesses fight beside the boss and heal it: kill or crowd-control them first. Naga are humanoids, so Polymorph and Sap work.", "Harpoon pulls a player to the boss.", "A glowing pearl near the boss, once it is dead, opens the barrier ahead." },
		abil = {
			{ id = 15284, name = "Cleave", text = "Hits the tank and the players beside it. Keep everyone else away from the front.", flags = { "Tank", "Damage" } },
			{ id = 1282615, name = "Harpoon", text = "Throws a harpoon at a random player and pulls them to the boss.", flags = { "Important" } },
		},
	},
	["Varrox Bleakhoof"] = {
		notes = { "A demon, the highest-level boss seen so far; his kill is the one the game counts for the dungeon.", "To reach him, drop through the hole behind the Blackmaw Behemoth: you land in the pool in front of him. An updraft there takes you back up.", "Drops the Head of Varrox Bleakhoof, for Blackmaw Reclamation, and, rarely, the Mark of Xavius, for In Demand - Titan Relics." },
	},
	["Vectus"] = {
		abil = {
			{ id = 13376, name = "Fire Shield", text = "A shield of fire around him that keeps burning everyone close by.", flags = { "Healer" } },
		},
	},
	["Venomridge"] = {
		notes = { "A great diemetradon on the plain south of the tar pits, near the yellow crystals.", "Its Poison Bolt Volley poisons the whole group: cure it or drop a Poison Cleansing Totem, and keep apart. Players in melee range get trampled as well.", "Optional, but the Alliance's Panic at the Digsite needs it dead." },
		abil = {
			{ id = 3604, name = "Tendon Rip", text = "Tears at the tank's legs: slower movement for 8 seconds.", flags = { "Tank" } },
			{ id = 1310365, name = "Poison Bolt Volley", text = "Nature damage to everyone near it, then more every 3 seconds for 15 seconds. Cure it, or use a Poison Cleansing Totem.", flags = { "Healer", "Poison" } },
		},
	},
	["Verdan the Everliving"] = {
		notes = { "A massive plant creature; optional." },
		abil = {
			{ id = 8142, name = "Grasping Vines", text = "When his target is close, he knocks down and roots everyone near him for 10 seconds. Ranged players, keep your distance.", flags = { "Important" } },
		},
	},
	["Viktor the Vile"] = {
		notes = { "Clear the house and the statue, click the fireplace and survive the waves: he comes after the last flesh golem.", "He poisons his target and hits hard. Bring mana potions for the waves before him." },
		fight = "Clear the house and the statue, click the fireplace and survive the waves. He comes after the last flesh golem.",
	},
	["Vitrix"] = {
		notes = { "A poison raptor. Its poison can be cured, and it can be stunned.", "Poison Shock hits everyone near its target: melee, spread out around it. It also lands a hard hit on the tank now and then.", "It has no items of its own: what it was seen dropping, one a kill, is Cinder's, Snowtalon's and Bolt's." },
		abil = {
			{ id = 1312869, name = "Leech Poison", text = "Poisons a player and drains their health every 2 seconds for 16 seconds.", flags = { "Poison" } },
			{ id = 1312870, name = "Poison Shock", text = "Nature damage to its target and everyone within 10 yards of them.", flags = { "Damage" } },
		},
	},
	["War Master Voone"] = {
		abil = {
			{ id = 16075, name = "Throw Axe", text = "Throws an axe at a player, stunning them." },
		},
	},
	["Weaver"] = {
		notes = { "Appears in the pit with Dreamscythe once Jammal'an is dead. The two fight together." },
	},
	["Well of Sorrow"] = {
		abil = {
			{ id = 1293569, name = "Merciless Flood", text = "A room-wide Frost hit after a 2-second cast. There is nowhere to stand clear of it, so it is all on the healers: everyone full again before the next.", flags = { "Damage", "Healer" } },
			{ id = 1293599, name = "Hydraulic Press", text = "A Frost blast at the tank, besides its normal blows. Frost resistance gear and healing with no gaps carry the tank through.", flags = { "Tank" } },
			{ id = 1293604, name = "Violent Swell", text = "Its answer to an empty melee range: Frost on all of you, over and over, until someone is back beside it. A tank that never steps away means it never comes.", flags = { "Tank", "Deadly" } },
			{ id = 1293537, name = "Power Overwhelming", text = "The moonwell's power on three players: free casting, and 3% more haste for each stack. A new stack every 3 seconds hits them and all within 8 yards with Frost, so they stand alone. Casters and healers, spend freely while it lasts. Stand in a green puddle to clear the stacks; 30 seconds pass before they build again.", flags = { "Important", "Damage" } },
			{ id = 1293383, name = "Fel Drenched", text = "What a green puddle gives you: no Power Overwhelming stacks, and none for 30 seconds after. A puddle clears only one player, so the healers choose who goes.", flags = { "Important" } },
			{ id = 1293401, name = "Summon Corrupted Tear", text = "Three come with each cast. Spread out their deaths so no two puddles touch.", flags = { "Important" } },
		},
	},
	["Witherfang"] = {
		notes = { "Nothing special on the boss itself: clear the other spiders of the courtyard first, or they join the fight." },
	},
	["Withermaw"] = {
		notes = { "The clan's great bear, the rotting bear of the Festering Grotto. It may leave pools of lava (a best guess, not yet seen in a run): fight out of them.", "Drops the Claws of the Great Bear for Claws That Rend, Tusks that Gore." },
	},
	["Zerillis"] = {
		abil = {
			{ id = 12551, name = "Frost Shot", text = "Shoots a player for extra Frost damage and slows them." },
			{ id = 6533, name = "Net", text = "Throws a net that roots a player in place for a short time." },
		},
	},
	["Zevrim Thornhoof"] = {
		abil = {
			{ id = 22651, name = "Sacrifice", text = "He sacrifices one player: that player is stunned and steadily loses health, so heal them.", flags = { "Healer", "Important" } },
		},
	},
	["Zul'Alai"] = {
		notes = { "An undead troll. About halfway through the fight he swears his Undying Oath: faster attacks, and he heals until he dies. Save cooldowns for it, and keep everyone topped up for Monstrous Slam.", "Monstrous Slam can be interrupted." },
		abil = {
			{ id = 1282504, name = "Monstrous Slam", text = "A 2-second cast, then Physical damage to everyone near him and a 3-second stun.", flags = { "Healer", "Interruptible" } },
			{ id = 1282519, name = "Rotted Strike", text = "Physical damage to a few players near him, and slower attacks and movement for 10 seconds.", flags = { "Damage" } },
			{ id = 1282511, name = "Undying Oath", text = "A 1-second cast on himself: faster attacks, and he heals a share of his health every few seconds until he dies.", flags = { "Enrage", "Important" } },
		},
	},
}

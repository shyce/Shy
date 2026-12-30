-- Generated file. Do not edit by hand.
local _, ns = ...
ns.data = ns.data or {}
-- What to know about each dungeon and raid beyond the game's data, by instance:
-- order: its bosses in the order you meet them, by their places in ns.data.dungeons. notes: getting in.
-- roughDoor: the way in is only roughly known.
-- bosses, by place in ns.data.dungeons: npc, display (where ns.data.dungeons has 0), called (its name in play, where the game's list has another),
-- kind (summon: brought out by you; optional; rare: not always there; one: one of several each run),
-- rough (its place is only roughly known), where, start (the steps to bring it out), plan (the fight),
-- does ({ spell, cues, what to do about it }; cues as in ns.data.dungeonSpells).
-- points: other places worth a mark. kind: a picture's subject. at: north:west:up in the world, yards,
-- with ; between several. each: a sentence for each of several. boss: the boss it brings out.
ns.data.dungeonGuide = {
[34]={
  order="4,1,2,3,5",
},
[36]={
  order="1,3,2,4,6,7,5,8",
},
[48]={
  bosses={
    [7]={start={"Kill Twilight Lord Kelris.","Light the four fires round the statue, one at a time. Each brings a wave.","The door behind the statue opens after the fourth."}},
  },
  points={
    {kind="fire",name="Fires of Aku'mai",says="Light these after Kelris, one at a time.",at="-813.5:-158.5:-24.5;-813.6:-170.5:-24.5;-824:-170.4:-24.5;-823.9:-158.5:-24.5",boss=7},
    {kind="stone",name="Fathom Stone",says="Under water. Clicking it brings out Baron Aquanis, for a Horde quest.",at="-782:-63.6:-45.1"},
  },
},
[70]={
  order="2,1,3,4,5,7,6,8",
  bosses={
    [3]={start={"Join the Gni'kiv Medallion and The Shaft of Tsol into the Staff of Prehistoria.","Use the staff on the keystone to open her door."}},
    [8]={start={"Use the altar in his room together."}},
  },
  points={
    {kind="key",name="Keystone",says="Use the Staff of Prehistoria here to open Ironaya's door.",at="-234.7:239.6:-50.9",boss=3},
    {kind="rune",name="Altar of the Keepers",says="Wakes the Stone Keepers. Their deaths open the way on.",at="104.8:272.5:-26.5"},
    {kind="rune",name="Altar of Archaedas",says="Wakes Archaedas.",at="96.5:269.1:-52.1",boss=8},
  },
},
[109]={
  bosses={
    [1]={kind="summon",start={"Click the six statues on the balcony above him in the right order: south, north, southwest, southeast, northwest, northeast.","A wrong one starts you over.","He's in the pit in the middle."}},
    [2]={kind="summon",start={"Someone needs the Egg of Hakkar, from the quest chain in Tanaris.","Use the egg in the middle of the room.","Kill the Hakkari Bloodkeepers and take their blood.","Put out the four eternal flames with it."}},
  },
  points={
    {kind="statue",name="Atal'ai Statue",says="Click all six in order to bring out Atal'alarion.",at="-515.6:95.3:-148.7;-419.8:94.5:-148.7;-491.4:136:-148.7;-491.5:53.5:-148.7;-443.9:136.1:-148.7;-443.4:53.8:-148.7",boss=1,each={"First: south","Second: north","Third: southwest","Fourth: southeast","Fifth: northwest","Sixth: northeast"}},
    {kind="fire",name="Eternal Flame",says="Put all four out with Hakkari Blood.",at="-436:249.4:-90.8;-498.7:250.4:-90.8;-498.1:302.5:-90.8;-435.4:302:-90.8",boss=2},
  },
},
[129]={
  bosses={
    [1]={kind="summon",start={"Ring the gong and kill what comes.","Do it again. He comes with the last ring."}},
  },
  points={
    {kind="gong",name="Gong",says="Brings waves, then Tuten'kash.",at="2552.4:857:51.5",boss=1},
  },
},
[209]={
  order="3,4,5,6,7,1,2,8",
  notes={"The Sacred Mallet drops from Qiaga the Keeper in the Hinterlands. The altar on top of Jintha'Alor turns it into the Mallet of Zul'Farrak."},
  bosses={
    [2]={kind="summon",start={"Bring the Mallet of Zul'Farrak. One of you is enough.","Strike the gong at the south end of the pool."}},
  },
  points={
    {kind="gong",name="Gong of Zul'Farrak",says="Strike it with the mallet to bring out Gahz'rilla.",at="1650.9:1171.9:10.9",boss=2},
    {kind="key",name="Troll Cages",says="Opening one starts the fight on the stairs. The key is on the executioner.",at="1886.9:1298.9:48.2"},
  },
},
[229]={
  order="1,2,3,15,4,5,6,7,8,9,10,11,12,14,13",
  bosses={
    [5]={kind="summon",start={"Take Omokk's Head from Highlord Omokk.","Pick up a Roughshod Pike from the rack.","Use them at the pile of skulls.","Hold out against the waves. He comes last."},plan={"Click the pike during the waves to hurt or remove the ogres. It's ready again every 30 seconds or so."}},
    [10]={start={"Clear the seven rooms with runes in the hall. That opens his door.","Use the altar, then kill the Incarcerators round him."}},
    [14]={kind="summon",start={"Use the brazier from the dungeon set quests here."}},
    [15]={kind="summon",start={"Use the brazier from the dungeon set quests here."}},
  },
  points={
    {kind="kill",name="Challenge to Urok",says="Use the pike and Omokk's Head here.",at="-14.3:-395.7:48.5",boss=5},
    {kind="loot",name="Roughshod Pike",says="You need one to call Urok Doomhowl.",at="-36.3:-589.6:31",boss=5},
    {kind="rune",name="Rune",says="Clear this room. All seven open Emberseer's door.",at="125.4:-340.5:70.9;155.3:-353:70.8;124.8:-298:70.9;155.3:-286.1:70.9;215.2:-334.7:76.8;228.8:-301.5:76.9;192.7:-258.4:76.9",boss=10},
    {kind="fire",name="Father Flame",says="In the rookery. It brings out Solakar Flamewreath, after some waves.",at="76:-334.7:91.5"},
  },
},
[230]={
  order="10,1,2,3,6,7,9,8,17,4,5,11,12,13,15,14,16,18,19,20,21,22",
  bosses={
    [5]={kind="summon",start={"Bring the Banner of Provocation, from the dungeon set quests.","Use it in the Ring of Law while you're being sentenced.","He comes instead of the usual boss."}},
    [13]={kind="summon",start={"In the Grim Guzzler, go to the storeroom on the left.","Break all three kegs. He comes with three guards."}},
    [17]={start={"Open all twelve relic coffers. Their keys drop from the dwarves here.","Watchman Doomgrip and his constructs come out after the last."}},
    [20]={start={"Kill a Shadowforge Flame Keeper in the Lyceum and take the torch.","Light a brazier with it, then do the same for the other one.","His doors open, and the Lyceum stops filling up."}},
  },
  points={
    {kind="loot",name="Thunderbrew kegs",says="Break all three to bring out Hurley Blackbreath.",at="915.7:-149.3:-49.8",boss=13},
    {kind="fire",name="Shadowforge Brazier",says="Light both with torches from the Flame Keepers. They open the way to Magmus.",at="1330.1:-508.9:-88.9;1431.1:-508.9:-88.9",boss=20},
    {kind="key",name="The Shadowforge Lock",says="Needs the Shadowforge Key.",at="615.6:-49.8:-60.1"},
  },
},
[289]={
  bosses={
    [1]={kind="summon",start={"Have the Blood of Innocents.","Go to the porch beside the Chamber of Summoning.","Use the blood on the brazier. The gate shuts, so get everyone in first."}},
    [6]={kind="summon",start={"Use the brazier from the dungeon set quests here."}},
  },
  points={
    {kind="fire",name="Brazier of the Herald",says="Blood of Innocents here brings out Kirtonos.",at="325.1:93.6:101.6",boss=1},
    {kind="key",name="Viewing Room",says="Its key drops from Rattlegore.",at="174.4:77.9:104.8"},
  },
},
[309]={
  bosses={
    [5]={kind="summon",start={"An alchemist makes the Gurubashi Mojo Madness. The recipe is on the tablet here.","Use it on the brazier. One of four bosses comes."}},
    [7]={kind="summon",start={"Bring a Mudskunk Lure and someone who can fish at 350, lures counted.","Fish with it in the river."}},
    [8]={start={"Strike the Gong of Bethekk in her temple."}},
  },
  points={
    {kind="gong",name="Gong of Bethekk",says="Calls High Priestess Arlokk.",at="-11569.2:-1627.9:41.3",boss=8},
    {kind="fire",name="Brazier of Madness",says="Use the Gurubashi Mojo Madness here.",at="-11887.1:-1889.8:63.5",boss=5},
    {kind="book",name="Tablet of Madness",says="Teaches alchemists the recipe.",at="-11910.4:-1917:71.7"},
  },
},
[329]={
  order="1,18,7,2,3,5,20,6,15,4,17,16,11,9,19,14,8,10,12,13",
  bosses={
    [17]={kind="summon",start={"Kill the Stratholme Courier near Ezra Grimm's shop for postbox keys.","Open three postboxes. He comes with the third."}},
    [20]={kind="summon",start={"Use the brazier from the dungeon set quests here."}},
  },
  points={
    {kind="mail",name="Postbox",says="Opening three brings out Postmaster Malown.",at="3651.6:-3165.2:128.2;3662.8:-3629.7:138.5;3660.3:-3476.3:138.4;3500.4:-3295.6:131;3567.3:-3351.9:130.7;3682.2:-3401.6:132.8",boss=17,each={"Crusaders' Square","Elders' Square","Festival Lane","Fras Siabi's","King's Square","Market Row"}},
  },
},
[349]={
  order="1,2,4,5,3,6,7,8",
},
[409]={
  bosses={
    [9]={kind="summon",start={"Kill the seven bosses that guard a rune.","Douse each rune with an Aqual or Eternal Quintessence, from Duke Hydraxis in Azshara.","He comes when all seven are out."}},
  },
  points={
    {kind="rune",name="Rune of Kress",says="Magmadar guards it. Douse it once he's dead.",at="1132.1:-1017.3:-186.5",boss=9},
    {kind="rune",name="Rune of Mohn",says="Gehennas guards it. Douse it once he's dead.",at="897.1:-551.5:-204",boss=9},
    {kind="rune",name="Rune of Blaz",says="Garr guards it. Douse it once he's dead.",at="694.2:-495.6:-214.3",boss=9},
    {kind="rune",name="Rune of Mazj",says="Shazzrah guards it. Douse it once he's dead.",at="583.7:-806.7:-205",boss=9},
    {kind="rune",name="Rune of Zeth",says="Baron Geddon guards it. Douse it once he's dead.",at="748.8:-985.2:-178.3",boss=9},
    {kind="rune",name="Rune of Koro",says="Sulfuron Harbinger guards it. Douse it once he's dead.",at="601.7:-1174.6:-196.1",boss=9},
    {kind="rune",name="Rune of Theri",says="Golemagg guards it. Douse it once he's dead.",at="795.5:-974.3:-207.8",boss=9},
  },
},
[429]={
  order="4,3,2,1,5,6,7,9,20,8,10,11,19,12,13,14,15,16,17,18",
  bosses={
    [6]={kind="summon",start={"Use the brazier from the dungeon set quests here."}},
    [10]={start={"Clear the guards at each of the five pylons to shut it down.","His force field drops after the fifth."}},
    [19]={kind="summon",start={"Only a warlock on the last step of the dreadsteed quest can call him.","Beat Immol'thar first. The ritual is done in his prison."}},
  },
  points={
    {kind="rune",name="Pylon",says="Shut down all five to reach Immol'thar.",at="12.9:277.9:-8.9;-92.3:442.7:28.5;121.2:429.1:28.5;78.1:737.4:-24.6;-155.4:734.2:-24.6",boss=10},
  },
},
[2784]={
  order="1,2,3,7,4,5,6",
  roughDoor=true,
  notes={"Wear the Shadowtooth Illusion Ward, or you can't get in. It comes from quests that start in Emerald Sanctuary, Felwood."},
  bosses={
    [1]={npc=226923,display=121733,rough=true,where="Left at the first fork.",does={{460727,"ca","Interrupt it every time, or move out of it."}}},
    [2]={npc=228022,display=121410,rough=true,where="Further along the same path as Grimroot.",does={{462222,"a","Red fog on the ground shows its line. Get off it, in front and behind."},{460401,"a","Runs out in a ring of fire. Don't cross the ring."}}},
    [3]={npc=226922,display=121881,rough=true,where="Back on the main path.",plan={"He's there once Grimroot and the Destructor's Wraith are dead."},does={{462258,"a","Launches his shredder and clears the floor. Get away from where it lands."},{461384,"a","Knocks back everyone around him."}}},
    [4]={npc=227140,display=121845,rough=true,where="The first big cave of the barrow, past the Grommash monument.",plan={"Kill the Dread Lashers and seeds as they come."},does={{460545,"n","Hides in the fog until the lashers and seeds are dead."}}},
    [5]={npc=227019,display=10691,rough=true,where="The bottom of the barrow.",plan={"Walking out of the room afterwards takes you back outside, to the last boss."},does={{460755,"cM","Interrupt it. It cuts your healing."},{462590,"a","Hits everyone near him."}}},
    [6]={npc=227028,display=121966,rough=true,where="Outside, by the Grommash monument.",plan={"He's there once Diathorus is dead."},does={{460119,"","Hits the tank several times in a row."},{460248,"a","Spirits all around him. Keep moving."}}},
    [7]={npc=232632,display=124018,rough=true,where="Appears after Zilbagob is dead.",does={{470280,"a","A strike in front of him that hurts more each time. Trade tanks."},{460699,"a","Step out of the fire."}}},
  },
},
[2789]={
  bosses={
    [1]={where="The dark crater in the south of the Tainted Scar."},
  },
},
[2791]={
  bosses={
    [1]={where="The headland in the middle of the bay."},
  },
},
[2804]={
  bosses={
    [1]={where="The Ravaged Twilight Camp.",start={"Kill the four Storm Menders around him first."},plan={"Always keep someone next to him."}},
  },
},
[2832]={
  notes={"Go in by any of the four portals. Killing a dragon opens a portal to the next.","Green fog on the ground puts you to sleep. Stay out of it."},
  bosses={
    [1]={where="Twilight Grove, Duskwood.",does={{24910,"a","At 75%, 50% and 25% health. Heal everyone up before it."},{24928,"D","Cure it, and stand away from others while you have it."}}},
    [2]={where="Dream Bough, Feralas.",does={{24811,"h","At 75%, 50% and 25% health. Kill the spirits before they reach him, or they heal him."}}},
    [3]={where="Bough Shadow, Ashenvale.",plan={"At 75%, 50% and 25% health he fades and three shades take over. Kill them quickly."},does={{22686,"f","Everyone near him runs in fear for a few seconds."}}},
    [4]={where="Seradane, the Hinterlands.",plan={"At 75%, 50% and 25% health she calls druid spirits. Kill them first."},does={{24819,"a","Jumps from player to player. Spread out."}}},
  },
},
[2856]={
  order="1,2,4,3,5,6,7,8",
  notes={"The way in is a cave behind the Scarlet camp east of Lake Mereldar, in the Eastern Plaguelands."},
  bosses={
    [1]={npc=240811,display=129113,kind="summon",rough=true,where="The abbey in Tyr's Hand.",start={"Ring the bell in the abbey's tower."},plan={"Afterwards you wake up in the prison in New Avalon."},does={{1231836,"a","Whoever has the swarm hurts others close by. Move away from the group."},{1231343,"","Shades strike anyone who stands alone. Stay in pairs."},{1231885,"f","Someone runs in fear."}}},
    [2]={npc=240812,display=127686,where="New Avalon.",plan={"Talk to Fydriel first to learn which two captains are stronger this week.","The captains you kill beforehand can't help her in the fight."},does={{1232390,"","She charges someone. Melee stay away until she's done."}}},
    [3]={npc=240794,display=128013,called="Alexei the Beastlord",where="Right after Solistrasza. Guides don't name the place.",plan={"Split into two groups to share his marks."},does={{1230200,"","You take more Nature damage. The other group takes the next one."},{1230242,"","You take more Fire damage. The other group takes the next one."},{1230255,"r","Move out of the circle, or you're rooted."},{1230319,"e","He gets much stronger when one of his beasts dies."}}},
    [4]={npc=238954,display=126697,where="New Avalon.",plan={"She heals to full twice, so you beat her three times."},does={{1231993,"o","Trade tanks every two stacks."},{1228044,"a","Can't be interrupted. Heal through it."}}},
    [5]={npc=241021,display=127818,called="Mason the Echo",where="The beach, between two pirate ships.",plan={"Spread out behind him.","Nothing hurts him at 75%, 50% and 25%. Fire the ships' cannons at him.","He enrages after six minutes."},does={{1229005,"","Trade tanks when it lands."},{1231592,"C","Lift the curse at once, or they drown."}}},
    [6]={npc=240795,display=127989,where="Right after Mason. Guides don't name the place.",plan={"Fight on the upper level, up the stairs.","Keep Herod and Vishas apart, and kill Vishas last."},does={{1231282,"a","Lava fills the lower level. Stay up the stairs."},{1236265,"a","Moves around the room. Keep out of it."}}},
    [7]={npc=243021,display=128659,where="Right after the Reborn Council. Guides don't name the place.",plan={"Putress walks around the room and helps her."},does={{1232190,"","The tank takes no healing until enough has soaked in. Heal hard."},{1232043,"e","She gets faster the more hurt you all are. Keep everyone's health up."}}},
    [8]={npc=241006,display=126218,where="The Forbidding Expanse, in the north-east.",plan={"He's the last one, and he enrages after six minutes."}},
  },
  points={
    {kind="bell",name="The abbey bell",says="Ring it to bring out Balnazzar.",at="1576:-5574:181",boss=1,rough=true},
  },
},
[2875]={
  order="4,9,10,11,1,2,8,3,7,5,6",
  roughDoor=true,
  notes={"Stay close to whoever carries the Floating Firebrand from the entrance. The dark hurts you.","The way in is in Morgan's Plot, Deadwind Pass. Its quest starts at Light's Hope Chapel."},
  bosses={
    [1]={npc=237964,display=126313,rough=true,where="The Slough of Despair. Swim to it through the Upside-down Sinners.",does={{1219387,"a","Fire lands around the room. Keep moving."},{461110,"a","Pulls everyone in, then burns. Run away from it."}}},
    [2]={npc=238024,display=126401,rough=true,where="The back of the lower tomb. She drops in when you walk up.",plan={"Click the spider nests to clear them."}},
    [3]={npc=238428,display=127410,kind="one",rough=true,where="The stage in the upper tomb.",start={"Get the Opera Ticket from a Crypt Dweller or The Gravekeeper in the big crypt.","Give it to Edgar, the stage manager. The show changes every day."},plan={"Don't kill the quilboar until he has burned down the last house."}},
    [4]={npc=238055,display=117615,kind="summon",rough=true,where="The jail.",start={"Find three Mysterious Relics. The sword and the scythe lie around the crypts, and the staff comes from the Crypt Dweller in the Pit of Criminals.","Give each one to its Mysterious Eidolon in the jail."},does={{1219741,"r","Slows and hurts you. Move out."},{1221134,"n","Calls copies of himself."},{1220935,"n","Riders charge across the room. Kill one to make a gap."}}},
    [5]={npc=237439,display=126124,kind="summon",rough=true,where="The Pit of Criminals.",start={"Jump down the well, or come through the tomb.","Read the book on the altar, Dialogues of the Dead."},plan={"He knocks everyone back as he appears."},does={{1217694,"a","His biggest hit. Heal through it and stay out of the way."}}},
    [6]={npc=238678,display=126627,kind="summon",rough=true,where="The jail.",start={"Click the torch on the library wall in the upper tomb. A bookcase opens.","Have a Warlock talk to Alfwhit Grigdert inside.","Talk to him again in the jail."},does={{1221577,"C","Lift the curse quickly."},{1220515,"ca","Interrupt it."}}},
    [7]={npc=238422,display=126701,kind="one",rough=true,where="The stage in the upper tomb.",start={"Get the Opera Ticket from a Crypt Dweller or The Gravekeeper in the big crypt.","Give it to Edgar, the stage manager. The show changes every day."}},
    [8]={npc=238420,display=126687,kind="one",rough=true,where="The stage in the upper tomb.",start={"Get the Opera Ticket from a Crypt Dweller or The Gravekeeper in the big crypt.","Give it to Edgar, the stage manager. The show changes every day."},plan={"Five goblins fight you at once."}},
    [9]={kind="one",rough=true,where="A cell in the jail.",start={"Kill The Warden in the jail for the Portcullis Key.","Open one cell. You can only fight one of the three apprentices each run."}},
    [10]={kind="one",rough=true,where="A cell in the jail.",start={"Kill The Warden in the jail for the Portcullis Key.","Open one cell. You can only fight one of the three apprentices each run."}},
    [11]={npc=238234,display=126561,kind="one",rough=true,where="A cell in the jail.",start={"Kill The Warden in the jail for the Portcullis Key.","Open one cell. You can only fight one of the three apprentices each run."}},
  },
  points={
    {kind="book",name="Dialogues of the Dead",says="Read it to bring out Kharon.",at="-11150:-1722:-28",boss=5,rough=true},
    {kind="key",name="The Warden",says="Drops the key to one apprentice's cell.",at="-11045:-1569:27",rough=true},
  },
},
[2959]={
  order="7,6,1,3,2,4,5,9,8",
  notes={"One of you needs the Dalaran Sewer Key. Its quests start in Southshore for the Alliance and in Tarren Mill for the Horde.","Many creatures in the city are immune to Arcane."},
  bosses={
    [1]={where="Krasus' Landing, in the south-east.",plan={"Fight inside the circle."},does={{1241501,"a","Casts for 3 seconds, then sweeps a beam around. Walk ahead of it."}}},
    [2]={kind="summon",where="Runeweaver Square, behind a barrier.",start={"Kill the Suffused Treants around the square.","Walk up from the east and talk to the mage beside the barrier. They drop it for you."},plan={"Move out of the poison fumes."},does={{1303308,"rM","Roots someone. It can be dispelled."}}},
    [3]={where="The pool garden in front of the Violet Hold.",plan={"Clear the garden before you pull."},does={{1240750,"","Drains a caster's mana."},{1240738,"Mo","Dispel it."}}},
    [4]={called="Arcanic Enigma",where="Walks the market on the Path of Renewal.",plan={"Kill its two Mana Phantoms first."},does={{1240869,"Mz","Dispel it. It turns someone into an animal."}}},
    [5]={where="A corner west of the market. Angry Tomes guard the way.",does={{1241329,"ca","Stun or interrupt it, or it hurts everyone nearby."}}},
    [6]={kind="summon",where="The far east room of the sewers.",start={"Someone needs the Tome of Dalaran. Take the Black Tome from the table in Arugal's room in Shadowfang Keep, once he's dead.","Use it at the blue Leyline Focus crystal in Ambermill, Silverpine Forest.","Clear the room, then have them click the small purple circle on the floor. They keep the tome."},plan={"Ranged players stay more than 30 yards away."},does={{1304473,"C","Lift the curse. You hurt yourself with every hit."},{1327251,"ca","Hits everyone near her. Stay far back."}}},
    [7]={where="The ritual circle in the sewers, past the big pipes.",plan={"Kill the Kirin Tor Necromancers first."},does={{1303264,"eu","He attacks much faster for a while."},{1225423,"","Takes the tank's weapon for 6 seconds."}}},
    [8]={where="It's on the game's list, but no guide has found it yet."},
    [9]={kind="summon",rough=true,where="The Violet Chamber, high in the Violet Citadel.",start={"Kill the other bosses in the city first.","Talk to Archmage Modera, up the steps of the Violet Citadel.","Take her portal up to the Violet Chamber."},plan={"Leaving the room starts the fight over."},does={{1241523,"a","An orb that flies out and comes back. Stay out of its path both ways."},{1303598,"Mz","Turns everyone near him into an animal, then he recovers his mana."},{1303599,"cu","Interrupt it as soon as you're yourself again."}}},
  },
  points={
    {kind="rune",name="The purple circle",says="Click it with the Tome of Dalaran to bring out Lyn the Ignored.",at="219:167:59",boss=6},
    {kind="talk",name="The mage at the barrier",says="Talk to them once the Suffused Treants are dead. They let you in to the Fel Ancient.",at="240:296:96",boss=2},
    {kind="portal",name="Archmage Modera",says="Her portal takes you up to the last boss.",at="354:369.7:109",boss=9},
  },
},
[2998]={
  order="1,2,3,4",
  notes={"You'll find it in the middle of the Wetlands, up the path west of the road."},
  bosses={
    [1]={where="Walks the Lost Marsh.",plan={"Pull it onto dry ground."},does={{1265042,"o","A bleed that also slows you."},{1316382,"a","You miss more while you stand in the dust. Move out."}}},
    [2]={where="Stalker's Thicket, west of the marsh.",plan={"Look for stealthed raptors before you pull.","Kill the two Thicket Hunters first.","It fears everyone near it. Drop a Tremor Totem or be ready to dispel."}},
    [3]={kind="optional",where="North of the Lost Dig Site.",plan={"Pull it away from the Oil Slimes."},does={{1263640,"rM","Roots someone. It can be dispelled."},{7948,"ch","Interrupt it. It heals itself."}}},
    [4]={kind="summon",where="Stands asleep at the Site of the Guardian.",start={"Clear the site around it.","Click the Archival Panel by the column to the right of it. That wakes it up."},plan={"Don't fight near the edge. It knocks you back."},does={{1213464,"a","Slows everyone close to it."}}},
  },
  points={
    {kind="use",name="Archival Panel",says="Click it to wake the Relic Guardian.",at="-3991.3:-1930.7:166",boss=4},
  },
},
[2999]={
  order="1,3,5,2,6,7,4",
  notes={"Hard to find? The Undercity ruins, up the stairs on the left behind the front gate."},
  bosses={
    [1]={npc=250483,display=144189,where="Walks the long lane east of King's Alley with two spiders beside it.",plan={"Kill the two spiders first.","It roams, so wait until it's clear of other packs."},does={{1312869,"Po","Cure it. It drains whoever has it."}}},
    [2]={npc=250631,display=138667,kind="summon",where="The courtyard north-east of the burnt-down house, past the square tower.",start={"From the burnt-down house, go under the square tower into the courtyard.","Click the statue with the glowing red eyes.","Beat three waves that come from the corridors on both sides.","The Abandoned comes with the fourth."},plan={"If the waves stop coming, some undead are stuck in a corridor. Go and kill them."},does={{1310087,"c","Interrupt it. He heals himself with it."},{1289447,"rMa","Roots everyone close to him."},{12544,"Mu","Slows whoever hits him."}}},
    [3]={npc=250660,display=144188,called="The Baron",where="South down the lane past three Ghostly Citizens, then right into the passage.",plan={"Tank him with your back to a wall."},does={{17307,"t","Stuns the tank for 6 seconds and he picks someone else. Taunt him back right after."},{15550,"a","Hurts everyone close to him."},{1222574,"c","Hits one player hard with shadow."}}},
    [4]={npc=255699,kind="rare",where="The west side of the city, when he's there at all.",plan={"Type /target Lordaeron Captain at the entrance to see if he's up.","He's friendly to the Alliance. Only the Horde can fight him."}},
    [5]={npc=256035,display=139455,kind="summon",where="The burnt-down house in the south-west, by the round tower.",start={"Behind The Baron, climb the broken pillar and hop over the low wall. Dismiss pets first.","Go west to the burnt-down house and clear everything around it.","Drink up, then click the fireplace inside.","Beat five waves of undead. Viktor jumps out from behind the hearth after them."},plan={"The waves come quickly. Save your big cooldowns for the later ones."},does={{1312869,"Po","Cure it. It drains whoever has it."}}},
    [6]={npc=256097,display=144170,where="Walks the north-west of the city, by Market Street.",plan={"Leave the courtyard by its north-west tower, turn right and jump through the big window.","Clear the ghouls around him first, and tank him against a wall."},does={{19645,"Mu","Spells do nothing to him for a few seconds. Hit him with weapons."},{14099,"","Knocks the tank back. Stand with your back to a wall."}}},
    [7]={npc=250657,display=144175,where="The summoning circle in the fenced graveyard, through two iron gates south of Bjork.",plan={"Clear the five to seven elites around the circle before you pull him.","Look for Edward's body in the graveyard afterwards. It's part of a quest."},does={{1314281,"ca","Interrupt it, or step out of the fire."},{20322,"u","Burns whoever hits him up close."}}},
  },
  points={
    {kind="fire",name="The fireplace",says="Click it to bring out Viktor the Vile.",at="1507.7:387.7:62",boss=5},
    {kind="statue",name="The red-eyed statue",says="Click it to bring out The Abandoned.",at="1593.7:357.7:62",boss=2},
    {kind="crest",name="Crest of Lordaeron",says="Lies in one of five places each run, and everyone in the group can take one. It starts a quest for both sides.",at="1806.9:419.4:65;1764.7:333.7:64;1622.7:389.7:82;1620.7:92.7:82;1529.4:173.1:64",each={"In the mausoleum in the north-west corner","In the domed tower east of Bjork","On top of the tower by The Abandoned","On top of the round tower by the spiders","Behind the small door in the domed crypt. A banshee comes out"}},
  },
},
[3065]={
  order="1,2,3,4",
  notes={"The way in is the open door on the left as you walk into the High Seat, in Ironforge."},
  bosses={
    [1]={where="Walks the great hall of Anvilmar's Rest.",plan={"Clear the packs of spirits before you pull him."},does={{1222574,"c","Interrupt it."},{1292602,"C","Lift the curse. It slows your attacks and casts."}}},
    [2]={npc=261316,display=1070,called="Magmatus",where="The far end of the lava cave behind the east burial hall.",plan={"Climb the fallen slab in the east burial hall to get into the cave.","Kill the Dark Iron Summoner beside him first. Pull it around a corner."},does={{1293228,"Mo","Dispel it. It keeps burning."},{1248008,"a","Step back when he casts it."}}},
    [3]={where="The hall with the pillars, through the cave's west tunnel.",plan={"Pull him into the tunnel and stand with your back to its wall."},does={{1334649,"","Knocks the tank away. A wall behind you stops it."},{1328028,"t","Charges someone and stuns them."}}},
    [4]={where="The round Reliquary of Kings, north over the bridge.",plan={"Kill the Dark Iron Looters first, or his shout sends you running into them.","Two Lesser Stone Golems fight beside him.","Loot the vaults afterwards. A lever in one opens the way back to the start."},does={{1270811,"fa","Everyone close to him runs in fear."},{1294426,"o","Makes the tank bleed."}}},
  },
  points={
    {kind="go",name="The fallen slab",says="Climb it to get into the lava cave.",at="72:-169:490",boss=2},
  },
},
}

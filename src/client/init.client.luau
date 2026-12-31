--!strict
-- Client entry point. Controllers go in this folder (ui/, vfx/, sfx/) and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

print(`[Client] {Config.GameName} loaded`)

-- Events the server sent before anyone listened go to each event's first listener only. For a late joiner those are the
-- other players' cards, which only the icons over their heads draw (#17), so they listen before the HUD.
local CardIcons = require(script.ui.CardIcons.CardIcons)
CardIcons.start()
-- Who a thrown Curse is on, with hands on (#109): the only listener of that event, so everything else asks it.
require(script.Curses).start()
-- HUD, storm wall and placeholder fire and hit effects (#7). HudPreview only runs in Studio when asked to.
require(script.ui.HudController).start()
require(script.vfx.FxController).start()
require(script.ui.HudPreview).start()

-- Draft screen, the card icons' rounds, and kill feed (#17). DraftPreview only runs in Studio when asked to.
require(script.ui.Draft.DraftController).start()
CardIcons.followRounds() -- after the HUD, which needs a late joiner's first RoundState
require(script.ui.KillFeed.KillFeed).start()
-- Your own knockouts: the pop-up, and the "bonked by" card when you are out (#278).
require(script.ui.Knockouts.Knockouts).start()
require(script.ui.Draft.DraftPreview).start()
-- The match hand (#105, #109): the card bar on the server's hand. Nothing while hands are off, or while the
-- Studio preview above deals its own cards to the same bar.
require(script.ui.CardBar.HandClient).start(
	Config.Hands.Enabled and not require(script.ui.Draft.DraftPreview).enabled()
)
-- The next-map vote after the awards (#129), drawn from #128's events.
require(script.ui.MapVote.MapVoteController).start()

-- Confetti knockouts and the spectator camera (#19), after CardIcons: its bar shows the watched player's cards.
require(script.vfx.Knockout).start()
require(script.Camera.Spectate).start()
-- #136: the camera faces the spawn pad's way at each spawn, and follows the current body when handed back.
require(script.Camera.SpawnFacing).start()
-- #158: our animation set on your own character (it replicates to everyone): locomotion, fire, reload, flinch, card.
require(script.Animation.PlayerAnimations).start()

-- Weapon input and placeholder shots (#4, #12). Started after the HUD and effects it calls into.
require(script.Weapons.BlasterController).start()
-- Weapon swap and pistol reload sounds (#178).
require(script.Weapons.WeaponSounds).start()
-- Dodge input and the local dash (#12).
require(script.Weapons.DodgeController).start()
-- Settings, touch buttons, aim on touch and gamepad, and the dodge animation (#18). After combat input exists.
require(script.ui.Settings.SettingsController).start()
require(script.Input.TouchControls).start()
require(script.Input.AimController).start()
require(script.Animation.DodgeLean).start(require(ReplicatedStorage.Shared.Remotes).Dodged)
-- Air jumps for Triple Jump (#66), on Space, gamepad A and the touch JUMP button, and the banana peel spin. After
-- TouchControls and AimController.
require(script.Movement.AirJumpController).start()
require(script.Movement.SpinController).start()
-- The slow fall for Gravity Is Optional (#205), while jump is held.
require(script.Movement.GlideController).start()
-- Pushes from map pieces (#101): the server decides them, this client moves its own body.
require(script.Movement.PushController).start()
-- The Kitchen's spinning plate (#244): turns it from the server clock and lets it carry this body.
require(script.Movement.PlateController).start()
-- Skin picker (#30): the main menu mounts it; SkinPickerPreview shows it alone in Studio when asked to.
require(script.ui.SkinPicker.SkinPickerController).start()
-- The held weapon in first person and its motion (#82).
require(script.vfx.Viewmodel.Viewmodel).start()
-- The Rivals-style weapon strip: ammo, weapon name and the weapon slots, shown with the held weapon (#82).
require(script.ui.WeaponBar).start()
require(script.ui.Crosshair).start() -- where the next shot goes, on touch and PC (#254)

-- Practice Range (#24): targets, dummies and the stats board; runs only in the range place.
require(script.Range.RangeController).start()

-- Pack opening (#111). Before the menu, whose PACKS button opens it.
require(script.ui.Packs.PacksController).start()

-- Main menu and mode picker (#52), on top of the HUD until PLAY is pressed. After Settings, so its defaults are set.
require(script.ui.MainMenu.MenuController).start()
-- The menu's theme, the match's music and the lunch crowd (#11). After the menu, so a player who joins hears its theme.
require(script.sfx.Music).start()

-- The match-end awards (#25), after the menu: a player who joins during match end is in it and must not see them.
require(script.ui.Awards.AwardsController).start()

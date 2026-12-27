"""Microwave Kitchen graybox (I-100, tasks 2 and 3): writes graybox.luau from the layout data.

    bash plan/all.sh                                    (every layout check; checks.py also places the bot nodes)
    python3 make_graybox.py && stylua graybox.luau

Reads plan/layout.py (positions, pads, centres), plan/palette.py (colours) and plan/bots.json (bot nodes and links).
graybox.luau holds every row, so it runs on its own in Studio (Edit). It renames the last build to a dated backup, and
stops without changing anything once the map has art in it or has moved to ServerStorage.Maps.
Roblox space: X east, Y up, Z south, 1 stud = 1 cm, floor top y = 0. yaw = degrees clockwise seen from above."""
import hashlib, json, math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'plan'))
from layout import *  # noqa: E402,F403
from palette import GLOW, RAMPS  # noqa: E402

R = {k.split(' (')[0]: v for k, v in RAMPS.items()}
G = {k.split(' (')[0]: v for k, v in GLOW.items()}
WALNUT, TEAL, ENAMEL, RASP, STEEL = R['Walnut'], R['Teal tile'], R['Enamel'], R['Raspberry'], R['Steel']
BLUE, APRICOT, BREAD, POPCORN = R['Blueberry'], R['Apricot'], R['Bread'], R['Popcorn']
COCOA, FROST, GLASS = R['Cocoa'], R['Frost'], R['Dark glass']
rows = []


def n(v):
    v = round(float(v), 4)
    return str(int(v)) if v == int(v) else repr(v)


def add_row(folder, name, shape, x, y0, z, sx, sy, sz, color, yaw=0.0, flags='', cover=''):
    """x, z = centre, y0 = bottom. shape: box or cyl (upright). flags: s solid, n no shadow, e Neon, i invisible, g glass"""
    rows.append((folder, name, shape, n(x), n(y0 + sy / 2), n(z), n(sx), n(sy), n(sz), n(yaw), color[1:], flags, cover))


def shell(name, x, y0, z, sx, sy, sz, color, flags='sn'):
    add_row('01_Shell', name, 'box', x, y0, z, sx, sy, sz, color, flags=flags)


def span(name, x0, x1, y0, y1, z0, z1, color, flags='sn'):
    shell(name, (x0 + x1) / 2, y0, (z0 + z1) / 2, x1 - x0, y1 - y0, z1 - z0, color, flags)


# A Sauce Trail splat lies 0.09 above what its ray hits, and dressing is not hit: a floor mark has to stay under that.
MARK_TOP = 0.07


def art(group, name, x, y0, z, sx, sy, sz, color, yaw=0.0, shape='box', flags='n'):
    add_row('04_Dressing/' + group, name, shape, x, y0, z, sx, sy, sz, color, yaw, flags)


# ---- 01_Shell: flush floors, tiled walls, the fridge room, the glass guard, the invisible wall over it, the roof ---------
cx0, cx1, cz0, cz1 = CAV
span('Worktop_W', X0, cx0, -4, 0, Z0, Z1, WALNUT[1], 's')
span('Worktop_E', cx1, X1, -4, 0, Z0, Z1, WALNUT[1], 's')
span('Worktop_N', cx0, cx1, -4, 0, Z0, cz0, WALNUT[1], 's')
span('Worktop_S', cx0, cx1, -4, 0, cz1, Z1, WALNUT[1], 's')
span('Floor_Microwave', cx0, cx1, -4, 0, cz0, cz1, GLASS[2], 's')
a = ALCOVE
top = FR['inh']
span('Wall_N', X0 - 2, X1 + 2, -4, 60, Z0 - 2, Z0, TEAL[1])
span('Wall_E', X1, X1 + 2, -4, 60, Z0, Z1 + 2, TEAL[1])
span('Wall_W_North', X0 - 2, X0, -4, 60, Z0, a['z0'], TEAL[2])
span('Wall_W_South', X0 - 2, X0, -4, 60, a['z1'], Z1 + 2, TEAL[2])
span('Wall_W_Top', X0 - 2, X0, top, 60, a['z0'], a['z1'], TEAL[2])
span('FridgeRoom_Floor', a['x0'], X0, -4, 0, a['z0'], a['z1'], FROST[0])
span('FridgeRoom_Back', a['x0'] - 2, a['x0'], -4, top + 2, a['z0'] - 2, a['z1'] + 2, FROST[1])
span('FridgeRoom_SideN', a['x0'], X0 - 2, -4, top, a['z0'] - 2, a['z0'], FROST[1])
span('FridgeRoom_SideS', a['x0'], X0 - 2, -4, top, a['z1'], a['z1'] + 2, FROST[1])
span('FridgeRoom_Ceiling', a['x0'], X0 - 2, top, top + 2, a['z0'] - 2, a['z1'] + 2, FROST[1])
span('Guard_S', X0, X1, 0, 15, Z1, Z1 + 0.4, '#DDF3F2', 'sng')
# The tiled walls are solid to y 60, so only the open south side needs an invisible one (over the guard, to y 40).
span('Barrier_S', X0 - 2, X1 + 2, 15, BARRIER_TOP, Z1, Z1 + 4, '#FFFFFF', 'sni')
# The toaster (19 tall) and the jam jar (12.2) are the only tops between 10 and 31, and jump cards get there: fill the air above them.
for c in COVER:
    if c['name'] in BLOCKED:
        add_row('01_Shell', f"Barrier_{c['name']}", c['shape'], c['cx'], c['sy'], c['cz'], c['sx'], BARRIER_TOP - c['sy'], c['sz'], '#FFFFFF', 0, 'sni')
for c in COVER:
    if c['kind'] == 'Roof':
        shell(c['name'], c['cx'], c['y0'], c['cz'], c['sx'], c['sy'], c['sz'], ENAMEL[1], 's')

# ---- 02_Cover: one Part per piece -------------------------------------------------------------------------------------
COLORS = dict(Microwave_Wall=ENAMEL[1], Microwave_Controls=ENAMEL[1], Fridge_Door=ENAMEL[0], Tins=BLUE[0], PopcornBag=APRICOT[1],
              Loaf=BREAD[1], MilkCarton=ENAMEL[0], TeaBox=BLUE[1], CerealBox=APRICOT[1], BowlStack=ENAMEL[1], JamJar=APRICOT[2],
              SaltShaker=ENAMEL[1], SaltShakerWest=ENAMEL[1], Sponge=APRICOT[0], Butter=POPCORN[2], TunaTin=TEAL[0], CookieStack=BREAD[1],
              RollingPin=BREAD[2], Brownie=COCOA[1], ChoppingBoard=BREAD[0], SugarCubes=POPCORN[0], PopcornDrift=POPCORN[1])
for c in COVER:
    if c['kind'] != 'Roof' and c['name'] != 'Toaster':
        add_row('02_Cover', c['name'], c['shape'], c['cx'], c['y0'], c['cz'], c['sx'], c['sy'], c['sz'], COLORS[c['name']], c['yaw'], 's', c['kind'])

# ---- 04_Dressing: only what the graybox needs to read (glows, floor lines, the six test floors, the room behind) ----------
mx, mz = MW['cx'], MW['cz']
kx = MW['controls_x']
zf = MW['z1']
art('Microwave', 'Lamp', mx, 21.4, mz, 20, 0.6, 6, G['Microwave lamp'], flags='ne')
art('Microwave', 'Window', kx, 3, zf + 0.15, 9.4, 23, 0.3, GLASS[1])
art('Microwave', 'Clock', kx, 20, zf + 0.35, 7.4, 4, 0.3, G['Microwave lamp'], flags='ne')
art('Microwave', 'Dial', kx, 9, zf + 0.45, 6, 6, 0.5, BLUE[1])
art('Microwave', 'Trim_S', mx, 24.6, zf + 0.15, 30, 1, 0.3, BLUE[1])
art('Microwave', 'Trim_N', mx, 24.6, MW['z0'] - 0.15, 30, 1, 0.3, BLUE[1])
art('Microwave', 'Vents_N', kx, 3, MW['z0'] - 0.15, 9.4, 12, 0.3, ENAMEL[3])
art('Microwave', 'Vents_W', MW['x0'] - 0.15, 9, mz, 0.3, 13, 22, ENAMEL[3])
art('Microwave', 'Vents_E', MW['x1'] + 0.15, 9, mz, 0.3, 13, 22, ENAMEL[3])
px, pz, pr, py = PLATE['cx'], PLATE['cz'], PLATE['r'], PLATE['y']
for i, (r, col) in enumerate(((pr, RASP[0]), (pr - 0.6, BLUE[2]), (7.0, BLUE[1]), (6.4, BLUE[2]))):
    add_row('03_Hooks/SpinningPlate', f'PlateRing_{i + 1}', 'cyl', px, 0.05, pz, 2 * r, py - 0.05 + 0.015 * (i + 1), 2 * r, col, flags='n')
for k in range(3):
    ang = math.radians(20 + 120 * k)
    add_row('03_Hooks/SpinningPlate', f'PlateMark_{k + 1}', 'box', px + math.cos(ang) * 9.5, 0.05, pz + math.sin(ang) * 9.5, 4, py - 0.005, 1.4, RASP[0],
            math.degrees(ang), 'n')
tx, tz = TO['tray']
tw = TO['trayw']
z0t = TO['cz'] + 8.5
z1t = tz + tw / 2 + 0.6
art('Toaster', 'TrayFrame', tx, 0, (z0t + z1t) / 2, tw + 1.2, 0.03, z1t - z0t, STEEL[2])
art('Toaster', 'TrayEdge', tx, 0, tz, tw, 0.05, tw, RASP[0])
art('Toaster', 'TrayToast', tx, 0, tz, tw - 1.2, MARK_TOP, tw - 1.2, BREAD[1])
for i, dz in enumerate((-3.2, 3.2)):
    art('Toaster', f'Coil_{i + 1}', TO['cx'], 18.9, TO['cz'] + dz, 21, 0.25, 2.6, G['Toaster coil'], flags='ne')
art('Toaster', 'Vent', TO['cx'], 2.6, TO['cz'] + 8.6, 20, 2.6, 0.3, G['Toaster coil'], flags='ne')
b = FR['blast']
fz = FR['z']
for nm, x0, x1, za, zb in (('ColdLine_N', X0, b[1], b[2] - 0.35, b[2] + 0.35), ('ColdLine_S', X0, b[1], b[3] - 0.35, b[3] + 0.35),
                           ('ColdLine_E', b[1] - 0.35, b[1] + 0.35, b[2] - 0.35, b[3] + 0.35)):
    art('Fridge', nm, (x0 + x1) / 2, 0, (za + zb) / 2, x1 - x0, 0.055 if nm != 'ColdLine_E' else MARK_TOP, zb - za, RASP[0])
art('Fridge', 'Light', a['x0'] + 0.2, 18, fz, 0.4, 4, 14, G['Fridge light'], flags='ne')
art('Fridge', 'Shelf', a['x0'] + 1.7, 12, fz, 3.4, 0.5, 18, FROST[2])
art('Fridge', 'JambN', X0 + 0.1, 0, a['z0'] - 1.5, 0.2, 32, 3, ENAMEL[0])
art('Fridge', 'JambS', X0 + 0.1, 0, a['z1'] + 1.5, 0.2, 32, 3, ENAMEL[0])
art('Fridge', 'Header', X0 + 0.1, top, fz, 0.2, 8, 18, ENAMEL[0])
gx, gz, gy = SPAWNS[5][1] + 9, 34, 3  # by pad 6, as in the approved preview
ga = math.radians(gy)
trim = 1.0  # off the north end, so the cloth ends under Fridge_Door (z 20 to 23) and not in the cold zone
gx, gz = gx - trim / 2 * math.sin(ga), gz + trim / 2 * math.cos(ga)
art('Ground', 'Cloth', gx, 0, gz, 26, 0.03, 28 - trim, BLUE[2], gy)
for i in range(6):
    u = -10.8 + 4.3 * i
    art('Ground', f'ClothStripe_{i + 1}', gx + u * math.cos(ga), 0, gz + u * math.sin(ga), 2.1, 0.06, 28 - trim, BLUE[3], gy)
rp = next(c for c in COVER if c['name'] == 'RollingPin')
for i, (x, z, r) in enumerate(((2, 3, 6.5), (-5, -2, 5), (7, -3, 4.5), (-10, 4, 3))):
    x, z = rp['cx'] + x, rp['cz'] + z
    if abs(x) < 64 - r and abs(z) < 49 - r:
        art('Ground', f'Flour_{i + 1}', x, 0, z, 2 * r, 0.02 + 0.015 * i, 2 * r, '#B58A66', shape='cyl')
art('Guard', 'Rail_Top', 0, 14.2, Z1 + 0.45, 130, 0.9, 0.9, STEEL[1])
art('Guard', 'Rail_Foot', 0, 0, Z1 + 0.45, 130, 0.9, 0.9, STEEL[1])
for i in range(5):
    art('Guard', f'Post_{i + 1}', -65 + 32.5 * i + (0.6 if i == 0 else -0.6 if i == 4 else 0), 0, Z1 + 0.5, 1.2, 15.4, 1.1, STEEL[2])
art('Room', 'WorktopFront', 0, -8, Z1 + 1, 134, 8, 2, WALNUT[2])
art('Room', 'Cabinets', 0, 60, -43, 130, 40, 14, TEAL[2])
art('Room', 'CabinetLight', 0, 59.2, -44, 120, 0.8, 4, G['Microwave lamp'], flags='ne')
art('Room', 'Floor', 0, -92, 150, 620, 2, 420, '#C9B7A4')
art('Room', 'WallFar', 0, -90, 331, 620, 270, 2, '#E9DCCB')
art('Room', 'WallFarW', -311, -90, 150, 2, 270, 420, '#E9DCCB')
art('Room', 'WallFarE', 311, -90, 150, 2, 270, 420, '#E9DCCB')
# the kitchen walls go on over the tiles, so no sky shows between them and the ceiling
art('Room', 'UpperWall_N', 0, 60, Z0 - 1, 134, 120, 2, '#E9DCCB')
art('Room', 'UpperWall_E', X1 + 1, 60, 1, 2, 120, 102, '#E9DCCB')
art('Room', 'UpperWall_W', X0 - 1, 60, 1, 2, 120, 102, '#E9DCCB')
art('Room', 'Ceiling', 0, 180, 120, 640, 2, 460, '#F1E8DB')
for i, x in enumerate((-235, -95, 45)):
    art('Room', f'Window_{i + 1}', x, -60, 329, 104, 190, 2, G['Room windows'], flags='ne')
    art('Room', f'WindowBar_{i + 1}', x, 31, 327, 109, 5, 3, '#FFFAF0')
    art('Room', f'WindowPost_{i + 1}', x, -60, 327, 5, 190, 3, '#FFFAF0')
art('Room', 'BigFridge', 278, -90, 165, 60, 190, 78, ENAMEL[1])
art('Room', 'Door', 306, -90, 82, 12, 250, 58, TEAL[1])
art('Room', 'TableTop', -60, -18, 190, 190, 6, 90, WALNUT[1])
for i, (x, z) in enumerate(((-145, 154), (25, 154), (-145, 226), (25, 226))):
    art('Room', f'TableLeg_{i + 1}', x, -90, z, 8, 72, 8, WALNUT[2])

# ---- 03_Hooks: written by the builder ------------------------------------------------------------------------------------
res = json.load(open(os.path.join(HERE, 'plan', 'bots.json')))
sha = hashlib.sha1(open(os.path.join(HERE, 'plan', 'layout.py'), 'rb').read()).hexdigest()
assert res['layout_sha'] == sha, 'layout.py changed after the bot nodes were placed: run plan/all.sh first'
nodes = res['nodes']
links = {i + 1: set() for i in range(len(nodes))}
for i, j in res['links']:
    links[i + 1].add(j + 1)
    links[j + 1].add(i + 1)
fr = (b[0] + b[1]) / 2, top / 2, (b[2] + b[3]) / 2, b[1] - b[0], top, b[3] - b[2]


def rgb(h):
    return h.lstrip('#')


L = []
L.append('--!strict')
L.append('-- GENERATED by make_graybox.py from plan/layout.py. Do not edit: change the layout, rerun the checks, then this.')
L.append('-- Microwave Kitchen graybox (I-100, tasks 2 and 3). Run it in Studio (Edit). Plain anchored Parts: no unions, no meshes,')
L.append('-- no scripts. The last build is renamed to a dated backup, never destroyed. It stops with a message, and changes')
L.append('-- nothing, when the map is already in ServerStorage.Maps or in Workspace, or when the old Model holds anything this')
L.append('-- script did not make (a mesh, a decal, a part of the art).')
L.append('')
L.append('local PARENT = "_WIP_MicrowaveKitchen" -- a folder in ServerStorage; every Model in ServerStorage.Maps joins the vote')
L.append('local NAME = "MicrowaveKitchen"')
L.append('')
L.append('type Row = { any }')
L.append('')
L.append('-- folder, name, shape, x, y, z (centre), size x, y, z, yaw (degrees, clockwise from above), colour, flags, CoverType')
L.append('-- flags: s solid (collide and query), n casts no shadow, e Neon, i invisible, g glass')
L.append('local PARTS: { Row } = {')
for r in rows:
    L.append('\t{ ' + ', '.join([f'"{r[0]}"', f'"{r[1]}"', f'"{r[2]}"'] + list(r[3:10]) + [f'"{r[10]}"', f'"{r[11]}"', f'"{r[12]}"']) + ' },')
L += ['}', '', '-- index, x, z, facing (0 = north, 90 = east)', 'local SPAWNS: { Row } = {']
L += ['\t{ ' + ', '.join(n(v) for v in s) + ' },' for s in SPAWNS]
L += ['}', '', '-- name, x, z, primary', 'local STORMS: { Row } = {']
L += [f'\t{{ "{s[0]}", {n(s[1])}, {n(s[2])}, {str(bool(s[3])).lower()} }},' for s in STORMS]
L += ['}', '', '-- x, z, links (node ids are the row numbers)', 'local NODES: { Row } = {']
L += [f'\t{{ {n(p[0])}, {n(p[1])}, "{",".join(str(k) for k in sorted(links[i + 1]))}" }},' for i, p in enumerate(nodes)]
L += ['}', '']
PCOL = rgb(BLUE[2])
v3 = lambda v: ', '.join(n(c) for c in v)
att = lambda name, x, y, z: f'\tattachment(toaster, "{name}", CFrame.new({n(x)}, {n(y)}, {n(z)}))'
L.append(f'''local PAD_COLOR = "{rgb(TEAL[0])}"

local function part(className: string, name: string, size: Vector3, cframe: CFrame, color: string, parent: Instance): BasePart
	local p = Instance.new(className) :: any
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = Color3.fromHex(color)
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function ghost(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
end

local function folder(root: Instance, path: string): Instance
	local at = root
	for _, name in string.split(path, "/") do
		local found = at:FindFirstChild(name)
		if found == nil then
			local made = Instance.new("Folder")
			made.Name = name
			made.Parent = at
			found = made
		end
		at = found :: Instance
	end
	return at
end

local function attachment(to: BasePart, name: string, world: CFrame)
	local a = Instance.new("Attachment")
	a.Name = name
	a.Parent = to
	a.CFrame = to.CFrame:ToObjectSpace(world)
end

local function upright(size: Vector3, at: CFrame): (Vector3, CFrame)
	return Vector3.new(size.Y, size.X, size.Z), at * CFrame.Angles(0, 0, math.rad(90))
end

local function hooks(root: Instance)
	local dir = folder(root, "03_Hooks")
	local spawns, storms, bots = folder(dir, "Spawns"), folder(dir, "StormCenters"), folder(dir, "BotNodes")
	for _, s in SPAWNS do
		local cf = CFrame.new(s[2], 0.1, s[3]) * CFrame.Angles(0, math.rad(-s[4]), 0)
		local pad = part("SpawnLocation", `Spawn_{{s[1]}}`, Vector3.new(6, 0.2, 6), cf, PAD_COLOR, spawns) :: SpawnLocation
		pad.Neutral = true
		pad.AllowTeamChangeOnTouch = false
		pad.Duration = 0
		pad:SetAttribute("SpawnIndex", s[1])
		pad:AddTag("Spawn")
	end
	for _, s in STORMS do
		local p = part("Part", s[1], Vector3.one, CFrame.new(s[2], 0.5, s[3]), "FFFFFF", storms)
		ghost(p)
		p.Transparency = 1
		p:SetAttribute("Primary", s[4])
		p:AddTag("StormCenter")
	end
	for i, s in NODES do
		local p = part("Part", `BotNode_{{i}}`, Vector3.one, CFrame.new(s[1], 2.5, s[2]), "FFFFFF", bots)
		ghost(p)
		p.Transparency = 1
		p:SetAttribute("NodeId", i)
		p:SetAttribute("Links", s[3])
		p:AddTag("BotNode")
	end
	local kill = part("Part", "KillFloor", Vector3.new(600, 2, 600), CFrame.new(0, -40, 0), "FFFFFF", dir)
	ghost(kill)
	kill.CanTouch = true
	kill.Transparency = 1
	kill:AddTag("KillFloor")
	-- Where the main menu's camera stands (MenuModel.shot finds it by name).
	local shot = CFrame.lookAt(Vector3.new({v3(MENU_CAMERA[0])}), Vector3.new({v3(MENU_CAMERA[1])}))
	local menu = part("Part", "MenuCamera", Vector3.one, shot, "FFFFFF", dir)
	ghost(menu)
	menu.Transparency = 1

	-- The three interactive pieces: placed and tagged here, scripted in #244 (until then their Kind is skipped).
	local size, cf = upright(Vector3.new({n(2 * pr)}, 1, {n(2 * pr)}), CFrame.new({n(px)}, {n(py - 0.5)}, {n(pz)}))
	local plate = part("Part", "SpinningPlate", size, cf, "{PCOL}", dir) :: Part
	plate.Shape = Enum.PartType.Cylinder
	plate.CanTouch = false
	plate:SetAttribute("Kind", "{KINDS['plate']}")
	plate:AddTag("Interactive")

	local toaster = part("Part", "Toaster", Vector3.new(27, 19, 17), CFrame.new({n(TO['cx'])}, 9.5, {n(TO['cz'])}), "{rgb(ENAMEL[1])}", dir)
	toaster:SetAttribute("Kind", "{KINDS['toaster']}")
	toaster:SetAttribute("CoverType", "Full")
	toaster:AddTag("Interactive")
''')
L.append(att('Plate', tx, 0, tz))
for i, (x, z) in enumerate(LANDINGS):
    L.append(att('Target' if i == 0 else f'Target{i + 1}', x, 0, z))
L.append(f'''
	local fridgeAt = CFrame.new({n(fr[0])}, {n(fr[1])}, {n(fr[2])})
	local fridge = part("Part", "FridgeDoor", Vector3.new({n(fr[3])}, {n(fr[4])}, {n(fr[5])}), fridgeAt, "{rgb(FROST[1])}", dir)
	ghost(fridge)
	fridge.Transparency = 1
	fridge:SetAttribute("Kind", "{KINDS['fridge']}")
	fridge:AddTag("Interactive")
	-- at the back wall, its LookVector pointing east: out of the fridge, the way the cold goes
	local back = Vector3.new({n(b[0])}, 12, {n(fz)})
	attachment(fridge, "Blast", CFrame.lookAt(back, back + Vector3.xAxis))
end

local function look(root: Instance)
	local config = Instance.new("Configuration")
	config.Name = "Look"
	config:SetAttribute("ClockTime", {n(LOOK['ClockTime'])})
	config:SetAttribute("GeographicLatitude", {n(LOOK['GeographicLatitude'])})
	config:SetAttribute("Brightness", 1.8)
	config:SetAttribute("ExposureCompensation", 0)
	config:SetAttribute("ColorShift_Top", Color3.fromHex("FFF1DC"))
	config:SetAttribute("ColorShift_Bottom", Color3.fromHex("000000"))
	config:SetAttribute("Ambient", Color3.fromHex("8E8C9C"))
	config:SetAttribute("OutdoorAmbient", Color3.fromHex("B9B8C8"))
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "KitchenGrade"
	grade.Brightness = 0
	grade.Contrast = 0.1
	grade.Saturation = 0.1
	grade.TintColor = Color3.fromHex("FFFFFF")
	grade.Enabled = true
	grade.Parent = config
	local air = Instance.new("Atmosphere")
	air.Density = 0.2
	air.Offset = 0
	air.Haze = 0
	air.Glare = 0
	air.Color = Color3.fromHex("FFC98C")
	air.Decay = Color3.fromHex("FFB878")
	air.Parent = config
	local bloom = Instance.new("BloomEffect")
	bloom.Name = "KitchenBloom"
	bloom.Intensity = 1
	bloom.Size = 40
	bloom.Threshold = 2.2
	bloom.Enabled = true
	bloom.Parent = config
	config.Parent = root
end

local function build(): Model
	local map = Instance.new("Model")
	map.Name = NAME
	map:SetAttribute("DisplayName", "Microwave Kitchen")
	for _, name in {{ "01_Shell", "02_Cover", "03_Hooks", "04_Dressing" }} do
		folder(map, name)
	end
	hooks(map)
	for _, r in PARTS do
		local size, cf = Vector3.new(r[7], r[8], r[9]), CFrame.new(r[4], r[5], r[6]) * CFrame.Angles(0, math.rad(-r[10]), 0)
		if r[3] == "cyl" then
			size, cf = upright(size, cf)
		end
		local p = part("Part", r[2], size, cf, r[11], folder(map, r[1])) :: Part
		local flags: string = r[12]
		if r[3] == "cyl" then
			p.Shape = Enum.PartType.Cylinder
		end
		if string.find(flags, "s") == nil then
			ghost(p)
		end
		if string.find(flags, "n") then
			p.CastShadow = false
		end
		if string.find(flags, "e") then
			p.Material = Enum.Material.Neon
		end
		if string.find(flags, "i") then
			p.Transparency = 1
			p.CanTouch = false
		elseif string.find(flags, "g") then
			p.Transparency = 0.85
		end
		if r[13] ~= "" then
			p:SetAttribute("CoverType", r[13])
		end
	end
	look(map)
	map.WorldPivot = CFrame.identity
	return map
end

-- Everything under `root`, counted by path and class.
local function contents(root: Instance): {{ [string]: number }}
	local found = {{}}
	local skip = #root:GetFullName() + 2
	for _, d in root:GetDescendants() do
		local key = `{{string.sub(d:GetFullName(), skip)}} ({{d.ClassName}})`
		found[key] = (found[key] or 0) + 1
	end
	return found
end

local function stop(why: string)
	error(`Microwave Kitchen graybox: nothing was changed. {{why}}`, 0)
end

local function main(storage: Instance, world: Instance): string
	local maps = storage:FindFirstChild("Maps")
	if maps and maps:FindFirstChild(NAME) then
		stop(`{{NAME}} is in ServerStorage.Maps, so it is the real map now. Change it by hand.`)
	elseif world:FindFirstChild(NAME) then
		stop(`{{NAME}} is in Workspace. Put it back in ServerStorage first.`)
	end
	local map = build()
	local home = storage:FindFirstChild(PARENT)
	local old = if home then home:FindFirstChild(NAME) else nil
	local kept = ""
	if old then
		local mine, others = contents(map), {{}}
		for key, count in contents(old) do
			if count > (mine[key] or 0) then
				table.insert(others, key)
			end
		end
		if #others > 0 then
			table.sort(others)
			local some = table.concat(others, ", ", 1, math.min(#others, 5))
			stop(`The old Model holds {{#others}} things this version does not make (art, a change by hand, or a piece the layout dropped): {{some}}. Rename that Model to build a new one.`)
		end
		old.Name = `{{NAME}}_backup_{{DateTime.now():FormatUniversalTime("YYYY-MM-DD_HHmmss", "en-us")}}`
		kept = `, the last build is now {{old.Name}}`
	end
	map.Parent = folder(storage, PARENT)
	return `{{map:GetFullName()}}: {{#map:GetDescendants()}} instances{{kept}}`
end

return main(game:GetService("ServerStorage"), workspace)''')
assert all(float(r[4]) + float(r[7]) / 2 <= MARK_TOP + 1e-9 or float(r[4]) + float(r[7]) / 2 > 0.5 for r in rows if r[0].startswith('04_Dressing') and 'Room' not in r[0])
if __name__ == '__main__':
    out = os.path.join(HERE, 'graybox.luau')
    open(out, 'w').write('\n'.join(L) + '\n')
    print(len(rows), 'rows,', len(nodes), 'nodes ->', out)

--!strict
-- Sculpted model registry. Every entry is a Studio-generated mesh + hand-painted
-- texture published to this experience's account (free Studio AI tools, zero
-- spend, nothing uploaded from outside). Models are loaded at runtime through
-- AssetService:CreateMeshPartAsync and cached as unparented templates so the
-- first use pays the yield and every later copy is an instant Clone().
--
-- Every helper fails soft (returns nil) so callers can fall back to the original
-- procedural part geometry when a mesh cannot be fetched.

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Models = {}

-- Priority Blender asset overrides. Populate an entry with an uploaded
-- "rbxassetid://..." OR import the matching .glb into
-- ReplicatedStorage/BlenderAssets/<AssetName> via Studio Import 3D.
-- Empty strings fall back cleanly to the AI-sculpted / procedural assets.
Models.BLENDER_ASSETS = {
	Aetherion = "",
	Astraea = "",
	Castle_Tier1 = "",
	Castle_Tier2 = "",
	Castle_Tier3 = "",
	Cinderpeak = "",
	Cluster_BasaltRock = "",
	Cluster_Crystal = "",
	Cluster_FrozenGeode = "",
	Colosseum_Portal = "",
	Egg_Colossal = "",
	Egg_Large = "",
	Egg_Medium = "",
	Egg_Small = "",
	Egg_Tiny = "",
	Egg_Titan = "",
	Hatchery_Gazebo = "",
	Landmark_AstralStair = "",
	Mossmaw = "",
	Nyxara = "",
	Pyraxis = "",
	Sanctuary_Gate = "",
	Treadmill_Station = "",
	Tree_CelestialBlossom = "",
	Tree_EmeraldFern = "",
	Tree_FrozenPine = "",
	Tree_MeadowBroadleaf = "",
	Tree_SwampWillow = "",
	Verdanthea = "",
} :: { [string]: string }

-- Default mapping from existing logical keys / dragon sets to Blender asset names.
Models.BLENDER_KEY_MAP = {
	tree = "Tree_MeadowBroadleaf",
	castle = "Castle_Tier1",
	treadmill = "Treadmill_Station",
	egg = "Egg_Medium",
	rune_egg = "Egg_Small",
	crystal = "Cluster_Crystal",
	rock = "Cluster_BasaltRock",
	bush = "Tree_EmeraldFern",
	dragon_e = "Verdanthea",
	dragon_c = "Aetherion",
	dragon_serpent = "Nyxara",
	dragon_golem = "Cinderpeak",
	dragon_angel = "Astraea",
	dragon_stag = "Mossmaw",
	dragon_beetle = "Pyraxis",
} :: { [string]: string }

type AssetDef = {
	mesh: string,
	texture: string,
	size: Vector3,
}

export type DragonPartSpec = {
	key: string,
	offset: Vector3,
	size: Vector3,
}

export type DragonSpec = {
	body: DragonPartSpec,
	head: DragonPartSpec,
	wingL: DragonPartSpec?,
	wingR: DragonPartSpec?,
	tail: DragonPartSpec,
	wingPivot: Vector3,
	tailPivot: Vector3,
	headPivot: Vector3,
	scale: number,
}

local ASSETS: { [string]: AssetDef } = {
	tree = { mesh = "rbxassetid://107599414996830", texture = "rbxassetid://139087985505511", size = Vector3.new(13.96, 15.81, 14.0) },
	castle = { mesh = "rbxassetid://94537907766926", texture = "rbxassetid://97361058353263", size = Vector3.new(10.40, 26.0, 10.44) },
	treadmill = { mesh = "rbxassetid://114482426863497", texture = "rbxassetid://126153170142066", size = Vector3.new(7.65, 9.63, 11.0) },
	egg = { mesh = "rbxassetid://104329269793117", texture = "rbxassetid://84802984761055", size = Vector3.new(4.0, 3.89, 3.99) },
	rune_egg = { mesh = "rbxassetid://99951792057142", texture = "rbxassetid://120244157066803", size = Vector3.new(1.53, 1.91, 1.51) },
	crystal = { mesh = "rbxassetid://89095707410062", texture = "rbxassetid://126347987359925", size = Vector3.new(4.94, 7.0, 4.97) },

	-- Celestial dragon set (blue-violet, crowned, wing-horned).
	dragon_c_body = { mesh = "rbxassetid://113678494731517", texture = "rbxassetid://137939372574523", size = Vector3.new(2.392, 5.463, 3.36) },
	dragon_c_head = { mesh = "rbxassetid://70371636162193", texture = "rbxassetid://111032423803862", size = Vector3.new(1.876, 2.233, 2.147) },
	dragon_c_wingL = { mesh = "rbxassetid://72339812204585", texture = "rbxassetid://126520927250645", size = Vector3.new(4.734, 4.913, 2.435) },
	dragon_c_wingR = { mesh = "rbxassetid://80882757756188", texture = "rbxassetid://112645269907317", size = Vector3.new(4.73, 4.933, 2.428) },
	dragon_c_tail = { mesh = "rbxassetid://83709715852289", texture = "rbxassetid://79090642852138", size = Vector3.new(3.581, 3.075, 5.364) },

	-- Emerald dragon set (friendly upright drake).
	dragon_e_body = { mesh = "rbxassetid://101365889337310", texture = "rbxassetid://125818710922667", size = Vector3.new(4.419, 6.339, 4.576) },
	dragon_e_head = { mesh = "rbxassetid://122775471818377", texture = "rbxassetid://134995520653190", size = Vector3.new(2.738, 2.729, 3.177) },
	dragon_e_wingL = { mesh = "rbxassetid://81166654085798", texture = "rbxassetid://73430616131419", size = Vector3.new(3.974, 3.509, 1.763) },
	dragon_e_wingR = { mesh = "rbxassetid://80290089316665", texture = "rbxassetid://74158587285466", size = Vector3.new(3.99, 3.513, 1.766) },
	dragon_e_tail = { mesh = "rbxassetid://113561357490501", texture = "rbxassetid://133110054394847", size = Vector3.new(3.571, 2.327, 4.707) },

	-- Coiled serpentine dragon set (jade/gold, wingless, dorsal fins).
	dragon_s_body = { mesh = "rbxassetid://106926624046823", texture = "rbxassetid://123674608452993", size = Vector3.new(5.51, 6.40, 5.95) },
	dragon_s_head = { mesh = "rbxassetid://94115911578681", texture = "rbxassetid://91453465939850", size = Vector3.new(1.98, 2.43, 1.71) },
	dragon_s_tail = { mesh = "rbxassetid://91137241188537", texture = "rbxassetid://129495652400677", size = Vector3.new(2.59, 1.03, 0.96) },

	-- Crystal-stone dragon set (violet crystal plates on grey rock, wingless).
	dragon_g_body = { mesh = "rbxassetid://111698488874851", texture = "rbxassetid://87247359147190", size = Vector3.new(5.59, 6.27, 4.61) },
	dragon_g_head = { mesh = "rbxassetid://124868495914876", texture = "rbxassetid://132034403775245", size = Vector3.new(3.92, 3.56, 3.34) },
	dragon_g_tail = { mesh = "rbxassetid://82511318265204", texture = "rbxassetid://80652273586692", size = Vector3.new(4.12, 2.97, 5.10) },

	-- Angelic dragon set (white/gold, feathered wings, halo).
	dragon_a_body = { mesh = "rbxassetid://95881346730750", texture = "rbxassetid://71562643481163", size = Vector3.new(4.297, 5.353, 2.941) },
	dragon_a_head = { mesh = "rbxassetid://90450629188679", texture = "rbxassetid://108554918293997", size = Vector3.new(2.36, 2.026, 1.686) },
	dragon_a_wingL = { mesh = "rbxassetid://78675505168367", texture = "rbxassetid://140293242463043", size = Vector3.new(4.017, 4.786, 1.899) },
	dragon_a_wingR = { mesh = "rbxassetid://106940721608545", texture = "rbxassetid://107478002515636", size = Vector3.new(4.016, 4.799, 1.889) },
	dragon_a_tail = { mesh = "rbxassetid://94699858140950", texture = "rbxassetid://135540287527613", size = Vector3.new(3.606, 3.867, 5.356) },

	-- Forest stag dragon set (wingless, branching golden antlers).
	dragon_stag_body = { mesh = "rbxassetid://139796988868431", texture = "rbxassetid://135785987689557", size = Vector3.new(4.487, 5.408, 7.112) },
	dragon_stag_head = { mesh = "rbxassetid://122213514317601", texture = "rbxassetid://109685432643820", size = Vector3.new(5.565, 5.232, 5.128) },
	dragon_stag_tail = { mesh = "rbxassetid://94045826053458", texture = "rbxassetid://135651952491281", size = Vector3.new(5.886, 3.745, 2.858) },

	-- Armored beetle dragon set (wingless, horned, glossy shell plates).
	dragon_beetle_body = { mesh = "rbxassetid://88681266730467", texture = "rbxassetid://98751604740253", size = Vector3.new(4.269, 4.537, 5.238) },
	dragon_beetle_head = { mesh = "rbxassetid://134734722587205", texture = "rbxassetid://134849566145389", size = Vector3.new(3.491, 3.174, 2.882) },
	dragon_beetle_tail = { mesh = "rbxassetid://110069591302982", texture = "rbxassetid://120938962676189", size = Vector3.new(2.554, 2.287, 3.77) },

	-- World props: mossy boulder cluster and flowering bush.
	rock = { mesh = "rbxassetid://128245290513950", texture = "rbxassetid://114122854380138", size = Vector3.new(6.649, 5.0, 6.616) },
	bush = { mesh = "rbxassetid://79244151090502", texture = "rbxassetid://76578986235177", size = Vector3.new(5.123, 5.0, 5.09) },
}

-- Offsets are model-local studs with the model's ground plane at y = 0 and the
-- dragon facing -Z (the same convention as the procedural rigs).
Models.DRAGONS = {
	dragon_e = {
		body = { key = "dragon_e_body", offset = Vector3.new(0.01, 3.16, -1.23), size = ASSETS.dragon_e_body.size },
		head = { key = "dragon_e_head", offset = Vector3.new(0.02, 6.62, -1.69), size = ASSETS.dragon_e_head.size },
		wingL = { key = "dragon_e_wingL", offset = Vector3.new(-2.53, 4.94, -1.03), size = ASSETS.dragon_e_wingL.size },
		wingR = { key = "dragon_e_wingR", offset = Vector3.new(2.56, 4.94, -1.02), size = ASSETS.dragon_e_wingR.size },
		tail = { key = "dragon_e_tail", offset = Vector3.new(-0.70, 1.49, 1.19), size = ASSETS.dragon_e_tail.size },
		wingPivot = Vector3.new(0, 5.0, -1.1),
		tailPivot = Vector3.new(0, 2.5, 0.5),
		headPivot = Vector3.new(0, 5.4, -1.4),
		scale = 0.82,
	},
	dragon_c = {
		body = { key = "dragon_c_body", offset = Vector3.new(0.02, 2.72, -1.69), size = ASSETS.dragon_c_body.size },
		head = { key = "dragon_c_head", offset = Vector3.new(0.02, 6.10, -2.21), size = ASSETS.dragon_c_head.size },
		wingL = { key = "dragon_c_wingL", offset = Vector3.new(-2.51, 5.51, -2.40), size = ASSETS.dragon_c_wingL.size },
		wingR = { key = "dragon_c_wingR", offset = Vector3.new(2.54, 5.52, -2.39), size = ASSETS.dragon_c_wingR.size },
		tail = { key = "dragon_c_tail", offset = Vector3.new(-0.98, 1.52, 0.96), size = ASSETS.dragon_c_tail.size },
		wingPivot = Vector3.new(0, 4.7, -1.5),
		tailPivot = Vector3.new(0, 2.4, 0.4),
		headPivot = Vector3.new(0, 4.8, -1.7),
		scale = 0.9,
	},
	dragon_serpent = {
		body = { key = "dragon_s_body", offset = Vector3.new(0.02, 3.20, 0.01), size = ASSETS.dragon_s_body.size },
		head = { key = "dragon_s_head", offset = Vector3.new(0.04, 5.79, -1.08), size = ASSETS.dragon_s_head.size },
		tail = { key = "dragon_s_tail", offset = Vector3.new(0.48, 1.80, 2.19), size = ASSETS.dragon_s_tail.size },
		wingPivot = Vector3.new(0, 3.8, -0.5),
		tailPivot = Vector3.new(0, 2.6, 1.5),
		headPivot = Vector3.new(0, 4.6, -0.8),
		scale = 0.82,
	},
	dragon_golem = {
		body = { key = "dragon_g_body", offset = Vector3.new(0.02, 3.14, -1.26), size = ASSETS.dragon_g_body.size },
		head = { key = "dragon_g_head", offset = Vector3.new(0.02, 6.22, -2.01), size = ASSETS.dragon_g_head.size },
		tail = { key = "dragon_g_tail", offset = Vector3.new(0.02, 1.93, 1.15), size = ASSETS.dragon_g_tail.size },
		wingPivot = Vector3.new(0, 3.8, -0.5),
		tailPivot = Vector3.new(0, 2.6, 0.4),
		headPivot = Vector3.new(0, 5.4, -1.6),
		scale = 0.82,
	},
	dragon_angel = {
		body = { key = "dragon_a_body", offset = Vector3.new(0.02, 3.89, 0.19), size = ASSETS.dragon_a_body.size },
		head = { key = "dragon_a_head", offset = Vector3.new(0.01, 6.84, -0.24), size = ASSETS.dragon_a_head.size },
		wingL = { key = "dragon_a_wingL", offset = Vector3.new(-2.51, 6.59, 0.01), size = ASSETS.dragon_a_wingL.size },
		wingR = { key = "dragon_a_wingR", offset = Vector3.new(2.55, 6.60, 0.01), size = ASSETS.dragon_a_wingR.size },
		tail = { key = "dragon_a_tail", offset = Vector3.new(-1.35, 1.93, 0.02), size = ASSETS.dragon_a_tail.size },
		wingPivot = Vector3.new(0, 5.6, 0.0),
		tailPivot = Vector3.new(0, 2.6, 0.4),
		headPivot = Vector3.new(0, 5.9, -0.1),
		scale = 0.82,
	},
	dragon_stag = {
		body = { key = "dragon_stag_body", offset = Vector3.new(0.01, 2.70, -0.17), size = ASSETS.dragon_stag_body.size },
		head = { key = "dragon_stag_head", offset = Vector3.new(0.02, 6.38, -1.66), size = ASSETS.dragon_stag_head.size },
		tail = { key = "dragon_stag_tail", offset = Vector3.new(0.01, 2.65, 2.83), size = ASSETS.dragon_stag_tail.size },
		wingPivot = Vector3.new(0, 4.0, 0),
		tailPivot = Vector3.new(0, 2.4, 1.6),
		headPivot = Vector3.new(0, 5.2, -1.2),
		scale = 0.74,
	},
	dragon_beetle = {
		body = { key = "dragon_beetle_body", offset = Vector3.new(0.01, 2.27, -0.13), size = ASSETS.dragon_beetle_body.size },
		head = { key = "dragon_beetle_head", offset = Vector3.new(0.01, 4.41, -2.24), size = ASSETS.dragon_beetle_head.size },
		tail = { key = "dragon_beetle_tail", offset = Vector3.new(0.01, 2.14, 1.82), size = ASSETS.dragon_beetle_tail.size },
		wingPivot = Vector3.new(0, 3.2, -0.2),
		tailPivot = Vector3.new(0, 2.2, 0.6),
		headPivot = Vector3.new(0, 3.6, -1.0),
		scale = 0.92,
	},
} :: { [string]: DragonSpec }

local templates: { [string]: any } = {}
local blenderTemplates: { [string]: any } = {}

local function configureVisualParts(inst: Instance, tint: Color3?, isTree: boolean?, isEgg: boolean?, isCluster: boolean?)
	local function applyPart(p: BasePart)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		if p:IsA("MeshPart") then
			pcall(function()
				(p :: any).RenderFidelity = Enum.RenderFidelity.Automatic
			end)
		end
		local lower = string.lower(p.Name)
		local rootLower = string.lower(inst.Name)
		local isTrunk = lower:find("trunk", 1, true) ~= nil
			or lower:find("bark", 1, true) ~= nil
			or lower:find("wood", 1, true) ~= nil
			or lower:find("root", 1, true) ~= nil
		local isMajorStructure = rootLower:find("castle", 1, true) ~= nil
			or rootLower:find("gate", 1, true) ~= nil
			or rootLower:find("portal", 1, true) ~= nil
			or rootLower:find("gazebo", 1, true) ~= nil
			or rootLower:find("spire", 1, true) ~= nil
		local isSmallDetail = lower:find("trim", 1, true) ~= nil
			or lower:find("rail", 1, true) ~= nil
			or lower:find("banner", 1, true) ~= nil
			or lower:find("lantern", 1, true) ~= nil
			or lower:find("glow", 1, true) ~= nil
			or lower:find("leaf", 1, true) ~= nil
			or lower:find("foliage", 1, true) ~= nil
			or lower:find("flower", 1, true) ~= nil
			or lower:find("crystal", 1, true) ~= nil
		if isTree and not isEgg and not isCluster then
			p.CastShadow = isTrunk
		elseif isMajorStructure and not isEgg and not isCluster and not isSmallDetail then
			local sz = p.Size
			p.CastShadow = (math.max(sz.X, sz.Y, sz.Z) >= 4.0)
		else
			p.CastShadow = false
		end
		local untextured = p:IsA("MeshPart") and p.TextureID == ""
		if untextured then
			-- Upgrade ALL untextured Blender meshes (including tint=nil landmarks/gates) to semantic PBR materials.
			if isTree then
				p.Material = isTrunk and Enum.Material.WoodPlanks or Enum.Material.LeafyGrass
			elseif isCluster or lower:find("rock", 1, true) ~= nil or lower:find("boulder", 1, true) ~= nil or lower:find("stone", 1, true) ~= nil or lower:find("pillar", 1, true) ~= nil or lower:find("wall", 1, true) ~= nil or lower:find("arch", 1, true) ~= nil or lower:find("gate", 1, true) ~= nil then
				p.Material = Enum.Material.Limestone
			elseif lower:find("lantern", 1, true) ~= nil or lower:find("window", 1, true) ~= nil or lower:find("glow", 1, true) ~= nil or lower:find("rune", 1, true) ~= nil then
				p.Material = Enum.Material.Neon
				p.Color = Color3.fromRGB(255, 206, 118)
			elseif lower:find("metal", 1, true) ~= nil or lower:find("gold", 1, true) ~= nil or lower:find("trim", 1, true) ~= nil or lower:find("iron", 1, true) ~= nil then
				p.Material = Enum.Material.Metal
			elseif lower:find("roof", 1, true) ~= nil or lower:find("tile", 1, true) ~= nil or lower:find("slate", 1, true) ~= nil then
				p.Material = Enum.Material.Slate
			elseif lower:find("wood", 1, true) ~= nil or lower:find("door", 1, true) ~= nil or lower:find("fence", 1, true) ~= nil or lower:find("beam", 1, true) ~= nil then
				p.Material = Enum.Material.WoodPlanks
			end
		end
		if tint then
			local skipTint = (isTree and (
				isTrunk or lower:find("snow", 1, true) ~= nil
			)) or (isEgg and (
				lower:find("nest", 1, true) ~= nil
				or lower:find("rock", 1, true) ~= nil
			))
			if not skipTint then
				p.Color = p.Color:Lerp(tint, untextured and 0.65 or 0.35)
			end
		end
	end
	if inst:IsA("BasePart") then
		applyPart(inst)
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			applyPart(d)
		end
	end
end

local function dampenDragonTone(c: Color3, maxSat: number, minVal: number, maxVal: number): Color3
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, math.min(s, maxSat), math.clamp(v, minVal, maxVal))
end

-- Apply rich, multi-tone fantasy colors and tactile PBR materials to untextured
-- Blender dragon MeshParts based on semantic part names, with deterministic
-- fallback role assignment for generic-named multi-part meshes.
function Models.applyDragonColors(
	inst: Instance,
	colors: { primary: Color3, secondary: Color3?, accent: Color3?, deep: Color3? }
)
	local primary = dampenDragonTone(colors.primary, 0.72, 0.24, 0.84)
	local rawSecondary = colors.secondary or primary:Lerp(Color3.fromRGB(242, 228, 196), 0.42)
	local secondary = dampenDragonTone(rawSecondary, 0.52, 0.48, 0.90)
	local accent = colors.accent or Color3.fromRGB(255, 209, 74)
	local rawDeep = colors.deep or primary:Lerp(Color3.fromRGB(26, 22, 34), 0.48)
	local deep = dampenDragonTone(rawDeep, 0.58, 0.14, 0.46)
	local darkDetail = deep:Lerp(Color3.fromRGB(16, 12, 20), 0.65)
	local eyeWhite = Color3.fromRGB(244, 246, 250)
	local trimColor = accent:Lerp(Color3.fromRGB(228, 186, 84), 0.35)
	local wingColor = primary:Lerp(secondary, 0.38)

	local parts: { BasePart } = {}
	if inst:IsA("BasePart") then
		table.insert(parts, inst)
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	local multiGeneric = #parts >= 3

	local function paint(p: BasePart, idx: number)
		if p:IsA("MeshPart") and p.TextureID ~= "" then
			return
		end
		local lower = string.lower(p.Name)
		if lower:find("mouth", 1, true) or lower:find("eyedark", 1, true) or lower:find("pupil", 1, true) then
			p.Color = darkDetail
			p.Material = Enum.Material.SmoothPlastic
		elseif lower:find("eyewhite", 1, true) or lower:find("sclera", 1, true) then
			p.Color = eyeWhite
			p.Material = Enum.Material.SmoothPlastic
		elseif
			lower:find("eye", 1, true)
			or lower:find("glow", 1, true)
			or lower:find("gem", 1, true)
			or lower:find("core", 1, true)
			or lower:find("crack", 1, true)
			or lower:find("ember", 1, true)
			or lower:find("halo", 1, true)
			or lower:find("star", 1, true)
			or lower:find("blossom", 1, true)
		then
			p.Color = accent
			p.Material = Enum.Material.Neon
		elseif
			lower:find("gold", 1, true)
			or lower:find("crown", 1, true)
			or lower:find("trim", 1, true)
		then
			p.Color = trimColor
			p.Material = Enum.Material.Metal
		elseif
			lower:find("horn", 1, true)
			or lower:find("spike", 1, true)
			or lower:find("antler", 1, true)
			or lower:find("plate", 1, true)
			or lower:find("bark", 1, true)
			or lower:find("obsidian", 1, true)
			or lower:find("basalt", 1, true)
			or lower:find("claw", 1, true)
			or lower:find("ridge", 1, true)
			or lower:find("crest", 1, true)
		then
			p.Color = deep
			p.Material = Enum.Material.Slate
		elseif
			lower:find("belly", 1, true)
			or lower:find("chest", 1, true)
			or lower:find("collar", 1, true)
			or lower:find("band", 1, true)
			or lower:find("under", 1, true)
		then
			p.Color = secondary
			p.Material = Enum.Material.SmoothPlastic
		elseif
			lower:find("wing", 1, true)
			or lower:find("membrane", 1, true)
			or lower:find("fin", 1, true)
			or lower:find("leaf", 1, true)
			or lower:find("moss", 1, true)
			or lower:find("mane", 1, true)
		then
			p.Color = wingColor
			p.Material = Enum.Material.SmoothPlastic
		elseif
			multiGeneric
			and not (
				lower:find("body", 1, true)
				or lower:find("head", 1, true)
				or lower:find("tail", 1, true)
				or lower:find("neck", 1, true)
				or lower:find("leg", 1, true)
				or lower:find("torso", 1, true)
			)
		then
			-- Deterministic role assignment for generic-named multi-part meshes
			local role = idx % 4
			if role == 2 then
				p.Color = secondary
				p.Material = Enum.Material.SmoothPlastic
			elseif role == 3 then
				p.Color = deep
				p.Material = Enum.Material.Slate
			elseif role == 0 then
				p.Color = wingColor
				p.Material = Enum.Material.SmoothPlastic
			else
				p.Color = primary
				p.Material = Enum.Material.Pebble
			end
		else
			p.Color = primary
			p.Material = Enum.Material.Pebble
		end
	end

	for idx, p in ipairs(parts) do
		paint(p, idx)
	end
end

-- Apply rich, direct semantic colors to untextured Blender structure MeshParts
-- (Castle_Tier1/2/3, Treadmill_Station) so they never render as flat grey.
function Models.applyStructureColors(
	inst: Instance,
	kind: string,
	opts: { primary: Color3?, accent: Color3?, trim: Color3? }?
)
	local o = opts or {}
	local gold = o.trim or Color3.fromRGB(245, 196, 81)

	local function paintCastle(p: BasePart)
		if p:IsA("MeshPart") and p.TextureID ~= "" then
			return
		end
		local lower = string.lower(p.Name)
		local stone = o.primary or Color3.fromRGB(234, 222, 198)
		local stoneDark = stone:Lerp(Color3.fromRGB(118, 108, 94), 0.42)
		local roof = o.accent or Color3.fromRGB(196, 66, 86)
		if
			lower:find("window", 1, true)
			or lower:find("glow", 1, true)
			or lower:find("lantern", 1, true)
			or lower:find("torch", 1, true)
			or lower:find("crystal", 1, true)
			or lower:find("gem", 1, true)
		then
			p.Color = Color3.fromRGB(255, 214, 112)
			p.Material = Enum.Material.Neon
		elseif
			lower:find("gold", 1, true)
			or lower:find("crown", 1, true)
			or lower:find("finial", 1, true)
			or lower:find("trim", 1, true)
			or lower:find("crest", 1, true)
		then
			p.Color = gold
			p.Material = Enum.Material.Metal
		elseif lower:find("banner", 1, true) or lower:find("flag", 1, true) then
			p.Color = roof
			p.Material = Enum.Material.Fabric
		elseif
			lower:find("roof", 1, true)
			or lower:find("spire", 1, true)
			or lower:find("cone", 1, true)
			or lower:find("tile", 1, true)
			or lower:find("slate", 1, true)
		then
			p.Color = roof
			p.Material = Enum.Material.Slate
		elseif
			lower:find("door", 1, true)
			or lower:find("gate", 1, true)
			or lower:find("wood", 1, true)
			or lower:find("plank", 1, true)
			or lower:find("beam", 1, true)
		then
			p.Color = Color3.fromRGB(96, 62, 42)
			p.Material = Enum.Material.WoodPlanks
		elseif
			lower:find("base", 1, true)
			or lower:find("plinth", 1, true)
			or lower:find("foundation", 1, true)
			or lower:find("step", 1, true)
			or lower:find("stair", 1, true)
			or lower:find("dark", 1, true)
		then
			p.Color = stoneDark
			p.Material = Enum.Material.Limestone
		else
			p.Color = stone
			p.Material = Enum.Material.Limestone
		end
	end

	local function paintTreadmill(p: BasePart)
		if p:IsA("MeshPart") and p.TextureID ~= "" then
			return
		end
		local lower = string.lower(p.Name)
		local frameColor = o.primary or Color3.fromRGB(54, 58, 70)
		local accentGlow = o.accent or Color3.fromRGB(72, 236, 224)
		if
			lower:find("belt", 1, true)
			or lower:find("tread", 1, true)
			or lower:find("track", 1, true)
			or lower:find("rubber", 1, true)
			or lower:find("deck", 1, true)
			or lower:find("mat", 1, true)
		then
			p.Color = Color3.fromRGB(40, 38, 44)
			p.Material = Enum.Material.Rubber
		elseif
			lower:find("screen", 1, true)
			or lower:find("display", 1, true)
			or lower:find("rune", 1, true)
			or lower:find("glow", 1, true)
			or lower:find("led", 1, true)
		then
			p.Color = accentGlow
			p.Material = Enum.Material.Neon
		elseif
			lower:find("gold", 1, true)
			or lower:find("trim", 1, true)
			or lower:find("accent", 1, true)
			or lower:find("ring", 1, true)
			or lower:find("emblem", 1, true)
			or lower:find("stripe", 1, true)
			or lower:find("cap", 1, true)
		then
			p.Color = gold
			p.Material = Enum.Material.Metal
		else
			p.Color = frameColor
			p.Material = Enum.Material.Metal
		end
	end

	local painter = if kind == "castle" then paintCastle elseif kind == "treadmill" then paintTreadmill else nil
	if not painter then
		return
	end
	if inst:IsA("BasePart") then
		painter(inst)
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			painter(d)
		end
	end
end

-- Resolve a Blender template from ReplicatedStorage/BlenderAssets/<AssetName>
-- first, then from Models.BLENDER_ASSETS[AssetName] if an rbxassetid:// is set.
function Models.resolveBlender(assetName: string): Instance?
	local folder = ReplicatedStorage:FindFirstChild("BlenderAssets")
	if folder then
		local direct = folder:FindFirstChild(assetName)
		if direct and (direct:IsA("Model") or direct:IsA("BasePart")) then
			return direct
		end
		local fbName = ({
			Aetherion = "Astraea",
			Castle_Tier1 = "Castle_Tier2",
		})[assetName]
		if fbName then
			local fb = folder:FindFirstChild(fbName)
			if fb and (fb:IsA("Model") or fb:IsA("BasePart")) then
				return fb
			end
		end
	end
	local assetId = Models.BLENDER_ASSETS[assetName]
	if type(assetId) ~= "string" or assetId == "" or string.sub(assetId, 1, 13) ~= "rbxassetid://" then
		return nil
	end
	local cached = blenderTemplates[assetName]
	if cached == false then return nil end
	if cached ~= nil then return cached :: Instance end
	local ok, res = pcall(function()
		return AssetService:CreateMeshPartAsync(assetId, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
	end)
	if not ok or not res then
		blenderTemplates[assetName] = false
		return nil
	end
	local meshPart = res :: MeshPart
	meshPart.Name = assetName
	configureVisualParts(meshPart, nil)
	meshPart.Parent = nil
	blenderTemplates[assetName] = meshPart
	return meshPart
end

function Models.cloneBlender(assetName: string, tint: Color3?): Instance?
	local tpl = Models.resolveBlender(assetName)
	if not tpl then return nil end
	local copy = tpl:Clone()
	configureVisualParts(copy, tint, assetName:sub(1, 5) == "Tree_", assetName:sub(1, 4) == "Egg_", assetName:sub(1, 8) == "Cluster_")
	return copy
end

-- Place a Blender Model or BasePart upright with its bounding-box base at `pos`,
-- scaled uniformly to `height` studs. Returns nil if no Blender asset exists.
function Models.placeBlender(assetName: string, parent: Instance, pos: Vector3, height: number, yaw: number?, tint: Color3?): Instance?
	local copy = Models.cloneBlender(assetName, tint)
	if not copy then return nil end
	local isTree = assetName:sub(1, 5) == "Tree_"
	local isCluster = assetName:sub(1, 8) == "Cluster_"
	local isGazebo = assetName == "Hatchery_Gazebo"
	local isCastle = assetName:sub(1, 11) == "Castle_Tier"

	local function configureCollision(part: BasePart)
		local lower = string.lower(part.Name)
		if isTree then
			local isTrunk = lower:find("trunk", 1, true) ~= nil
				or lower:find("bark", 1, true) ~= nil
				or lower:find("wood", 1, true) ~= nil
				or lower:find("root", 1, true) ~= nil
			part.CanCollide = isTrunk
			part.CanQuery = isTrunk
			part.CanTouch = false
			part.CastShadow = isTrunk
		elseif isCluster then
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = false
		elseif isGazebo then
			local isSolid = lower:find("pillar", 1, true) ~= nil
				or lower:find("column", 1, true) ~= nil
				or lower:find("rail", 1, true) ~= nil
				or lower:find("post", 1, true) ~= nil
				or lower:find("pedestal", 1, true) ~= nil
				or lower:find("wall", 1, true) ~= nil
				or lower:find("base", 1, true) ~= nil
			part.CanCollide = isSolid
			part.CanQuery = isSolid
			part.CanTouch = false
		elseif isCastle then
			local isSolid = lower:find("wall", 1, true) ~= nil
				or lower:find("tower", 1, true) ~= nil
				or lower:find("keep", 1, true) ~= nil
				or lower:find("base", 1, true) ~= nil
				or lower:find("pillar", 1, true) ~= nil
				or lower:find("stone", 1, true) ~= nil
			part.CanCollide = isSolid
			part.CanQuery = isSolid
			part.CanTouch = false
		end
	end

	if isTree or isCluster or isGazebo or isCastle then
		if copy:IsA("BasePart") then
			configureCollision(copy)
		end
		for _, part in copy:GetDescendants() do
			if part:IsA("BasePart") then
				configureCollision(part)
			end
		end
	end
	local rot = CFrame.Angles(0, yaw or 0, 0)
	if copy:IsA("Model") then
		local _, bboxSize = copy:GetBoundingBox()
		if bboxSize.Y > 0.001 then
			local s = height / bboxSize.Y
			copy:ScaleTo(math.max(0.01, s))
		end
		local curPivot = copy:GetPivot()
		local bboxCF, scaledSize = copy:GetBoundingBox()
		local bottomOffset = curPivot.Position.Y - (bboxCF.Position.Y - scaledSize.Y * 0.5)
		copy:PivotTo(CFrame.new(pos + Vector3.new(0, bottomOffset, 0)) * rot)
		copy.Parent = parent
		return copy
	elseif copy:IsA("BasePart") then
		local sy = math.max(0.001, copy.Size.Y)
		local s = height / sy
		copy.Size = copy.Size * s
		copy.CFrame = CFrame.new(pos + Vector3.new(0, height * 0.5, 0)) * rot
		copy.Parent = parent
		return copy
	end
	copy:Destroy()
	return nil
end

local function buildTemplate(key: string): MeshPart?
	local def = ASSETS[key]
	if not def then return nil end
	local ok, res = pcall(function()
		return AssetService:CreateMeshPartAsync(def.mesh, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
	end)
	if not ok or not res then return nil end
	local meshPart = res :: MeshPart
	pcall(function()
		meshPart.TextureID = def.texture
	end)
	meshPart.Name = key
	meshPart.Anchored = true
	meshPart.CanCollide = false
	meshPart.CanQuery = false
	meshPart.CanTouch = false
	meshPart.CastShadow = false
	meshPart.Size = def.size
	meshPart.Parent = nil
	return meshPart
end

-- Returns a fresh MeshPart for a registered key, or nil when unavailable.
-- Prioritizes a matching Blender MeshPart when available.
function Models.create(key: string): MeshPart?
	local blenderName = Models.BLENDER_KEY_MAP[key] or key
	local blenderTpl = Models.resolveBlender(blenderName)
	if blenderTpl and blenderTpl:IsA("MeshPart") then
		local copy = blenderTpl:Clone()
		configureVisualParts(copy, nil)
		return copy
	end
	local cached = templates[key]
	if cached == false then return nil end
	if cached == nil then
		local built = buildTemplate(key)
		if not built then
			templates[key] = false
			return nil
		end
		templates[key] = built
		cached = built
	end
	local copy = (cached :: MeshPart):Clone()
	copy.Anchored = true
	copy.CanCollide = false
	copy.CanQuery = false
	copy.CanTouch = false
	return copy
end

function Models.assetSize(key: string): Vector3?
	local blenderName = Models.BLENDER_KEY_MAP[key] or key
	local blenderTpl = Models.resolveBlender(blenderName)
	if blenderTpl and blenderTpl:IsA("BasePart") then
		return blenderTpl.Size
	end
	local def = ASSETS[key]
	return def and def.size or nil
end

-- Assemble a sculpted dragon from a set ("dragon_e", "dragon_c", ...) as static
-- anchored parts under `parent`, rooted at `cf`, scaled by `scale`. Prioritizes
-- a matching Blender dragon model when imported or configured.
function Models.dragon(parent: Instance, cf: CFrame, scale: number, setName: string, tint: Color3?, namePrefix: string?): Model?
	local blenderName = Models.BLENDER_KEY_MAP[setName] or setName
	local blenderCopy = Models.cloneBlender(blenderName, tint)
	if blenderCopy then
		local model: Model
		if blenderCopy:IsA("Model") then
			model = blenderCopy
		else
			model = Instance.new("Model")
			blenderCopy.Parent = model
		end
		model.Name = (namePrefix or "Dragon") .. "_" .. setName
		local _, bboxSize = model:GetBoundingBox()
		local targetHeight = 6.5 * scale
		if bboxSize.Y > 0.001 then
			model:ScaleTo(math.max(0.01, targetHeight / bboxSize.Y))
		end
		local curPivot = model:GetPivot()
		local bboxCF, scaledSize = model:GetBoundingBox()
		local bottomOffset = curPivot.Position.Y - (bboxCF.Position.Y - scaledSize.Y * 0.5)
		model:PivotTo(cf * CFrame.new(0, bottomOffset, 0))
		model.Parent = parent
		return model
	end
	local spec = Models.DRAGONS[setName]
	if not spec then return nil end
	local model = Instance.new("Model")
	model.Name = (namePrefix or "Dragon") .. "_" .. setName
	local list: { any } = {
		{ "body", spec.body },
		{ "head", spec.head },
		{ "tail", spec.tail },
	}
	if spec.wingL then table.insert(list, { "wingL", spec.wingL }) end
	if spec.wingR then table.insert(list, { "wingR", spec.wingR }) end
	for _, entry in list do
		local part = Models.create(entry[2].key)
		if not part then
			model:Destroy()
			return nil
		end
		part.Name = entry[1]
		part.Size = entry[2].size * scale
		part.CFrame = cf * CFrame.new(entry[2].offset * scale)
		if tint then part.Color = tint end
		part.Parent = model
	end
	model.Parent = parent
	return model
end

-- Place a single mesh upright with its base resting on `pos`, scaled uniformly
-- so its height is `height` studs. Prioritizes BlenderAssets when present.
function Models.place(key: string, parent: Instance, pos: Vector3, height: number, yaw: number?, tint: Color3?, biome: string?): Instance?
	local defaultName = Models.BLENDER_KEY_MAP[key] or key
	local blenderName = defaultName
	if key == "tree" then
		local b = biome and string.lower(biome) or nil
		if b == "snow" or b == "ice" or b == "glacier" or b == "frozen" then
			blenderName = "Tree_FrozenPine"
		elseif b == "celestial" or b == "crystal" then
			blenderName = "Tree_CelestialBlossom"
		elseif b == "swamp" or b == "shadow" then
			blenderName = "Tree_SwampWillow"
		elseif b == "meadow" or b == "hub" or b == "valley" or b == "jungle" or b == "coast" or b == "prehistoric" then
			blenderName = (height < 13) and "Tree_EmeraldFern" or "Tree_MeadowBroadleaf"
		elseif tint then
			local h, s, v = tint:ToHSV()
			if h >= 0.52 and h <= 0.64 and s >= 0.28 then
				blenderName = "Tree_FrozenPine"
			elseif (h >= 0.72 or h <= 0.14) and s >= 0.22 then
				blenderName = "Tree_CelestialBlossom"
			elseif (v < 0.52 or (h >= 0.42 and h < 0.52)) and s >= 0.22 then
				blenderName = "Tree_SwampWillow"
			elseif height < 13 then
				blenderName = "Tree_EmeraldFern"
			end
		end
	elseif (key == "crystal" or key == "rock") and tint then
		local h, s = tint:ToHSV()
		if h >= 0.50 and h <= 0.68 and s > 0.12 then
			blenderName = "Cluster_FrozenGeode"
		end
	end
	local useHeight = height
	local useYaw = yaw
	local useTint = tint
	if key == "tree" then
		-- Subtle organic forest variation: +/-12% uniform scale, slight yaw jitter, +/-6% hue/value shift.
		local hash = math.sin(pos.X * 12.9898 + pos.Z * 78.233) * 43758.5453
		local frac = hash - math.floor(hash)
		local frac2 = (hash * 1.7) - math.floor(hash * 1.7)
		useHeight = height * (0.88 + frac * 0.24)
		if useYaw == nil then
			useYaw = frac2 * math.pi * 2
		end
		if useTint then
			local h, s, v = useTint:ToHSV()
			h = (h + (frac - 0.5) * 0.06) % 1
			v = math.clamp(v * (0.94 + frac2 * 0.12), 0.15, 1)
			useTint = Color3.fromHSV(h, s, v)
		end
	end
	local blenderPlaced = Models.placeBlender(blenderName, parent, pos, useHeight, useYaw, useTint)
	if not blenderPlaced and blenderName ~= defaultName then
		blenderPlaced = Models.placeBlender(defaultName, parent, pos, useHeight, useYaw, useTint)
	end
	if blenderPlaced then
		return blenderPlaced
	end
	local part = Models.create(key)
	local def = ASSETS[key]
	if not part or not def then return nil end
	local scale = height / def.size.Y
	part.Size = def.size * scale
	part.CFrame = CFrame.new(pos + Vector3.new(0, height * 0.5, 0)) * CFrame.Angles(0, yaw or 0, 0)
	if tint then part.Color = tint end
	part.Parent = parent
	return part
end

-- Place a sculpted egg with its base at `bottomCenter`, `height` studs tall.
-- Prioritizes BlenderAssets when present and returns a strictly upright BasePart handle.
function Models.egg(parent: Instance, bottomCenter: Vector3, height: number, tint: Color3?, runeStyle: boolean?, tierHeight: number?): BasePart?
	local key = runeStyle and "rune_egg" or "egg"
	local defaultName = Models.BLENDER_KEY_MAP[key] or key
	local blenderName = defaultName
	local pickH = tierHeight or height
	if pickH <= 1.35 then
		blenderName = "Egg_Tiny"
	elseif pickH <= 2.05 then
		blenderName = "Egg_Small"
	elseif pickH <= 3.05 then
		blenderName = "Egg_Medium"
	elseif pickH <= 5.05 then
		blenderName = "Egg_Large"
	elseif pickH <= 8.05 then
		blenderName = "Egg_Titan"
	else
		blenderName = "Egg_Colossal"
	end
	local yaw = math.rad(18)
	local blenderPlaced = Models.placeBlender(blenderName, parent, bottomCenter, height, yaw, tint)
	if not blenderPlaced and blenderName ~= defaultName then
		blenderPlaced = Models.placeBlender(defaultName, parent, bottomCenter, height, yaw, tint)
	end
	if blenderPlaced then
		if blenderPlaced:IsA("BasePart") then
			return blenderPlaced
		elseif blenderPlaced:IsA("Model") then
			local bboxCF, _ = blenderPlaced:GetBoundingBox()
			local eggRoot = Instance.new("Part")
			eggRoot.Name = "EggRoot"
			eggRoot.Size = Vector3.new(1, 1, 1)
			eggRoot.Transparency = 1
			eggRoot.Anchored = true
			eggRoot.CanCollide = false
			eggRoot.CanQuery = false
			eggRoot.CanTouch = false
			eggRoot.CastShadow = false
			eggRoot.CFrame = CFrame.new(bboxCF.Position) * CFrame.Angles(0, yaw, 0)
			eggRoot.Parent = blenderPlaced
			for _, d in blenderPlaced:GetDescendants() do
				if d:IsA("BasePart") and d ~= eggRoot then
					local weld = Instance.new("WeldConstraint")
					weld.Part0 = eggRoot
					weld.Part1 = d
					weld.Parent = eggRoot
				end
			end
			blenderPlaced.PrimaryPart = eggRoot
			return eggRoot
		end
	end
	local part = Models.create(key)
	local def = ASSETS[key]
	if not part or not def then return nil end
	local scale = height / def.size.Y
	part.Size = def.size * scale
	part.CFrame = CFrame.new(bottomCenter + Vector3.new(0, height * 0.5, 0)) * CFrame.Angles(0, yaw, 0)
	if tint then part.Color = tint end
	part.Parent = parent
	return part
end

-- Soften a strong colour so it can multiply a painted texture without
-- muddying the artwork: 0 = untouched texture, 1 = fully tinted.
function Models.tintFor(color: Color3, amount: number): Color3
	return Color3.new(1, 1, 1):Lerp(color, math.clamp(amount, 0, 1))
end

function Models.snapToGround(inst: Instance, targetY: number, yaw: number?)
	if typeof(inst) ~= "Instance" then
		warn("[Models.snapToGround] Expected Instance, got " .. typeof(inst))
		return
	end
	if inst:IsA("Model") then
		if not inst:FindFirstChildWhichIsA("BasePart", true) then
			warn("[Models.snapToGround] Model has no BaseParts: " .. inst:GetFullName())
			return
		end
		if yaw ~= nil then
			inst:PivotTo(CFrame.new(inst:GetPivot().Position) * CFrame.Angles(0, yaw, 0))
		end
		local cf, size = inst:GetBoundingBox()
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		local worldHeight = math.abs(r.Y) * size.X + math.abs(u.Y) * size.Y + math.abs(l.Y) * size.Z
		local minY = cf.Position.Y - worldHeight * 0.5
		local deltaY = targetY - minY
		if math.abs(deltaY) > 0.001 then
			inst:PivotTo(inst:GetPivot() + Vector3.new(0, deltaY, 0))
		end
	elseif inst:IsA("BasePart") then
		if yaw ~= nil then
			inst.CFrame = CFrame.new(inst.CFrame.Position) * CFrame.Angles(0, yaw, 0)
		end
		local cf = inst.CFrame
		local size = inst.Size
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		local worldHeight = math.abs(r.Y) * size.X + math.abs(u.Y) * size.Y + math.abs(l.Y) * size.Z
		local minY = cf.Position.Y - worldHeight * 0.5
		local deltaY = targetY - minY
		if math.abs(deltaY) > 0.001 then
			inst.CFrame = cf + Vector3.new(0, deltaY, 0)
		end
	else
		warn("[Models.snapToGround] Unsupported instance class '" .. inst.ClassName .. "' (" .. inst:GetFullName() .. ")")
	end
end

return Models

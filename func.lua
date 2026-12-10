-- Shatter & Reforge: Part Functions. What each part of the body gives.
-- The parts form groups. Every tier of a part (and every level past Undying) is
-- one point for its group; a group turns its points into gifts. Tank, Regen and
-- Damage gifts are scaled by the path's aptitude, and each path has gifts of
-- its own for some groups. Essence veins (core/essence.lua) add to the same totals.
SRF = SRF or {};
local F = SRF.Func or {};
SRF.Func = F;

-- mod = the scaled modifier that carries the stat (Settings/Modifiers/SRF_Func_Modifiers.xml);
-- stats without one are read by this mod's own scripts through F.Get.
F.STAT = {
	pain = { t = "Pain tolerance", mod = "SRF_Mod_Fn_Pain", axis = "tank", w = 20 },
	guard = { t = "Guard rate", mod = "SRF_Mod_Fn_Guard", pct = true, axis = "tank", w = 200 },
	tough = { t = "Toughness", mod = "SRF_Mod_Fn_Tough", pct = true, axis = "tank", w = 100 },
	strong = { t = "Body Strength", mod = "SRF_Mod_Fn_Strong", axis = "tank", w = 20 },
	power = { t = "Power", mod = "SRF_Mod_Fn_Power", pct = true, axis = "dmg", w = 100 },
	acc = { t = "Accuracy", mod = "SRF_Mod_Fn_Acc", pct = true, axis = "dmg", w = 200 },
	pen = { t = "Penetration", mod = "SRF_Mod_Fn_Pen", pct = true, axis = "dmg", w = 400 },
	catch = { t = "Artifact suppression", mod = "SRF_Mod_Fn_Catch", pct = true, axis = "dmg", w = 100 },
	pool = { t = "Vitality pool", pct = true, axis = "regen", w = 50 },
	heal = { t = "Healing speed", pct = true, axis = "regen", w = 100 },
	cost = { t = "Healing cost", pct = true, axis = "regen", w = 100, less = true },
	control = { t = "Control over Wildness", pct = true, axis = "regen", w = 25 },
	sink = { t = "Wildness sinks", pct = true, axis = "regen", w = 20, faster = true },
	qi = { t = "True Qi", mod = "SRF_Mod_Fn_Qi", pct = true },
	qirec = { t = "True Qi recovery", mod = "SRF_Mod_Fn_QiRec", pct = true },
	qicost = { t = "True Qi cost", mod = "SRF_Mod_Fn_QiCost", pct = true, less = true },
	move = { t = "Movement", mod = "SRF_Mod_Fn_Move", pct = true },
	age = { t = "Lifespan", mod = "SRF_Mod_Fn_Age", unit = " years" },
	tuna = { t = "Breathing", mod = "SRF_Mod_Fn_Tuna", pct = true },
	eat = { t = "Essences from devouring", mod = "SRF_Mod_Fn_Eat", pct = true },
	eatmax = { t = "Devour quality limit", mod = "SRF_Mod_Fn_EatMax", whole = true },
	food = { t = "Vitality from food", pct = true },
};
F.STAT_ORDER = { "power", "acc", "pen", "catch", "tough", "guard", "strong", "pain", "pool", "heal", "cost", "control", "sink",
	"qi", "qirec", "qicost", "move", "age", "tuna", "eat", "eatmax", "food" };
F.AXIS_TITLE = { tank = "Tank", regen = "Regen", dmg = "Damage" };
F.CAP = { cost = 0.4, qicost = 0.5 };

local function sides(...)
	local out = {};
	for _, side in ipairs({ "Left", "Right" }) do
		for _, n in ipairs({ ... }) do out[#out + 1] = side .. n; end
	end
	return out;
end

F.GROUPS = {
	{ key = "skull", title = "Skull", parts = { "Skull" }, gifts = { { "pain", 0.05 }, { "guard", 0.005 } },
		say = "The helm of bone. It decides how much pain the body takes and still stands." },
	{ key = "brain", title = "Brain", parts = { "Brain", "LimbicSystem" }, gifts = { { "control", 0.04 } },
		say = "The mind over the flesh. It keeps regrowth from running wild." },
	{ key = "eyes", title = "Eyes", parts = { "LeftEye", "RightEye" }, gifts = { { "acc", 0.005 } },
		say = "What is seen clearly is struck cleanly." },
	{ key = "senses", title = "Ears and nose", parts = { "LeftEar", "RightEar", "Nose" }, gifts = { { "guard", 0.003 } },
		say = "A blow heard coming is half turned already." },
	{ key = "maw", title = "Mouth to gut", parts = { "Mouth", "Throat", "Stomach", "Intestines" }, gifts = { { "eat", 0.01 }, { "eatmax", 1 / 9 }, { "food", 0.01 } },
		say = "The road of everything devoured. It decides how much the body gets out of what it eats." },
	{ key = "heart", title = "Heart", parts = { "Heart" }, gifts = { { "pool", 0.04 } },
		say = "The well of Vitality." },
	{ key = "lungs", title = "Lungs", parts = { "Lung" }, gifts = { { "qirec", 0.03 }, { "tuna", 0.03 } },
		say = "Breath in, True Qi out." },
	{ key = "liver", title = "Liver", parts = { "Liver" }, gifts = { { "sink", 0.05 } },
		say = "It clears what regrowth leaves behind, so Wildness settles sooner." },
	{ key = "spleen", title = "Spleen", parts = { "Spleen" }, gifts = { { "cost", 0.02 } },
		say = "It wastes nothing. Healing costs less Vitality." },
	{ key = "kidneys", title = "Kidneys and essence gate", parts = { "Kidney", "Genitals" }, gifts = { { "heal", 0.015 }, { "age", 2 } },
		say = "The root of life. Wounds close faster and the years stretch." },
	{ key = "core", title = "Spine, hips and ribs", parts = { "Spine", "Pelvis", "LeftRibs1", "RightRibs1" }, gifts = { { "strong", 0.05 } },
		say = "The frame everything hangs from. A stronger frame is a body that is harder to kill." },
	{ key = "torso", title = "Flesh of the trunk", parts = { "HeadFlesh", "Chest", "Dorsum", "Belly", "Loin", "Hips" }, gifts = { { "tough", 0.003 } },
		say = "The wall in front of the organs." },
	{ key = "arms", title = "Arms", parts = sides("Scapula", "Shoulder", "Humerus", "Postbrachium", "RadiusAndUlna", "Forearm"), gifts = { { "power", 0.0015 } },
		say = "Where a blow gets its weight." },
	{ key = "hands", title = "Hands and fingers", parts = sides("Metacarpal", "Hand", "Thumb", "ForeFinger", "MiddleFinger", "RingFinger", "LittleFinger"),
		gifts = { { "pen", 0.0005 }, { "catch", 0.001 } },
		say = "The point of the blow: what gets through a guard, and what catches an artifact in flight." },
	{ key = "legs", title = "Legs", parts = sides("Thighbone", "Thigh", "Tibia", "Crus"), gifts = { { "tough", 0.0015 }, { "move", 0.0015 } },
		say = "What keeps the body standing, and gets it there." },
	{ key = "feet", title = "Feet", parts = sides("Metatarsus", "Foot"), gifts = { { "move", 0.002 }, { "qicost", 0.001 } },
		say = "Light feet spend less." },
};
F.byKey, F.groupOf = {}, {};
for _, g in ipairs(F.GROUPS) do
	F.byKey[g.key] = g;
	for _, p in ipairs(g.parts) do F.groupOf[p] = g; end
end
-- a part of another race that is in no group gives by its kind
F.KIND_GIFT = { Bone = { "tough", 0.0015 }, Flesh = { "power", 0.0015 }, Organ = { "qi", 0.01 } };

-- What a path draws from a group, per point. `floor` gifts only count whole steps.
F.PATH = {
	Thunder = {
		{ g = { "core" }, key = "marrowCap", per = 1, say = "Thunder Marrow capacity +%s" },
		{ g = { "skull" }, key = "reply", per = 0.005, pct = true, say = "Heaven's Reply strikes %s harder" },
		{ g = { "hands" }, key = "marrowLand", per = 0.02, say = "%s more Thunder Marrow for each blow landed" },
	},
	Asura = {
		{ g = { "heart" }, key = "fervorCap", per = 1 / 3, floor = true, say = "Battle Fervor can rise %s higher" },
		{ g = { "arms" }, key = "fervorHits", per = 1 / 36, floor = true, max = 2, say = "Fervor is earned %s blow sooner" },
		{ g = { "torso" }, key = "wind", per = 0.01, pct = true, say = "Second Wind closes %s more" },
	},
	Bone = {
		{ g = { "core" }, key = "plates", per = 1 / 6, floor = true, say = "%s more bone plate" },
		{ g = { "hands" }, key = "splinter", per = 0.01, pct = true, say = "Splinters hurt %s more" },
		{ g = { "skull" }, key = "plateCost", per = 0.02, pct = true, max = 0.6, say = "Plates regrow for %s less Vitality" },
	},
	Poison = {
		{ g = { "liver" }, key = "toxinCap", per = 3, say = "Toxin Reservoir +%s" },
		{ g = { "lungs" }, key = "miasma", per = 0.05, say = "The miasma reaches %s paces further" },
		{ g = { "maw" }, key = "drink", per = 0.02, pct = true, say = "Venom wounds fill the reservoir %s more" },
	},
	Furnace = {
		{ g = { "heart", "liver", "spleen", "lungs", "kidneys" }, key = "harmony", per = 0.01, pct = true, say = "Every harmony is worth %s more" },
		{ g = { "maw" }, key = "foodPath", per = 0.01, pct = true, say = "Food gives %s more Vitality again" },
		{ g = { "heart" }, key = "share", per = 0.03, pct = true, say = "Share the Hearth closes %s more" },
	},
	Mountain = {
		{ g = { "legs" }, key = "storedCap", per = 1, say = "Stored weight cap +%s" },
		{ g = { "core" }, key = "cut", per = 0.001, pct = true, say = "Under the burden every blow hurts %s less again" },
		{ g = { "torso" }, key = "stand", per = 0.2, unit = " s", say = "Stand as the Mountain lasts %s longer" },
	},
	Nirvana = {
		{ g = { "heart" }, key = "emberDays", per = 1 / 3, floor = true, max = 6, unit = " day", say = "An Ember rekindles %s sooner" },
		{ g = { "torso" }, key = "shed", per = 0.01, pct = true, max = 0.5, say = "The raw skin after Shed the Ash lasts %s shorter" },
		{ g = { "lungs" }, key = "immolate", per = 0.03, pct = true, say = "Immolate burns %s hotter" },
	},
};

-- Pairs of secret bodies. Worn together, a pair gives a bonus of its own: the gift below at the fifth layer of
-- both, and a fifth of it for each layer the weaker of the two has. The second set of bodies (Source/Tools/combos.py)
-- was drawn so that every one of them is half of a pair.
local function pair(name, a, b, gift, say) return { name = name, a = "SRF_SP_" .. a, b = "SRF_SP_" .. b, gift = gift, say = say }; end
F.COMBOS = {
	Asura = {
		pair("Eight Limbs", "Asura_Arms", "Asura_Kicks", { acc = 0.10 }, "Arms and legs strike in one rhythm."),
		pair("Iron Drum", "Asura_ScarSkin", "Asura_Ribs", { tough = 0.10, guard = 0.04 }, "Scar over bone: the blow rings and is thrown back."),
		pair("Red Gaze", "Asura_Knuckles", "Asura_Eyes", { pen = 0.04, power = 0.06 }, "The eyes find the gap; the knuckles go through it."),
	},
	Thunder = {
		pair("Storm Hands", "Thunder_Fist", "Thunder_Palm", { pen = 0.05, power = 0.06 }, "Fist and palm: the clap and the arc."),
		pair("Thunderhead", "Thunder_Legs", "Thunder_Elbows", { power = 0.10 }, "The stride carries the elbow in."),
		pair("Grounded", "Thunder_Spine", "Thunder_Hide", { tough = 0.10 }, "What the hide takes, the spine carries to earth."),
		pair("Storm Sense", "Thunder_Skull", "Thunder_Ears", { guard = 0.06 }, "The blow is heard before it is thrown."),
	},
	Bone = {
		pair("Ivory Arsenal", "Bone_RibFan", "Bone_Gauntlets", { pen = 0.05, power = 0.05 }, "Blades from the ribs, points from the hands."),
		pair("Full Plate", "Bone_Carapace", "Bone_Greaves", { tough = 0.14 }, "Bone from crown to shin."),
		pair("Battering Ram", "Bone_Crown", "Bone_Scapulae", { power = 0.06, guard = 0.04 }, "Head down, shoulders up."),
	},
	Poison = {
		pair("Two Fangs", "Poison_Fangs", "Poison_Spit", { acc = 0.08, power = 0.04 }, "One fang in the hand, one in the mouth."),
		pair("Sting and Scale", "Poison_Tail", "Poison_Scales", { guard = 0.05, pen = 0.03 }, "What cannot be touched, and what touches."),
		pair("Clean Blood", "Poison_Skin", "Poison_Kidneys", { tough = 0.08, heal = 0.10 }, "Poison on the outside only."),
	},
	Furnace = {
		pair("Fire and Roar", "Furnace_Palms", "Furnace_Throat", { power = 0.10 }, "The five fires leave by hand and by mouth."),
		pair("Sealed Cauldron", "Furnace_Kidneys", "Furnace_Belly", { tough = 0.10, pool = 0.10 }, "A cauldron that does not leak."),
		pair("Water Meets Fire", "Furnace_Heart", "Furnace_Marrow", { heal = 0.15, qi = 0.10 }, "Fire above, water below, and neither puts the other out."),
	},
	Mountain = {
		pair("Avalanche", "Mountain_Fists", "Mountain_Stomp", { power = 0.12 }, "The mountain comes down hand and foot."),
		pair("Unbroken Ridge", "Mountain_Brow", "Mountain_Ribs", { tough = 0.12, guard = 0.04 }, "Cliff above, bedrock below."),
		pair("Root and Peak", "Mountain_Legs", "Mountain_Shoulders", { tough = 0.06, power = 0.06 }, "What stands, and what it holds up."),
	},
	Nirvana = {
		pair("Falling Phoenix", "Nirvana_Wings", "Nirvana_Kick", { power = 0.12 }, "It rises on the wings and comes down on the heel."),
		pair("Burning Gaze", "Nirvana_Talons", "Nirvana_Eyes", { pen = 0.05, acc = 0.06 }, "What the eyes light, the talons take."),
		pair("Ash and Bone", "Nirvana_Skin", "Nirvana_Bones", { tough = 0.10, heal = 0.10 }, "Nothing left to burn."),
	},
};

-- The layer a secret body is worn at: 0 unless it is in a slot and running.
function F.Worn(npc, name)
	local lv = 0;
	pcall(function()
		local sp = SRF.Bodies.Data(npc, name);
		if sp ~= nil and sp.IsRuning and sp.EKind ~= CS.XiaWorld.g_emSuperPartEquptKind.None then lv = sp.Level; end
	end);
	return lv;
end

-- How strongly a path turns points into a gift of one axis (0.7 to 1.5).
function F.Apt(path, axis)
	if path == nil or axis == nil then return 1; end
	local role = SRF.Paths ~= nil and SRF.Paths.ROLE ~= nil and SRF.Paths.ROLE[path] or nil;
	if role == nil or role[axis] == nil then return 1; end
	return 0.5 + 0.2 * role[axis];
end

local function pointsOf(rec, name)
	local p = rec.parts[name];
	if p == nil or p.lost ~= nil then return 0; end
	return (p.tier or 0) + (p.over or 0);
end

function F.Points(rec, group)
	local n = 0;
	for _, name in ipairs(group.parts) do n = n + pointsOf(rec, name); end
	return n;
end

local function pathValue(e, pts)
	local v = e.per * pts;
	if e.floor then v = math.floor(v + 1e-6); end
	if e.max ~= nil and v > e.max then v = e.max; end
	return v;
end

-- Everything the body gives right now: { stat = { key = value }, path = { key = value }, points = { group = n }, axis = { tank, regen, dmg } }.
function F.Compute(rec, path, npc)
	local out = { stat = {}, path = {}, points = {}, combos = {}, axis = { tank = 0, regen = 0, dmg = 0 } };
	local scale = (SRF.Settings ~= nil and SRF.Settings.gifts) or 1;
	for _, g in ipairs(F.GROUPS) do
		local pts = F.Points(rec, g);
		out.points[g.key] = pts;
		if pts > 0 then
			for _, gift in ipairs(g.gifts) do
				local st = F.STAT[gift[1]];
				out.stat[gift[1]] = (out.stat[gift[1]] or 0) + gift[2] * pts * F.Apt(path, st.axis) * scale;
			end
		end
	end
	-- parts of a body that is not human
	for name, p in pairs(rec.parts) do
		if F.groupOf[name] == nil and p.kind ~= nil and F.KIND_GIFT[p.kind] ~= nil and p.lost == nil then
			local gift = F.KIND_GIFT[p.kind];
			local st = F.STAT[gift[1]];
			out.stat[gift[1]] = (out.stat[gift[1]] or 0) + gift[2] * ((p.tier or 0) + (p.over or 0)) * F.Apt(path, st.axis) * scale;
		end
	end
	if SRF.Ess ~= nil and SRF.Ess.AddGifts ~= nil then SRF.Ess.AddGifts(out, rec, path); end
	-- pairs of secret bodies worn together
	local sets = path and F.COMBOS[path] or nil;
	if sets ~= nil and npc ~= nil then
		for _, c in ipairs(sets) do
			local la, lb = F.Worn(npc, c.a), F.Worn(npc, c.b);
			local lv = math.min(la, lb);
			out.combos[#out.combos + 1] = { def = c, layer = lv, a = la, b = lb };
			if lv > 0 then
				for k, v in pairs(c.gift) do
					out.stat[k] = (out.stat[k] or 0) + v * (lv / 5) * F.Apt(path, F.STAT[k].axis) * scale;
				end
			end
		end
	end
	local list = path and F.PATH[path] or nil;
	if list ~= nil then
		for _, e in ipairs(list) do
			local pts = 0;
			for _, gk in ipairs(e.g) do pts = pts + (out.points[gk] or 0); end
			out.path[e.key] = (out.path[e.key] or 0) + pathValue(e, pts);
		end
	end
	for k, cap in pairs(F.CAP) do
		if (out.stat[k] or 0) > cap then out.stat[k] = cap; end
	end
	for k, v in pairs(out.stat) do
		local st = F.STAT[k];
		if st.axis ~= nil and st.w ~= nil then out.axis[st.axis] = out.axis[st.axis] + v * st.w; end
	end
	return out;
end

-- A gift by key (a stat or a path gift), 0 when the character has none.
function F.Get(rec, key)
	local g = rec ~= nil and rec.gift or nil;
	return (g ~= nil and g[key]) or 0;
end

local function setScaled(npc, rec, name, v)
	rec.fnMod = rec.fnMod or {};
	local cur = rec.fnMod[name] or 0;
	local has = false;
	pcall(function() has = npc.PropertyMgr:FindModifier(name, nil) ~= nil; end);
	if math.abs(cur - v) < 0.00005 and (has or v == 0) then return false; end
	pcall(function() npc.PropertyMgr:RemoveModifier(name, true); end);
	if v ~= 0 then
		local ok, err = pcall(function() npc.PropertyMgr:AddModifier(name, v, false, 1, false, -1); end);
		if not ok then SRF.Util.Log("Func: modifier %s failed: %s", name, tostring(err)); end
	end
	rec.fnMod[name] = v;
	return true;
end

-- Brings a character's gifts and the modifiers that carry them up to date.
function F.Sync(npc, rec)
	local path = SRF.Reforge.PathOf(npc);
	local out = F.Compute(rec, path, npc);
	local flat = {};
	for k, v in pairs(out.stat) do flat[k] = v; end
	for k, v in pairs(out.path) do flat[k] = v; end
	rec.gift = flat;
	rec.axis = out.axis;
	for key, st in pairs(F.STAT) do
		if st.mod ~= nil then
			local v = out.stat[key] or 0;
			if st.whole then v = math.floor(v + 1e-6); end
			setScaled(npc, rec, st.mod, math.floor(v * 10000 + 0.5) / 10000);
		end
	end
	return out;
end

-- A path gift's amount without a sign: "12.0%", "3", "0.24", "2 day(s)".
function F.Plain(v, e)
	if e.pct then return string.format("%.1f%%", v * 100); end
	local s;
	if e.floor or v == math.floor(v) then s = tostring(math.floor(v + 1e-6)); else s = string.format("%.2f", v); end
	return s .. (e.unit or "");
end

function F.Format(key, v, e)
	local st = F.STAT[key] or e or {};
	if st.pct then
		local s = string.format("%.1f%%", math.abs(v) * 100);
		if st.less then return "-" .. s; end
		if st.faster then return s .. " faster"; end
		return "+" .. s;
	end
	if st.whole or (e ~= nil and e.floor) then return string.format("+%d%s", math.floor(v + 1e-6), st.unit or ""); end
	return string.format("+%s%s", (v == math.floor(v)) and tostring(math.floor(v)) or string.format((math.abs(v) < 0.1) and "%.3f" or "%.2f", v), st.unit or "");
end

-- What one part gives, for the chart.
-- Returns { title, points, count, lines = { { text, kind } } }, kind = "say" | "gen" | "path" | "tier".
function F.Describe(npc, rec, partName, kind)
	local path = SRF.Reforge.PathOf(npc);
	local g = F.groupOf[partName];
	local d = { lines = {} };
	local own = pointsOf(rec, partName);
	local scale = (SRF.Settings ~= nil and SRF.Settings.gifts) or 1;
	if g == nil then
		local gift = kind and F.KIND_GIFT[kind] or nil;
		d.title = "A part of its own";
		if gift ~= nil then
			local st = F.STAT[gift[1]];
			local per = gift[2] * F.Apt(path, st.axis) * scale;
			d.lines[1] = { string.format("%s %s for each tier. This part now: %s.", st.t, F.Format(gift[1], per), F.Format(gift[1], per * own)), "gen" };
		end
		return d;
	end
	local pts = F.Points(rec, g);
	d.title = g.title;
	d.points = pts;
	d.count = #g.parts;
	d.lines[#d.lines + 1] = { g.say, "say" };
	for _, gift in ipairs(g.gifts) do
		local st = F.STAT[gift[1]];
		local apt = F.Apt(path, st.axis);
		local per = gift[2] * apt * scale;
		local aptText = "";
		if path ~= nil and st.axis ~= nil and math.abs(apt - 1) > 0.001 then aptText = string.format(" (%s x%.1f)", path, apt); end
		if st.whole then
			d.lines[#d.lines + 1] = { string.format("%s: +1 for every %d tiers in the group. Group now: %s.", st.t, math.floor(1 / gift[2] + 0.5), F.Format(gift[1], gift[2] * pts)), "gen" };
		else
			d.lines[#d.lines + 1] = { string.format("%s %s a tier%s. Group now: %s.", st.t, F.Format(gift[1], per), aptText, F.Format(gift[1], per * pts)), "gen" };
		end
	end
	local list = path and F.PATH[path] or nil;
	if list ~= nil then
		for _, e in ipairs(list) do
			local mine = false;
			for _, gk in ipairs(e.g) do if gk == g.key then mine = true; end end
			if mine then
				local all = 0;
				for _, gk in ipairs(e.g) do all = all + F.Points(rec, F.byKey[gk]); end
				local now = pathValue(e, all);
				if e.floor then
					-- whole steps: say what one step is, how many tiers it takes, and how many steps there are now
					d.lines[#d.lines + 1] = { string.format("%s: %s for every %d tiers. Now: %s.", path, string.format(e.say, F.Plain(1, e)), math.floor(1 / e.per + 0.5), F.Plain(now, e)), "path" };
				else
					d.lines[#d.lines + 1] = { string.format("%s: %s (%s a tier).", path, string.format(e.say, F.Plain(now, e)), F.Plain(e.per, e)), "path" };
				end
			end
		end
	end
	return d;
end

-- The three totals, as whole numbers for the bars.
function F.Axis(rec)
	local a = rec ~= nil and rec.axis or nil;
	if a == nil then return 0, 0, 0; end
	return math.floor(a.tank + 0.5), math.floor(a.regen + 0.5), math.floor(a.dmg + 0.5);
end

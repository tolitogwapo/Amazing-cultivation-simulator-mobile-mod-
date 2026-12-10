-- Shatter & Reforge: what each path adds on top of the shared loop.
-- The tracker and the combat module call the hooks here; a path that has
-- nothing to say about a hook simply does not define it.
SRF = SRF or {};
local P = SRF.Paths or {};
SRF.Paths = P;

local XW = CS.XiaWorld;
P.by = P.by or {};

local function pathOf(npc)
	return SRF.Reforge.PathOf(npc);
end

local function call(hook, npc, rec, ...)
	local path = pathOf(npc);
	local t = path and P.by[path] or nil;
	if t ~= nil and t[hook] ~= nil then return t[hook](npc, rec, ...); end
end

function P.OnOpen(npc, rec, o, d) return call("OnOpen", npc, rec, o, d); end
function P.OnLanded(npc, rec, target) return call("OnLanded", npc, rec, target); end
function P.Tick(npc, rec, dt) return call("Tick", npc, rec, dt); end

local function setModifier(npc, name, on)
	pcall(function()
		local h = npc.LuaHelper;
		local has = h:GetModifierStack(name) > 0;
		if on and not has then h:AddModifier(name); end
		if not on and has then h:RemoveModifier(name); end
	end);
end

-- Sets how many stacks of a counted modifier a character carries.
local function setStacks(npc, name, n)
	pcall(function()
		local h = npc.LuaHelper;
		local cur = h:GetModifierStack(name);
		if cur == n then return; end
		if cur > n then
			-- at once: the helper's own removal only takes effect on the modifier's next step
			npc.PropertyMgr:RemoveModifier(name, true);
			cur = h:GetModifierStack(name);
		end
		for i = cur + 1, n do h:AddModifier(name); end
	end);
end
P.SetStacks = setStacks;

local function fx(name, npc, extra)
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play(name, npc, extra or {}); end);
	end
end

local function say(fmt, ...)
	local text = string.format(fmt, ...);
	pcall(function() world:AddMsg(text); end);
end

local function partTitle(npc, name)
	local disp = name;
	pcall(function() disp = npc.PropertyMgr.BodyData:GetPart(name).def.DisplayName; end);
	return tostring(disp);
end

--------------------------------------------------------------------------
-- Thunder-Tempered: tribulation is food. Lightning survived is kept in the
-- marrow; blows landed and taken add a little. It is not spent blow by blow:
-- it is held until Heaven's Reply lets all of it go at once (arts.lua), which
-- also happens by itself when the marrow is full. Lightning taken on top of a
-- full marrow burns the nerves.
--------------------------------------------------------------------------
local T = P.by.Thunder or {};
P.by.Thunder = T;
T.CHUNK = 25;          -- marrow spent on one blow
T.VIT_PER_BOLT = 6;    -- Vitality gained from each lightning injury
T.MOD = "SRF_Mod_ThunderMarrow";

function T.OnOpen(npc, rec, o)
	if o.mark ~= "Thunder" then return; end
	rec.vit = math.min(SRF.Data.VitMax(rec), (rec.vit or 0) + T.VIT_PER_BOLT);
	if o.def == "SRF_Dmg_NerveBurn" then return; end
	local cap = T.Cap(npc);
	rec.marrow = (rec.marrow or 0) + 10 + 30 * (o.peak or 0);
	if rec.marrow > cap then
		-- overcharge
		rec.marrow = cap * 0.4;
		SRF.Sched.After(0.4, function()
			SRF.Util.Try("Thunder.NerveBurn", function()
				SRF.Breaks.Inflict(npc, "Spine", "SRF_Dmg_NerveBurn", 0.3 + math.random() * 0.4, { src = "qi", mark = "Thunder", grade = o.grade });
				pcall(function() world:AddMsg(npc:GetName() .. ": the marrow holds more thunder than it can bear. Nerve Burn."); end);
			end);
		end, "nerve burn");
	end
	setModifier(npc, T.MOD, rec.marrow >= 20);
end

function T.OnLanded(npc, rec, target)
	T.Charge(npc, rec, T.GAIN_LAND + 0.6 * P.Layer(npc, "SRF_SP_Thunder_Fist"));
	-- a full marrow answers by itself
	if rec.marrow >= T.Cap(npc) then T.Reply(npc, target, true); end
end

function T.Tick(npc, rec, dt)
	-- thunder leaks away slowly outside battle
	local m = rec.marrow or 0;
	if m > 0 and not SRF.Combat.InFight(npc) then
		rec.marrow = math.max(0, m - 0.05 * dt);
		if m >= 20 and rec.marrow < 20 then setModifier(npc, T.MOD, false); end
	end
end

-- Invite the Bolt: lightning falls on the cultivator and breaks two or three parts.
function T.CallBolt(npc)
	local C = SRF.Combat;
	local rec = SRF.Data.Rec(npc, true);
	local stage = C.StageOf(npc);
	local grade = SRF.Util.Clamp(math.floor(2 + stage * 1.5), 3, 8);
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play("thunder_strike", npc, {}); end);
	end
	local n = 2 + ((math.random() < 0.5) and 1 or 0);
	local hit = {};
	local used = {};
	for i = 1, n do
		local part = nil;
		for try = 1, 6 do
			local c = C.PickPart(npc, rec, nil, 0.3);
			if c ~= nil and not used[c.name] then part = c; break; end
		end
		if part ~= nil then
			used[part.name] = true;
			local d = SRF.Breaks.Inflict(npc, part.name, "SRF_Dmg_CalledBolt", 0.3 + math.random() * 0.6, { src = "tribulation", mark = "Thunder", grade = grade });
			if d ~= nil then hit[#hit + 1] = part.name; end
		end
	end
	return hit, grade;
end

--------------------------------------------------------------------------
-- Bone Sovereign: the skeleton is the cultivation. Bones temper twice as fast
-- (Reforge.PathMult), a healed bone gives a little Vitality back, a harvested
-- bone is worth a grade more, and the body eats half as much again.
--------------------------------------------------------------------------
local Bn = P.by.Bone or {};
P.by.Bone = Bn;
Bn.FOOD = 1.5;             -- how much faster the body draws on food
Bn.VIT_PER_BONE = 4;       -- Vitality returned when a bone injury opens (the marrow answers)
Bn.HARVEST_BONUS = 1;      -- grades added to a harvested bone

function Bn.OnOpen(npc, rec, o)
	if o.kind ~= "Bone" then return; end
	rec.vit = math.min(SRF.Data.VitMax(rec), (rec.vit or 0) + Bn.VIT_PER_BONE);
end

-- Marrow Ignition: the spine is offered for a flood of True Qi and a burning strength.
function Bn.MarrowIgnition(npc)
	local C = SRF.Combat;
	local rec = SRF.Data.Rec(npc, true);
	local spine = C.PartInfo(npc, rec, "Spine");
	if spine == nil or spine.integrity < 0.5 then return false, "spine"; end
	local target = C.Target(npc);
	local grade = (target ~= nil) and SRF.Breaks.GradeOf(npc, "combat", target) or C.SelfGrade(npc);
	local d = SRF.Breaks.Inflict(npc, "Spine", "SRF_Dmg_MarrowIgnition", 0.4 + math.random() * 0.4, { src = "sacrifice", mark = "Flame", grade = grade });
	if d == nil then return false, "failed"; end
	pcall(function()
		local bp = npc.PropertyMgr.Practice.BodyPracticeData;
		bp:AddZhenQi(npc:GetProperty("BodyPratice_MaxZhenQi") * 0.6);
	end);
	pcall(function() npc.LuaHelper:AddModifier("SRF_Mod_MarrowFire"); end);
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play("station_flame", npc, { part = "Spine" }); end);
		pcall(function() SRF.Fx.Play("tier_up", npc, { part = "Spine", color = { 1.0, 0.62, 0.25 } }); end);
	end
	return true;
end

--------------------------------------------------------------------------
-- Hundred Poisons: poison survived is kept in a Toxin Reservoir (0-100). Blows
-- that land carry it into the enemy. From half full the air round the body
-- sickens whoever stands in it, the cultivator's own people included.
--------------------------------------------------------------------------
local Po = P.by.Poison or {};
P.by.Poison = Po;
Po.CHUNK = 6;              -- reservoir spent on one poisoned blow
Po.MIASMA_AT = 50;
Po.MIASMA_RADIUS = 4;      -- cells

-- How much the Toxin Reservoir holds.
function Po.Cap(npc)
	return 100 + P.G(npc, "toxinCap");
end
Po.MIASMA_GAP = 6;         -- game seconds between two breaths of miasma
Po.MOD = "SRF_Mod_ToxinReservoir";
Po.POISON = { "Poisoning1", "Poisoning2", "Poisoning3" };

function Po.OnOpen(npc, rec, o)
	if o.mark ~= "Venom" then return; end
	rec.toxin = math.min(Po.Cap(npc), (rec.toxin or 0) + (8 + 24 * (o.peak or 0)) * (1 + P.G(npc, "drink")));
	setModifier(npc, Po.MOD, rec.toxin >= 10);
end

local function poison(target, level, from)
	pcall(function()
		local bd = target.PropertyMgr.BodyData;
		local part = bd:RandomPart(XW.g_emBodyPartKind.Any);
		if part == nil then return; end
		local d = bd:AddDamage(part, Po.POISON[level], 0.3 + math.random() * 0.5);
		if d ~= nil then d.From = from; end
	end);
end

function Po.OnLanded(npc, rec, target)
	local t = rec.toxin or 0;
	if t < Po.CHUNK then return; end
	local isNpc = false;
	pcall(function() isNpc = target.ThingType == XW.g_emThingType.Npc; end);
	if not isNpc then return; end
	rec.toxin = t - Po.CHUNK;
	-- the blow leaves Rot behind (arts.lua); the first dose, and every third after, is also a poisoning
	local n = Po.AddRot(npc, target, 1 + math.floor(P.Layer(npc, "SRF_SP_Poison_Fangs") / 2));
	if n == 1 or n % 3 == 0 then
		poison(target, SRF.Util.Clamp(SRF.Combat.StageOf(npc), 1, 3), npc:GetName() .. "'s Toxin Reservoir");
	end
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play("venom_touch", npc, { part = "RightHand", target = target }); end);
	end
	setModifier(npc, Po.MOD, rec.toxin >= 10);
end

function Po.Tick(npc, rec, dt)
	local t = rec.toxin or 0;
	-- the Five-Venom Viscera brew their own: the reservoir refills by itself up to half
	local brew = P.Layer(npc, "SRF_SP_Poison_Viscera");
	if brew > 0 and t < 50 then
		t = math.min(50, t + 0.1 * brew * dt);
		rec.toxin = t;
		setModifier(npc, Po.MOD, t >= 10);
	end
	if t < Po.MIASMA_AT then return; end
	local lungs = P.Layer(npc, "SRF_SP_Poison_Lungs");
	rec.miasmaAcc = (rec.miasmaAcc or 0) + dt;
	if rec.miasmaAcc < Po.MIASMA_GAP - 0.5 * lungs then return; end
	rec.miasmaAcc = 0;
	local near = nil;
	pcall(function() near = npc.map.Things:GetNpcByGrid(npc.Key, Po.MIASMA_RADIUS + math.floor(lungs / 2 + P.G(npc, "miasma"))); end);
	if near == nil then
		-- fall back to a plain distance check over the map's active characters
		near = {};
		pcall(function()
			local grid = CS.XiaWorld.GridMgr.Inst;
			SRF.Util.EachList(npc.map.Things:GetActiveNpcs(), function(o)
				if grid:sqrDistance(npc.Key, o.Key) <= Po.MIASMA_RADIUS * Po.MIASMA_RADIUS then near[#near + 1] = o; end
			end);
		end);
	else
		local list = {};
		SRF.Util.EachList(near, function(o) list[#list + 1] = o; end);
		near = list;
	end
	local hit = 0;
	for _, o in ipairs(near) do
		local ok = false;
		pcall(function() ok = o ~= nil and o.ID ~= npc.ID and not o.IsDeath; end);
		if ok then
			-- another walker of this path breathes it like air
			local immune = SRF.Core.tracked[o.ID] ~= nil and SRF.Reforge.PathOf(o) == "Poison";
			local enemy = false;
			pcall(function() enemy = o.Camp ~= npc.Camp; end);
			if not immune and (enemy or math.random() < 0.35) then
				if enemy then
					Po.AddRot(npc, o, 1);
					if math.random() < 0.4 then poison(o, 2, npc:GetName() .. "'s miasma"); end
				else
					poison(o, 1, npc:GetName() .. "'s miasma");
				end
				hit = hit + 1;
			end
		end
	end
	if hit > 0 then
		rec.toxin = math.max(0, t - 2 * hit);
		if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
			pcall(function() SRF.Fx.Play("miasma", npc, {}); end);
		end
	end
end

-- Drink the Venom: poison taken on purpose.
function Po.DrinkVenom(npc)
	local C = SRF.Combat;
	local rec = SRF.Data.Rec(npc, true);
	local stage = C.StageOf(npc);
	local grade = SRF.Util.Clamp(math.floor(2 + stage * 1.5), 3, 8);
	local n = 2 + ((math.random() < 0.5) and 1 or 0);
	local hit, used = {}, {};
	for i = 1, n do
		local part = nil;
		for try = 1, 6 do
			local c = C.PickPart(npc, rec, (math.random() < 0.6) and "Organ" or "Flesh", 0.3);
			if c ~= nil and not used[c.name] then part = c; break; end
		end
		if part ~= nil then
			used[part.name] = true;
			local d = SRF.Breaks.Inflict(npc, part.name, "SRF_Dmg_DrunkVenom", 0.3 + math.random() * 0.55, { src = "self", mark = "Venom", grade = grade });
			if d ~= nil then hit[#hit + 1] = part.name; end
		end
	end
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play("station_venom", npc, {}); end);
	end
	return hit, grade;
end

--------------------------------------------------------------------------
-- Five Furnaces: liver, heart, spleen, lungs and kidneys are each overfed into
-- a furnace. The heat of a furnace is its organ's Reforge tier. In the
-- generating cycle (wood, fire, earth, metal, water) each furnace feeds the
-- next: a furnace at least as hot as its child is in harmony with it, and a
-- child that outgrows its mother by two tiers starts to devour her.
--------------------------------------------------------------------------
local Fu = P.by.Furnace or {};
P.by.Furnace = Fu;
Fu.FOOD = 2.0;                 -- how much faster the body draws on food
Fu.ORDER = { "Liver", "Heart", "Spleen", "Lung", "Kidney" };
Fu.ELEMENT = { Liver = "Wood", Heart = "Fire", Spleen = "Earth", Lung = "Metal", Kidney = "Water" };
Fu.MOD = "SRF_Mod_FiveFurnaces";
Fu.CHECK_GAP = 30;             -- game seconds between two looks at the balance
Fu.STOKE_FOOD = 30;

-- Heat of each furnace, how many are fed by their mother, and who is being devoured.
function Fu.State(rec)
	local s = { heat = {}, harmony = 0, starved = {} };
	for _, organ in ipairs(Fu.ORDER) do
		local part = rec.parts[organ];
		s.heat[organ] = part and part.tier or 0;
	end
	for i, child in ipairs(Fu.ORDER) do
		local mother = Fu.ORDER[((i - 2) % 5) + 1];
		local m, c = s.heat[mother], s.heat[child];
		if m >= 1 and m >= c then s.harmony = s.harmony + 1; end
		if c >= m + 2 then s.starved[#s.starved + 1] = { mother = mother, child = child }; end
	end
	return s;
end

-- Food goes further the better the furnaces feed each other.
function Fu.YIELD(rec)
	return (1 + 0.12 * (rec.harmony or 0)) * (1 + ((SRF.Func ~= nil) and SRF.Func.Get(rec, "foodPath") or 0));
end

function Fu.Sync(npc, rec)
	local s = Fu.State(rec);
	rec.harmony = s.harmony;
	setStacks(npc, Fu.MOD, s.harmony);
	return s;
end

function Fu.Tick(npc, rec, dt)
	rec.furnaceAcc = (rec.furnaceAcc or Fu.CHECK_GAP) + dt;
	if rec.furnaceAcc < Fu.CHECK_GAP then return; end
	rec.furnaceAcc = 0;
	local s = Fu.Sync(npc, rec);
	if #s.starved == 0 then return; end
	if not SRF.Combat.MayBreak(npc, rec) then return; end
	local pair = s.starved[math.random(1, #s.starved)];
	for _, o in pairs(rec.open) do
		if o.part == pair.mother then return; end        -- she is already being devoured
	end
	local info = SRF.Combat.PartInfo(npc, rec, pair.mother);
	if info == nil or info.integrity < 0.35 then return; end
	local grade = SRF.Util.Clamp(s.heat[pair.child] + 1, 2, 9);
	local d = SRF.Breaks.Inflict(npc, pair.mother, "SRF_Dmg_FurnaceBacklash", 0.3 + math.random() * 0.4, { src = "qi", mark = "Furnace", grade = grade });
	if d ~= nil then
		say("%s: the %s furnace has outgrown the %s furnace that feeds it, and devours it.", npc:GetName(), Fu.ELEMENT[pair.child], Fu.ELEMENT[pair.mother]);
		fx("station_furnace", npc, { part = pair.mother });
	end
end

-- Stoke the Furnaces: one of the five organs is overfed until it gives way.
-- The furnace chosen is a Focus one, otherwise the coldest.
function Fu.Stoke(npc)
	local C = SRF.Combat;
	local rec = SRF.Data.Rec(npc, true);
	local s = Fu.State(rec);
	local pick, low = nil, 99;
	for _, organ in ipairs(Fu.ORDER) do
		local info = C.PartInfo(npc, rec, organ);
		if info ~= nil and info.integrity >= 0.4 then
			if info.focus then pick = organ; break; end
			if s.heat[organ] < low then pick, low = organ, s.heat[organ]; end
		end
	end
	if pick == nil then return nil, "organs"; end
	local grade = SRF.Util.Clamp(math.floor(2 + C.StageOf(npc) * 1.5), 3, 8);
	local d = SRF.Breaks.Inflict(npc, pick, "SRF_Dmg_FurnaceOverload", 0.35 + math.random() * 0.45, { src = "self", mark = "Furnace", grade = grade });
	if d == nil then return nil, "failed"; end
	fx("station_furnace", npc, { part = pick });
	say("%s stokes the %s furnace until the %s gives way.", npc:GetName(), Fu.ELEMENT[pick], partTitle(npc, pick));
	return pick, grade;
end

--------------------------------------------------------------------------
-- Mountain-Bearing: a burden (level 0-9) that is never put down. Under it the
-- body is pressed and broken a little all day long, and it is slower. Cast off
-- in a fight, everything held down comes loose for a minute.
--------------------------------------------------------------------------
local Mo = P.by.Mountain or {};
P.by.Mountain = Mo;
Mo.MOD = "SRF_Mod_Burden";
Mo.MOD_OFF = "SRF_Mod_Unburdened";
Mo.GAP = 40;                   -- game seconds between two breaks under a level 1 burden
Mo.PARTS = { "Spine", "Pelvis", "LeftThighbone", "RightThighbone", "LeftTibia", "RightTibia", "LeftScapula", "RightScapula",
	"LeftShoulder", "RightShoulder", "Loin", "Dorsum", "LeftThigh", "RightThigh", "LeftCrus", "RightCrus", "LeftMetatarsus", "RightMetatarsus" };

function Mo.MaxBurden(npc)
	return SRF.Util.Clamp(SRF.Combat.StageOf(npc) * 2 + 1, 3, 9);
end

function Mo.Set(npc, level)
	local rec = SRF.Data.Rec(npc, true);
	level = SRF.Util.Clamp(math.floor(level), 0, Mo.MaxBurden(npc));
	rec.burden = level;
	if level > 0 then rec.burdenWant = level; end
	setStacks(npc, Mo.MOD, level);
	return level;
end

-- One level heavier; from nothing, back to the weight last carried.
function Mo.Shoulder(npc)
	local rec = SRF.Data.Rec(npc, true);
	local b = rec.burden or 0;
	local want = (b > 0) and (b + 1) or math.max(1, rec.burdenWant or 1);
	local now = Mo.Set(npc, want);
	fx("burden", npc, { power = now });
	return now, now > b;
end

function Mo.CastOff(npc)
	local rec = SRF.Data.Rec(npc, true);
	local b = rec.burden or 0;
	if b <= 0 then return 0; end
	rec.burden = 0;
	setStacks(npc, Mo.MOD, 0);
	setStacks(npc, Mo.MOD_OFF, 0);
	setStacks(npc, Mo.MOD_OFF, b);
	fx("cast_off", npc, { power = b + (rec.stored or 0) / 12 });
	-- everything that was held under it goes out with it
	local hit, stored = Mo.Shock(npc, rec, b);
	say("%s casts off the mountain: a burden of %d and %d stored weight, onto %d enem%s.", npc:GetName(), b, math.floor(stored), hit, (hit == 1) and "y" or "ies");
	return b, hit, stored;
end

function Mo.Tick(npc, rec, dt)
	local b = rec.burden or 0;
	if b <= 0 then return; end
	-- carrying it stores a little by itself, up to half; blows taken store the rest
	if (rec.stored or 0) < 50 then rec.stored = math.min(50, (rec.stored or 0) + 0.03 * b * dt); end
	rec.burdenAcc = (rec.burdenAcc or 0) + dt;
	if rec.burdenAcc < Mo.GAP * (1 - 0.04 * (b - 1)) then return; end
	rec.burdenAcc = 0;
	setStacks(npc, Mo.MOD, b);        -- keeps the modifier in step after a load
	if not SRF.Combat.MayBreak(npc, rec) then return; end
	local hurt = {};
	for _, o in pairs(rec.open) do hurt[o.part] = true; end
	local fit, low = {}, 99;
	-- the parts that carry weight; a body that has fewer than four of them (a snake) carries it with every bone and muscle it has
	local names, have = Mo.PARTS, 0;
	for _, name in ipairs(Mo.PARTS) do
		if SRF.Combat.PartInfo(npc, rec, name) ~= nil then have = have + 1; end
	end
	if have < 4 then
		names = {};
		for _, p in ipairs(SRF.Combat.Parts(npc, rec)) do
			if (p.kind == "Bone" or p.kind == "Flesh") and p.name ~= "Skull" then names[#names + 1] = p.name; end
		end
	end
	for _, name in ipairs(names) do
		local info = SRF.Combat.PartInfo(npc, rec, name);
		if info ~= nil and info.integrity >= 0.5 and not hurt[name] and not info.protect then
			if info.focus then fit = { info }; low = -1; break; end
			if info.tier < low then fit = { info }; low = info.tier;
			elseif info.tier == low then fit[#fit + 1] = info; end
		end
	end
	if #fit == 0 then return; end
	local part = fit[math.random(1, #fit)];
	local p = 0.10 + 0.045 * b + math.random() * 0.12;
	SRF.Breaks.Inflict(npc, part.name, "SRF_Dmg_Burden", p, { src = "burden", mark = "Weight", grade = b });
end

--------------------------------------------------------------------------
-- Nirvana Ash: the breakthrough is to die. The cultivator returns from an
-- Ember, older in tiers and younger in years. Embers are few and rekindle
-- slowly; without one, death is death.
--------------------------------------------------------------------------
local Ni = P.by.Nirvana or {};
P.by.Nirvana = Ni;
Ni.EMBER_DAYS = 10;            -- days for a spent Ember to rekindle
Ni.BURN = 1.4;                 -- seconds (real time) the pyre burns before the body is ash
Ni.DELAY = 4.0;                -- seconds in the ash
Ni.MOD = "SRF_Mod_NewbornAsh";

function Ni.MaxEmbers(rec)
	return math.min(4, 1 + (rec.stars or 0));
end

-- Embers held now; spent ones rekindle with time.
function Ni.Embers(rec)
	local day = SRF.Data.Day();
	if rec.embers == nil then rec.embers = 1; rec.emberDay = day; end
	local max = Ni.MaxEmbers(rec);
	if rec.embers >= max then
		rec.emberDay = day;
	else
		rec.emberDay = rec.emberDay or day;
		local days = math.max(4, Ni.EMBER_DAYS - ((SRF.Func ~= nil) and SRF.Func.Get(rec, "emberDays") or 0));
		while rec.embers < max and day - rec.emberDay >= days do
			rec.embers = rec.embers + 1;
			rec.emberDay = rec.emberDay + days;
		end
	end
	return rec.embers;
end

function Ni.Tick(npc, rec, dt)
	Ni.Embers(rec);
	Ni.Sync(npc, rec);
end

-- A number of parts are tempered by Ash, as if each had been destroyed and had healed.
function Ni.AshTemper(npc, rec, count, grade)
	local parts = SRF.Combat.Parts(npc, rec);
	local done = 0;
	while done < count and #parts > 0 do
		local part = table.remove(parts, math.random(1, #parts));
		local o = { part = part.name, kind = part.kind, forge = true, src = "other", mark = "Ash", grade = grade, peak = 1, u = 0 };
		SRF.Reforge.Award(npc, rec, o, 1.0);
		done = done + 1;
	end
	return done;
end

-- The character died in the world. With an Ember they return; true when this path takes charge.
function Ni.OnLingering(npc, rec)
	if rec.returning ~= nil then return true; end
	if Ni.Embers(rec) < 1 then return false; end
	rec.returning = "ember";
	fx("pyre_burn", npc, {});
	-- the body goes up, and takes what stands near with it
	SRF.Util.Try("Nirvana.Flare", function() Ni.Flare(npc); end);
	SRF.Sched.After(Ni.DELAY, function()
		SRF.Util.Try("Nirvana.Return", function() Ni.Return(npc, "death"); end);
	end, "nirvana return");
	return true;
end

-- Enter the Pyre: burn, die, return. With the body ready (or `force`), the
-- return is the Great Shattering. Returns false and the reason when not begun.
function Ni.EnterPyre(npc, force, fixedRoll)
	local rec = SRF.Data.Rec(npc, true);
	if rec.returning ~= nil then return false, "busy"; end
	if Ni.Embers(rec) < 1 then return false, "ember"; end
	local ready = SRF.Shattering.Readiness(npc);
	local shatter = ready ~= nil and (ready.ready or force == true);
	rec.returning = shatter and "shattering" or "pyre";
	fx("pyre_burn", npc, {});
	say("%s enters the pyre.", npc:GetName());
	SRF.Sched.After(Ni.BURN, function()
		SRF.Util.Try("Nirvana.Flare", function() Ni.Flare(npc); end);
		SRF.Util.Try("Nirvana.Burn", function() npc.PropertyMgr.BodyData:Kill("the pyre", false, true); end);
	end, "nirvana burn");
	SRF.Sched.After(Ni.BURN + Ni.DELAY, function()
		SRF.Util.Try("Nirvana.Return", function() Ni.Return(npc, shatter and "shattering" or "pyre", force, fixedRoll); end);
	end, "nirvana return");
	return true, shatter;
end

function Ni.Return(npc, mode, force, fixedRoll)
	local rec = SRF.Data.Rec(npc, true);
	rec.returning = nil;
	local dead = false;
	pcall(function() dead = npc.IsDeath; end);
	if dead then
		pcall(function() npc:Resurrection(); end);
		local back = false;
		pcall(function() back = not npc.IsDeath; end);
		if not back then
			SRF.Util.Log("Nirvana.Return: %s did not come back", tostring(npc:GetName()));
			return false;
		end
		-- the body was rebuilt whole: what was open is gone, and is not rewarded
		rec.open = {};
		for _, part in pairs(rec.parts) do part.lost = nil; end
	end
	rec.deaths = (rec.deaths or 0) + 1;
	local held = Ni.Embers(rec);
	if held >= Ni.MaxEmbers(rec) then rec.emberDay = SRF.Data.Day(); end
	rec.embers = math.max(0, held - 1);
	local stage = SRF.Combat.StageOf(npc);

	local heart = SRF.Data.Part(rec, "Heart");
	heart.marks.Ash = math.min(9, (heart.marks.Ash or 0) + 1);
	pcall(function() SRF.Reforge.SyncMark(npc.PropertyMgr.Practice.BodyPracticeData, "Heart", heart); end);
	local L = rec.ledger;
	L.count = (L.count or 0) + 1;
	L.bySource.other = (L.bySource.other or 0) + 1;
	L.byMark.Ash = (L.byMark.Ash or 0) + 1;
	L.suffering = (L.suffering or 0) + 1000;
	L.seq = (L.seq or 0) + 1;
	L.log[#L.log + 1] = { u = L.seq, d = SRF.Data.Day(), p = "TheWholeBody", n = (mode == "death") and "Died; reborn from an Ember" or "Burned on the pyre", s = "other", m = "Ash", g = 9, v = 1, f = "", r = 0 };
	while #L.log > SRF.Data.LEDGER_LOG_MAX do table.remove(L.log, 1); end

	-- younger: years are added to the life ahead
	local years = 4 + 3 * stage;
	pcall(function() npc.PropertyMgr:ModifierProperty("MaxAge", years, 0, 0, 0); end);
	rec.vit = SRF.Data.VitMax(rec) * 0.5;
	pcall(function() npc.LuaHelper:AddModifier(Ni.MOD); end);
	fx("rebirth", npc, {});

	if mode == "shattering" then
		SRF.Shattering.Perform(npc, force, fixedRoll, true);
	else
		local n = Ni.AshTemper(npc, rec, 4 + 2 * stage, SRF.Util.Clamp(2 + 2 * stage, 3, 9));
		say("%s rises from the ash. %d parts are tempered by it, and %d years are added to their life. Embers left: %d.", npc:GetName(), n, years, rec.embers);
	end
	SRF.Core.Refresh();
	return true;
end

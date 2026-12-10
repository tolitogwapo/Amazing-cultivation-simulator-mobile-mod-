-- Shatter & Reforge: breaking by one's own hand and breaking in battle.
-- Shatter Self, the sacrifice strike and the two breaking stances all end in
-- Breaks.Inflict, so they are scored by the same rules as any other injury.
SRF = SRF or {};
local M = SRF.Combat or {};
SRF.Combat = M;

local XW = CS.XiaWorld;

M.SEVEN = "SRF_Attitude_SevenInjury";
M.GUARD = "SRF_Attitude_TemperingGuard";
M.SEALED = "SRF_Attitude_SealedGuard";
M.SELF_DEF = { Bone = "SRF_Dmg_SelfBone", Flesh = "SRF_Dmg_SelfFlesh", Organ = "SRF_Dmg_SelfOrgan" };
-- Bones a strike can be thrown with, in the order they are tried.
M.STRIKE_BONES = {
	"RightRadiusAndUlna", "LeftRadiusAndUlna", "RightHumerus", "LeftHumerus",
	"RightMetacarpal", "LeftMetacarpal", "RightTibia", "LeftTibia", "RightThighbone", "LeftThighbone",
};
M.VITAL_BONES = { Skull = true, Spine = true, Pelvis = true };
M.LIMB_BONES = { "Humerus", "RadiusAndUlna", "Metacarpal", "Thighbone", "Tibia", "Metatarsus", "Scapula" };
M.RECOIL_GAP = 1.5;        -- game seconds between two Seven-Injury recoils
M.recoilAt = M.recoilAt or {};
M.busy = M.busy or {};     -- characters whose own technique is dealing damage right now

local function clamp(v, lo, hi) return SRF.Util.Clamp(v, lo, hi); end

local function bpOf(npc)
	local b = nil;
	pcall(function() b = npc.PropertyMgr.Practice.BodyPracticeData; end);
	return b;
end

-- Game clock in seconds.
function M.Now()
	local t = 0;
	pcall(function() t = XW.World.Instance.TolSecond; end);
	return t;
end

function M.Stance(npc)
	local s = nil;
	pcall(function() s = bpOf(npc).CurAttitude; end);
	return s;
end

function M.Pain(npc)
	local v = 0;
	pcall(function() v = npc.PropertyMgr.BaseData:GetValue(XW.g_emNpcBasePropertyType.Pain); end);
	return v;
end

-- Stage of the body law, 1-4.
function M.StageOf(npc)
	local lv = 0;
	pcall(function() lv = npc.PropertyMgr.Practice.LogicStage; end);
	return clamp(math.ceil(lv / 3), 1, 4);
end

function M.InFight(npc)
	local f = false;
	pcall(function() f = npc.FightBody ~= nil and npc.FightBody.IsFighting; end);
	return f;
end

function M.Target(npc)
	local t = nil;
	pcall(function() t = npc.FightBody.Target; end);
	return t;
end

-- The player's limits on deliberate breaking, per character.
function M.Safety(rec)
	rec.safety = rec.safety or { pain = 0.8, vit = 0.1, health = 0.3 };
	return rec.safety;
end

-- May this character break itself right now? Returns false and the reason when not.
function M.MayBreak(npc, rec)
	local s = M.Safety(rec);
	if M.Pain(npc) >= s.pain then return false, "pain"; end
	if (rec.vit or 0) < SRF.Data.VitMax(rec) * s.vit then return false, "vitality"; end
	local h = 1;
	pcall(function() h = npc.PropertyMgr.BodyData.HealthValue; end);
	if h <= s.health then return false, "health"; end
	return true;
end

-- { name, kind, integrity, tier } of one part, or nil if it cannot be reforged.
function M.PartInfo(npc, rec, name)
	local info = nil;
	pcall(function()
		local p = npc.PropertyMgr.BodyData:GetPart(name);
		if p == nil then return; end
		local kind = SRF.Data.KindName(p.def.Kind);
		if kind == nil or p.def.CantPractice ~= 0 then return; end
		local t = rec.parts[name];
		info = { name = name, kind = kind, integrity = p.Integrity, tier = t and t.tier or 0, focus = t ~= nil and t.focus == true,
			protect = t ~= nil and t.protect == true };
	end);
	return info;
end

-- How many parts of this body can be reforged at all, lost ones included. A human has 65. A Yaoguai keeps the
-- body of its kind (a snake has 23, a boar 54, the others 61 to 64).
M.HUMAN_PARTS = 65;
function M.BodySize(npc)
	local seen, n = {}, 0;
	pcall(function()
		local bd = npc.PropertyMgr.BodyData;
		local function take(p)
			local name = tostring(p.def.Name);
			if not seen[name] and SRF.Data.KindName(p.def.Kind) ~= nil and p.def.CantPractice == 0 then
				seen[name] = true;
				n = n + 1;
			end
		end
		SRF.Util.EachDict(bd.m_mapName2Part, function(name, p) take(p); end);
		SRF.Util.EachList(bd.RemovedParts, take);
	end);
	return n;
end

-- A number of parts asked of a human body, as it is asked of this one: the same share of a smaller body.
-- (36 of 65 is 13 of a snake's 23.) Without this a small body could never pass a gate.
function M.Share(npc, parts)
	local n = M.BodySize(npc);
	if n <= 0 or n >= M.HUMAN_PARTS then return parts; end
	return math.max(1, math.floor(parts * n / M.HUMAN_PARTS + 0.5));
end

-- Every part of the body that can be reforged and is still attached.
function M.Parts(npc, rec)
	local out = {};
	pcall(function()
		SRF.Util.EachDict(npc.PropertyMgr.BodyData.m_mapName2Part, function(name, p)
			local kind = SRF.Data.KindName(p.def.Kind);
			if kind ~= nil and p.def.CantPractice == 0 and p.Integrity > 0 then
				local n = tostring(name);
				local t = rec.parts[n];
				out[#out + 1] = { name = n, kind = kind, integrity = p.Integrity, tier = t and t.tier or 0, focus = t ~= nil and t.focus == true,
					protect = t ~= nil and t.protect == true };
			end
		end);
	end);
	return out;
end

local function pick(list)
	if #list == 0 then return nil; end
	return list[math.random(1, #list)];
end

-- Where a deliberate break should land: a Focus part if one is fit for it,
-- otherwise one of the least reforged parts. `kind` narrows it to one kind.
function M.PickPart(npc, rec, kind, minIntegrity, exclude)
	minIntegrity = minIntegrity or 0.3;
	local focus, rest = {}, {};
	local low = 99;
	for _, p in ipairs(M.Parts(npc, rec)) do
		if (kind == nil or p.kind == kind) and p.integrity >= minIntegrity and p.name ~= exclude then
			if p.focus then focus[#focus + 1] = p; end
			rest[#rest + 1] = p;
			if p.tier < low then low = p.tier; end
		end
	end
	if #focus > 0 then return pick(focus); end
	local lowest = {};
	for _, p in ipairs(rest) do
		if p.tier == low then lowest[#lowest + 1] = p; end
	end
	return pick(lowest);
end

-- The names of the attack secret bodies in use.
local function attackBodies(npc)
	local out = {};
	pcall(function()
		local bp = bpOf(npc);
		if bp.EquptSuperParts == nil then return; end
		local found, list = bp.EquptSuperParts:TryGetValue(XW.g_emSuperPartEquptKind.Attack);
		if not found or list == nil then return; end
		SRF.Util.EachList(list, function(name)
			if name ~= nil and name ~= "" and string.sub(name, 1, 3) ~= "_L_" then
				local sp = bp:GetSuperPartData(name);
				if sp ~= nil and sp.IsRuning then out[#out + 1] = sp; end
			end
		end);
	end);
	return out;
end

-- Power of the strongest attack secret body in use; a bare-handed floor otherwise.
function M.AtkPower(npc)
	local best = 0;
	for _, sp in ipairs(attackBodies(npc)) do
		pcall(function()
			local v = sp:GetValue(XW.g_emBodyPractice_Property.AtkPower, npc);
			if v > best then best = v; end
		end);
	end
	if best <= 0 then best = 30 * M.StageOf(npc); end
	return best;
end

-- The limb that just struck: a part of one of the attack secret bodies in use.
function M.StrikingPart(npc, rec)
	local sps = attackBodies(npc);
	local name = nil;
	if #sps > 0 then
		pcall(function() name = sps[math.random(1, #sps)]:RandomPart(npc); end);
	end
	if name ~= nil then
		local info = M.PartInfo(npc, rec, name);
		if info ~= nil and info.integrity > 0.2 then return info; end
	end
	return M.StrikeBone(npc, rec, 0.2);
end

-- The arm or leg bone to throw a sacrifice strike with: a Focus bone first,
-- then the least reforged one that is still whole enough.
function M.StrikeBone(npc, rec, minIntegrity)
	minIntegrity = minIntegrity or 0.5;
	local best = nil;
	for _, name in ipairs(M.STRIKE_BONES) do
		local p = M.PartInfo(npc, rec, name);
		if p ~= nil and p.integrity >= minIntegrity then
			if p.focus then return p; end
			if best == nil or p.tier < best.tier then best = p; end
		end
	end
	if best ~= nil then return best; end
	-- a body without arms or legs (a snake) strikes with whatever bone it has that it can live without: fangs, tail, ribs
	for _, p in ipairs(M.Parts(npc, rec)) do
		if p.kind == "Bone" and not M.VITAL_BONES[p.name] and p.integrity >= minIntegrity then
			if p.focus then return p; end
			if best == nil or p.tier < best.tier then best = p; end
		end
	end
	return best;
end

-- What Shatter Self breaks when nothing was chosen: a Focus part if there is
-- one fit for it, otherwise the least reforged limb bone. Never something
-- vital by accident.
function M.DefaultBreak(npc, rec)
	local focus = {};
	for _, p in ipairs(M.Parts(npc, rec)) do
		if p.focus and p.integrity >= 0.5 then focus[#focus + 1] = p; end
	end
	if #focus > 0 then return focus[math.random(1, #focus)]; end
	local best, low = {}, 99;
	for _, side in ipairs({ "Left", "Right" }) do
		for _, bone in ipairs(M.LIMB_BONES) do
			local p = M.PartInfo(npc, rec, side .. bone);
			if p ~= nil and p.integrity >= 0.5 then
				if p.tier < low then best, low = {}, p.tier; end
				if p.tier == low then best[#best + 1] = p; end
			end
		end
	end
	if #best == 0 then
		-- a body without limbs (a snake): the least reforged bone it can live without, and failing that its flesh
		for _, kind in ipairs({ "Bone", "Flesh" }) do
			for _, p in ipairs(M.Parts(npc, rec)) do
				if p.kind == kind and not M.VITAL_BONES[p.name] and p.integrity >= 0.5 then
					if p.tier < low then best, low = {}, p.tier; end
					if p.tier == low then best[#best + 1] = p; end
				end
			end
			if #best > 0 then break; end
		end
	end
	if #best == 0 then return nil; end
	return best[math.random(1, #best)];
end

-- How harsh a blow a cultivator can deal to itself: a step below its own stage.
function M.SelfGrade(npc)
	return clamp(M.StageOf(npc) * 2 - 1, 1, 7);
end

local function say(npc, fmt, ...)
	local text = string.format(fmt, ...);
	pcall(function() world:AddMsg(npc:GetName() .. ": " .. text); end);
end

local function partTitle(npc, name)
	local disp = name;
	pcall(function() disp = npc.PropertyMgr.BodyData:GetPart(name).def.DisplayName; end);
	return tostring(disp);
end

--------------------------------------------------------------------------
-- Deliberate breaking
--------------------------------------------------------------------------

-- Breaks one part by the cultivator's own hand. Returns the part broken, or
-- nil and the reason.
function M.ShatterSelf(npc, partName, force)
	local rec = SRF.Data.Rec(npc, true);
	if not force then
		local ok, why = M.MayBreak(npc, rec);
		if not ok then return nil, why; end
	end
	local part = nil;
	if partName ~= nil then
		part = M.PartInfo(npc, rec, partName);
	else
		part = M.DefaultBreak(npc, rec);
	end
	if part == nil then return nil, "no part"; end
	if part.integrity < 0.3 then return nil, "already broken"; end
	local p = 0.55 + math.random() * 0.4;
	local d = SRF.Breaks.Inflict(npc, part.name, M.SELF_DEF[part.kind], p, { src = "self", mark = "Blade", grade = M.SelfGrade(npc) });
	if d == nil then return nil, "failed"; end
	return part;
end

-- What Shatter Self would do to a part, without doing it.
-- Returns { ok, why, part, grade, damage, vit, seconds, est, mark }.
function M.PlanShatter(npc, partName)
	local rec = SRF.Data.Rec(npc, true);
	local plan = { ok = true };
	local ok, why = M.MayBreak(npc, rec);
	if not ok then plan.ok = false; plan.why = why; end
	local part = nil;
	if partName ~= nil then part = M.PartInfo(npc, rec, partName); else part = M.DefaultBreak(npc, rec); end
	if part == nil then plan.ok = false; plan.why = plan.why or "no part"; return plan; end
	if part.integrity < 0.3 then plan.ok = false; plan.why = plan.why or "already broken"; end
	plan.part = part;
	plan.grade = M.SelfGrade(npc);
	plan.est = SRF.Reforge.Estimate(npc, rec, { part = part.name, kind = part.kind, src = "self", mark = "Blade", grade = plan.grade }, 1.0);
	-- the blow lands between 55% and 95% of the injury's range; the middle is shown
	local vmin, vmax = 0.3, 0.95;
	pcall(function()
		local def = XW.NpcMgr.Instance:GetDamageDef(M.SELF_DEF[part.kind]);
		vmin, vmax = def.ValueMin, def.ValueMax;
	end);
	local p = 0.75;
	plan.damage = vmin + (vmax - vmin) * p;
	local pace, costK = SRF.Regen.Pace(npc, rec, part.kind);
	plan.vit = plan.damage * (SRF.Data.HEAL_COST[part.kind] or 10) * costK;
	plan.seconds = p / pace;
	local data = rec.parts[part.name];
	plan.mark = (data ~= nil and data.marks ~= nil and data.marks.Blade) or 0;
	return plan;
end

-- What Harvest would do to a part, without doing it.
-- Returns { ok, why, part, grade, item, vit, seconds, est }.
function M.PlanHarvest(npc, partName)
	local rec = SRF.Data.Rec(npc, true);
	local plan = { ok = true };
	local part = M.PartInfo(npc, rec, partName);
	plan.part = part;
	local why = M.HarvestBlock(npc, rec, partName);
	if why ~= nil then plan.ok = false; plan.why = why; end
	if part == nil then return plan; end
	local grade = (part.tier >= 6) and 3 or ((part.tier >= 3) and 2 or 1);
	if part.kind == "Bone" and SRF.Reforge.PathOf(npc) == "Bone" then grade = math.min(3, grade + SRF.Paths.by.Bone.HARVEST_BONUS); end
	plan.grade = grade;
	pcall(function() plan.item = tostring(ThingMgr:GetDef(XW.g_emThingType.Item, string.format("SRF_Item_%s_%d", part.kind, grade)).ThingName); end);
	local data = rec.parts[partName];
	local mark = (data ~= nil and SRF.Data.DominantMark(data)) or "Blade";
	plan.est = SRF.Reforge.Estimate(npc, rec, { part = partName, kind = part.kind, src = "self", mark = mark, grade = math.min(9, M.SelfGrade(npc) + 1) }, 1.5);
	local _, costK = SRF.Regen.Pace(npc, rec, part.kind);
	plan.vit = SRF.Data.REGROW_COST[part.kind] or 100;
	local rung = math.max(SRF.Data.Rung(rec), (part.kind == "Organ") and 4 or 3);
	plan.seconds = 6 / SRF.Data.RUNG_RATE[rung];
	return plan;
end

-- One blow far heavier than a secret body can give, paid for with the limb
-- that delivers it.
-- `limbName` picks the bone to sacrifice; otherwise the Focus or least reforged one.
function M.BoneBurst(npc, target, mult, limbName)
	if target == nil then return false, "no target"; end
	local rec = SRF.Data.Rec(npc, true);
	local limb = nil;
	if limbName ~= nil then
		limb = M.PartInfo(npc, rec, limbName);
		if limb ~= nil and limb.integrity < 0.5 then return false, "limb broken"; end
	else
		limb = M.StrikeBone(npc, rec, 0.5);
	end
	if limb == nil then return false, "no limb"; end
	local grade = SRF.Breaks.GradeOf(npc, "combat", target);
	local power = M.AtkPower(npc) * (mult or 4);
	local title = npc:GetName() .. "'s Bone-Burst Strike";
	local hit = false;
	M.busy[npc.ID] = true;
	local ok, err = pcall(function()
		hit = target:ReduceDamage(power, npc, XW.g_emElementKind.None, XW.g_emDamageSource.NormalAttack, target.Pos, 1, title);
		if hit and target.ThingType == XW.g_emThingType.Npc then
			local pack = XW.Fight.FightMgr.Instance:GetDamagesPack("BodyAttackNormal");
			target.LuaHelper:AddDamgeFromCache(pack, 2, 1, title);
		end
	end);
	M.busy[npc.ID] = nil;
	if not ok then SRF.Util.Log("BoneBurst error: %s", tostring(err)); end

	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play("sacrifice_strike", npc, { part = limb.name, target = target }); end);
	end
	SRF.Breaks.Inflict(npc, limb.name, "SRF_Dmg_BoneBurst", 0.6 + math.random() * 0.4, { src = "sacrifice", mark = "Blade", grade = grade });
	say(npc, "Bone-Burst Strike through the %s.", partTitle(npc, limb.name));
	return true, limb, power, hit;
end

-- Why a part cannot be harvested right now (nil when it can).
function M.HarvestBlock(npc, rec, name)
	local part = M.PartInfo(npc, rec, name);
	if part == nil then return "It cannot be taken."; end
	local deadly, removed = false, false;
	pcall(function()
		local p = npc.PropertyMgr.BodyData:GetPart(name);
		deadly = p.def.Deadly > 0;
		removed = npc.PropertyMgr.BodyData.RemovedParts:Contains(p);
	end);
	if removed then return "It is already gone."; end
	if deadly then return "Taking that would be death, not harvest."; end
	if part.integrity < 0.9 then return "Only a whole part is worth taking."; end
	local need = (part.kind == "Organ") and 4 or 3;
	if SRF.Data.Rung(rec) < need then
		return string.format("It would never grow back: regrowing %s needs regeneration rung %d.", (part.kind == "Organ") and "an organ" or "a limb", need);
	end
	return nil;
end

-- Takes a part out of the cultivator's own body. It becomes an item whose grade
-- follows the part's tier; the part is lost and grows back.
function M.Harvest(npc, name)
	local rec = SRF.Data.Rec(npc, true);
	local why = M.HarvestBlock(npc, rec, name);
	if why ~= nil then return nil, why; end
	local part = M.PartInfo(npc, rec, name);
	local data = SRF.Data.Part(rec, name);
	local mark = SRF.Data.DominantMark(data) or "Blade";
	local grade = (part.tier >= 6) and 3 or ((part.tier >= 3) and 2 or 1);
	if part.kind == "Bone" and SRF.Reforge.PathOf(npc) == "Bone" then
		grade = math.min(3, grade + SRF.Paths.by.Bone.HARVEST_BONUS);
	end
	local bd = npc.PropertyMgr.BodyData;
	SRF.Breaks.ctx = { src = "self", mark = mark, grade = math.min(9, M.SelfGrade(npc) + 1) };
	local ok, err = pcall(function() bd:CutPart(name, false, nil); end);
	SRF.Breaks.ctx = nil;
	if not ok then SRF.Util.Log("Harvest error: %s", tostring(err)); return nil, "It could not be taken."; end
	data.wild = nil;   -- a mutation leaves with the part
	local item = nil;
	pcall(function()
		item = ThingMgr:AddItemThing(0, string.format("SRF_Item_%s_%d", part.kind, grade), nil);
		if item ~= nil then Map:DropItem(item, npc.Key, true, true, false, true); end
	end);
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play("bone_break", npc, { part = name }); end);
	end
	say(npc, "takes the %s out of their own body.", partTitle(npc, name));
	return item or true, grade;
end

--------------------------------------------------------------------------
-- Stances
--------------------------------------------------------------------------

-- One of this character's blows landed on `target`.
function M.OnLanded(npc, target)
	if M.busy[npc.ID] then return; end
	local rec = SRF.Data.Rec(npc, true);
	if SRF.Paths ~= nil and SRF.Paths.OnLanded ~= nil then
		SRF.Util.Try("Paths.OnLanded", function() SRF.Paths.OnLanded(npc, rec, target); end);
	end
	if M.Stance(npc) ~= M.SEVEN then return; end
	local now = M.Now();
	if now - (M.recoilAt[npc.ID] or -99) < M.RECOIL_GAP then return; end
	if not M.MayBreak(npc, rec) then return; end
	local part = M.StrikingPart(npc, rec);
	if part == nil then return; end
	M.recoilAt[npc.ID] = now;
	local grade = SRF.Breaks.GradeOf(npc, "combat", target);
	SRF.Breaks.Inflict(npc, part.name, "SRF_Dmg_Recoil", 0.25 + math.random() * 0.45, { src = "sacrifice", mark = "Blade", grade = grade });
end

-- Tempering Guard and Sealed Guard: should this fresh combat injury be moved, and where to?
function M.GuardTarget(npc, rec, o)
	local stance = M.Stance(npc);
	if o.kind == nil then return nil; end
	local here = rec.parts[o.part];
	if stance == M.SEALED then
		if here == nil or not here.protect then return nil; end
		-- the toughest unprotected part of the same kind takes it instead
		local best = nil;
		for _, p in ipairs(M.Parts(npc, rec)) do
			if p.kind == o.kind and p.name ~= o.part and not p.protect and p.integrity >= 0.4 then
				if best == nil or p.tier > best.tier or (p.tier == best.tier and p.integrity > best.integrity) then best = p; end
			end
		end
		return best;
	end
	if stance ~= M.GUARD then return nil; end
	if here ~= nil and here.focus then return nil; end   -- it already landed where it was wanted
	local t = M.PickPart(npc, rec, o.kind, 0.25, o.part);
	if t == nil then return nil; end
	-- without a Focus part, only move the blow if that actually lowers the tier it lands on
	if not t.focus and t.tier >= ((here and here.tier) or 0) then return nil; end
	return t;
end

-- Moves a tracked injury to another part of the same kind, keeping its record.
function M.Steer(npc, rec, key, target)
	local B = SRF.Breaks;
	local o = rec.open[key];
	if o == nil then return false; end
	local bd = npc.PropertyMgr.BodyData;
	local d = bd:GetDamage(tonumber(key));
	if d == nil or not d.IsVaild then return false; end
	local p = d:GetProgress();
	local nd = nil;
	B.scanning[npc.ID] = true;   -- hold the tracker still while the injury moves
	local ok, err = pcall(function()
		bd:RemoveDamage(d);
		nd = bd:AddDamage(target.name, o.def, p, false, true, 0, 0);
	end);
	B.scanning[npc.ID] = nil;
	if not ok then SRF.Util.Log("Steer error: %s", tostring(err)); end
	rec.open[key] = nil;
	if nd == nil then return false; end
	local L = rec.ledger;
	L.byPart[o.part] = math.max(0, (L.byPart[o.part] or 1) - 1);
	L.byPart[target.name] = (L.byPart[target.name] or 0) + 1;
	for i = #L.log, 1, -1 do
		if L.log[i].u == o.u then L.log[i].p = target.name; break; end
	end
	o.part = target.name;
	o.kind = target.kind;
	o.forge = true;
	o.steered = true;
	local v = nd:GetValue();
	if v > o.peak then o.peak = v; end
	rec.open[tostring(nd.ID)] = o;
	pcall(function() nd.From = "Tempering Guard"; end);
	return true;
end

-- Called by the tracker for every fresh injury taken in a fight.
function M.OnCombatInjury(npc, rec, key, o)
	local t = M.GuardTarget(npc, rec, o);
	if t == nil then return; end
	-- not from inside the game's own injury code: do it on the next frame
	SRF.Sched.After(0, function()
		SRF.Util.Try("Combat.Steer", function() M.Steer(npc, rec, key, t); end);
	end, "steer");
end

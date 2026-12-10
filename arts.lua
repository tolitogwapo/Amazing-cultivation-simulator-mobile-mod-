-- Shatter & Reforge: what sets the seven paths apart in a fight.
-- Every path is tough and every path regenerates. This file decides how much
-- of each, and gives each path its own way of doing harm:
--   Thunder   stores lightning and lets it all go in one bolt       (explosive)
--   Asura     grows stronger and mends faster the longer it bleeds  (constant, rising)
--   Bone      wears plates that punish whoever breaks them          (armour, retaliation)
--   Poison    rots whatever touches it, a little every moment       (constant, over time)
--   Furnace   out-heals everything and mends its own people         (regeneration, support)
--   Mountain  cannot be moved, and keeps what it was struck with    (toughness, one release)
--   Nirvana   is fragile, burns itself to burn others, and returns  (explosive, area)
-- The signature secret bodies do not only carry numbers: every layer of each
-- one feeds its path's mechanic (P.Layer).
SRF = SRF or {};
local P = SRF.Paths or {};
SRF.Paths = P;
P.by = P.by or {};

local XW = CS.XiaWorld;

local function way(name)
	P.by[name] = P.by[name] or {};
	return P.by[name];
end
local T, As, Bn, Po, Fu, Mo, Ni = way("Thunder"), way("Asura"), way("Bone"), way("Poison"), way("Furnace"), way("Mountain"), way("Nirvana");

-- Shown on the Path Selection cards and the chart: 1-5 for each.
P.ROLE = {
	Thunder = { tank = 2, regen = 2, dmg = 5, style = "explosive", line = "Stores lightning, then lets it all go in one bolt." },
	Asura = { tank = 2, regen = 4, dmg = 4, style = "constant, rising", line = "Hits harder and mends faster the longer it bleeds." },
	Bone = { tank = 4, regen = 2, dmg = 3, style = "retaliation", line = "Bone plates take the blow and splinter into whoever dealt it." },
	Poison = { tank = 3, regen = 3, dmg = 4, style = "constant, over time", line = "Whatever it touches, or is touched by, rots." },
	Furnace = { tank = 3, regen = 5, dmg = 2, style = "steady", line = "Out-heals everything, and mends its own people." },
	Mountain = { tank = 5, regen = 3, dmg = 3, style = "one release", line = "Cannot be moved. Every blow it takes is kept for the day the mountain comes off." },
	Nirvana = { tank = 1, regen = 4, dmg = 5, style = "explosive, area", line = "Fragile. Burns itself to burn everything near, and comes back from death." },
};

-- regen: healing speed; vit: size of the Vitality pool; cost: Vitality paid per
-- wound; kind: healing speed by kind of part.
P.PROFILE = {
	Thunder = { regen = 1.0, vit = 1.0, cost = 1.0 },
	Asura = { regen = 1.0, vit = 1.0, cost = 1.0 },
	Bone = { regen = 1.0, vit = 1.0, cost = 1.0, kind = { Bone = 1.6, Flesh = 0.8, Organ = 0.8 } },
	Poison = { regen = 1.1, vit = 1.1, cost = 1.0 },
	Furnace = { regen = 1.0, vit = 1.5, cost = 0.75 },
	Mountain = { regen = 1.0, vit = 1.25, cost = 1.0 },
	Nirvana = { regen = 0.7, vit = 0.8, cost = 1.0 },
};

local function clamp(v, lo, hi) return SRF.Util.Clamp(v, lo, hi); end

local function fx(name, anchor, extra)
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play(name, anchor, extra or {}); end);
	end
end

local function say(fmt, ...)
	local text = string.format(fmt, ...);
	pcall(function() world:AddMsg(text); end);
	P.said = P.said or {};
	P.said[#P.said + 1] = text;
	if #P.said > 60 then table.remove(P.said, 1); end
end

local function stack(npc, name)
	local n = 0;
	pcall(function() n = npc.LuaHelper:GetModifierStack(name); end);
	return n;
end

local function isNpc(t)
	local yes = false;
	pcall(function() yes = t ~= nil and t.ThingType == XW.g_emThingType.Npc; end);
	return yes;
end

local function alive(t)
	local yes = false;
	pcall(function() yes = t ~= nil and not t:Equals(nil) and not t.IsDeath; end);
	return yes;
end

local function stageOf(npc) return SRF.Combat.StageOf(npc); end
local function power(npc) return SRF.Combat.AtkPower(npc); end

--------------------------------------------------------------------------
-- Shared pieces
--------------------------------------------------------------------------

-- The layer (0-5) a character has reached in one secret body.
function P.Layer(npc, name)
	local lv = 0;
	pcall(function()
		local sp = SRF.Bodies.Data(npc, name);
		if sp ~= nil and sp.Level ~= nil then lv = sp.Level; end
	end);
	return lv;
end

-- A gift the body gives this character (core/func.lua): a stat or a path gift, 0 when there is none.
function P.G(npc, key)
	if SRF.Func == nil then return 0; end
	return SRF.Func.Get(SRF.Data.Rec(npc, false), key);
end

-- Health of the body, 0 (dead) to 1 (whole).
function P.Health(npc)
	local h = 1;
	pcall(function() h = npc.PropertyMgr.BodyData.HealthValue; end);
	return clamp(h, 0, 1);
end

local function campList(npc, pos, r, foes)
	local out = {};
	pcall(function()
		local FC = XW.Fight.g_emFightCamp;
		local mine = npc.Camp;
		local ours = (mine == FC.Player or mine == FC.Friend);
		local camp = nil;
		if foes then camp = ours and FC.Enemy or FC.Player; else camp = ours and FC.Player or FC.Enemy; end
		local list = XW.Fight.FightMgr.Instance:GetFightBodyByRadius(camp, pos, r);
		-- a challenger's techniques pass over the sect's mortals, as their fists do
		local spare = foes and SRF.Foes ~= nil and SRF.Foes.Is(npc);
		SRF.Util.EachList(list, function(fb)
			local t = fb.BindThing;
			if t ~= nil and (foes or fb.Npc ~= nil) and not (spare and fb.Npc ~= nil and not fb.Npc.IsDisciple) then out[#out + 1] = t; end
		end);
	end);
	return out;
end

-- Everything hostile to `npc` within `r` of a point (world units; a cell is one).
function P.Foes(npc, pos, r) return campList(npc, pos, r, true); end
-- Characters on `npc`'s own side within `r` of a point, `npc` included.
function P.Allies(npc, pos, r) return campList(npc, pos, r, false); end

-- An injury on a random part of another character.
function P.Wound(target, defName, p, from)
	pcall(function()
		local bd = target.PropertyMgr.BodyData;
		local part = bd:RandomPart(XW.g_emBodyPartKind.Any);
		if part == nil then return; end
		local d = bd:AddDamage(part, defName, p);
		if d ~= nil and from ~= nil then d.From = from; end
	end);
end

-- Damage dealt by a technique or a path's own mechanic, the way a secret body
-- deals it. o = { element, title, pen, wound, wounds or mult }.
-- The game uses a blow's power only against a Qi shield or a body cultivator's
-- guard; what anyone else suffers is the injuries that follow. So a technique
-- says how many attack powers it is worth (`mult`), and that many injuries
-- follow a blow that gets through (a fraction is a chance of one more).
function P.Hit(npc, target, v, o)
	o = o or {};
	local C = SRF.Combat;
	local hit = false;
	C.busy[npc.ID] = true;
	local ok, err = pcall(function()
		hit = target:ReduceDamage(v, npc, o.element or XW.g_emElementKind.None, XW.g_emDamageSource.SkillAttack, target.Pos, o.pen or 0.5, o.title);
	end);
	C.busy[npc.ID] = nil;
	if not ok then SRF.Util.Log("Paths.Hit error: %s", tostring(err)); return false; end
	-- a body cultivator's own guard has already turned the power into injuries
	if hit and isNpc(target) and alive(target) and not SRF.Util.IsBodyCultivator(target) then
		local n = o.wounds;
		if n == nil and o.mult ~= nil then
			-- in a challenger's hands a technique carries a little over half its weight
			local theirs = SRF.Foes ~= nil and SRF.Foes.Is(npc);
			local m = theirs and o.mult * 0.6 or o.mult;
			n = math.floor(m);
			if math.random() < m - n then n = n + 1; end
			n = math.min(n, theirs and 3 or 5);
		end
		for i = 1, (n or 0) do P.Wound(target, o.wound or "Bruise2", 0.2 + math.random() * 0.4, o.title); end
	end
	return hit;
end

-- Damage that answers a blow (splinters, rot, scorching). Done on the next
-- frame, outside the game's own damage code, and it never answers itself.
local function answer(tag, fn)
	SRF.Sched.After(0, function()
		P.reacting = true;
		SRF.Util.Try(tag, fn);
		P.reacting = false;
	end, tag);
end

-- Closes every wound of a character by `share` of its course, free of charge.
-- `only(o)` narrows it to some of the tracked wounds. Returns how many it touched.
function P.Mend(who, share, only)
	local n = 0;
	pcall(function()
		local bd = who.PropertyMgr.BodyData;
		local scar = XW.g_emDamageLable.OldScar;
		local rec = SRF.Core.tracked[who.ID] ~= nil and SRF.Data.Rec(who, true) or nil;
		local list = {};
		SRF.Util.EachDict(bd.m_DamageID, function(id, d)
			if d.IsVaild and d.def.Lable ~= scar then list[#list + 1] = d; end
		end);
		for _, d in ipairs(list) do
			local o = rec and rec.open[tostring(d.ID)] or nil;
			local held = false;
			if o ~= nil then
				local part = rec.parts[o.part];
				held = (part ~= nil and part.sealed == true) or o.def == "SRF_Dmg_FleshRiot";
			end
			if not held and (only == nil or (o ~= nil and only(o))) then
				local p = d:GetProgress();
				local np = math.max(0.004, p - share);
				if np < p then bd:UpdateDamageP(d, np); n = n + 1; end
			end
		end
	end);
	return n;
end

function P.RegenMult(npc, rec, path)
	local pr = P.PROFILE[path];
	if pr == nil then return 1; end
	local m = pr.regen or 1;
	local w = P.by[path];
	if w ~= nil and w.Regen ~= nil then m = m * w.Regen(npc, rec); end
	return m;
end

function P.KindMult(path, kind)
	local pr = P.PROFILE[path];
	if pr == nil or pr.kind == nil then return 1; end
	return pr.kind[kind or "Flesh"] or 1;
end

function P.CostMult(npc, rec, path)
	local pr = P.PROFILE[path];
	if pr == nil then return 1; end
	local m = pr.cost or 1;
	local w = P.by[path];
	if w ~= nil and w.Cost ~= nil then m = m * w.Cost(npc, rec); end
	return m;
end

-- Keeps what a path wears in step with the character: the stage modifier and
-- the counted ones. Called on every refresh.
function P.SyncRole(npc, rec)
	local path = SRF.Reforge.PathOf(npc);
	rec.path = path;
	if path == nil then return; end
	P.SetStacks(npc, "SRF_Mod_Path_" .. path, stageOf(npc));
	local w = P.by[path];
	if w ~= nil and w.Sync ~= nil and path ~= "Furnace" then w.Sync(npc, rec); end
end

-- A blow reached, or was stopped by, a tracked character.
function P.OnStruck(npc, rec, from, landed)
	if P.reacting then return; end
	local path = SRF.Reforge.PathOf(npc);
	local w = path and P.by[path] or nil;
	if w ~= nil and w.OnStruck ~= nil then return w.OnStruck(npc, rec, from, landed); end
end

--------------------------------------------------------------------------
-- Thunder-Tempered: explosive. Thunder Marrow is charged by lightning, by
-- blows landed and by blows taken, and is kept until it is released whole.
--------------------------------------------------------------------------
T.GAIN_LAND = 2;
T.GAIN_TAKE = 3;
T.REPLY_MIN = 30;
T.REPLY_K = 0.06;          -- power of Heaven's Reply per point of marrow, in attack powers
T.RIDE_COST = 20;
T.RIDE_MOD = "SRF_Mod_RideLightning";

function T.Cap(npc)
	return 100 + 10 * P.Layer(npc, "SRF_SP_Thunder_Skull") + P.G(npc, "marrowCap");
end

function T.Charge(npc, rec, v)
	if stack(npc, T.RIDE_MOD) > 0 then v = v * 2; end
	rec.marrow = math.min(T.Cap(npc), (rec.marrow or 0) + v);
	P.SetStacks(npc, T.MOD, (rec.marrow >= 20) and 1 or 0);
end

function T.OnStruck(npc, rec, from, landed)
	T.Charge(npc, rec, T.GAIN_TAKE + P.Layer(npc, "SRF_SP_Thunder_Spine"));
end

-- Heaven's Reply: all the marrow holds, through one enemy and on into the next.
function T.Reply(npc, target, auto)
	local rec = SRF.Data.Rec(npc, true);
	local m = rec.marrow or 0;
	if m < T.REPLY_MIN then return false, "marrow"; end
	if not alive(target) then return false, "no target"; end
	local k = T.REPLY_K * (1 + P.G(npc, "reply"));
	local v = power(npc) * k * m;
	local title = npc:GetName() .. "'s Heaven's Reply";
	local Jin = XW.g_emElementKind.Jin;
	local at = target.ViewPos;
	fx("heavens_reply", npc, { part = "RightHand", target = target, power = m / 100 });
	local mult = k * m;
	P.Hit(npc, target, v, { element = Jin, title = title, pen = 0.6, mult = mult, wound = "BodyPractice_Jin_ThunderDamage" });
	local jumps = 1 + math.floor(P.Layer(npc, "SRF_SP_Thunder_Legs") / 2);
	local n = 0;
	for _, o in ipairs(P.Foes(npc, at, 5)) do
		if n >= jumps then break; end
		if o.ID ~= target.ID and alive(o) then
			n = n + 1;
			fx("chain_bolt", npc, { from = target, target = o, delay = 0.12 * n });
			P.Hit(npc, o, v * 0.5, { element = Jin, title = title, pen = 0.6, mult = mult * 0.5, wound = "BodyPractice_Jin_ThunderDamage" });
		end
	end
	rec.marrow = m * 0.08 * P.Layer(npc, "SRF_SP_Thunder_NineBolt");
	P.SetStacks(npc, T.MOD, (rec.marrow >= 20) and 1 or 0);
	say("%s: Heaven's Reply. %d Thunder Marrow in one bolt%s.", npc:GetName(), math.floor(m), (n > 0) and string.format(", and on into %d more", n) or "");
	return true, v, n;
end

-- Ride the Lightning: a little marrow spent on speed.
function T.Ride(npc)
	local rec = SRF.Data.Rec(npc, true);
	if (rec.marrow or 0) < T.RIDE_COST then return false, "marrow"; end
	rec.marrow = rec.marrow - T.RIDE_COST;
	P.SetStacks(npc, T.RIDE_MOD, 0);
	pcall(function() npc.LuaHelper:AddModifier(T.RIDE_MOD); end);
	fx("ride_lightning", npc, {});
	return true;
end

--------------------------------------------------------------------------
-- Asura Battle: constant and rising. Battle Fervor (0-10) is earned by
-- wounds taken and blows landed; it makes the body strike harder and, in a
-- fight, mend faster. It cools in peace.
--------------------------------------------------------------------------
As.MOD = "SRF_Mod_Fervor";
As.MAX = 10;
As.DECAY = 12;             -- game seconds out of a fight for one stack to cool
As.HITS = 3;               -- blows landed for one stack
As.WIND_MIN = 3;
As.WIND_SHARE = 0.07;      -- of every wound, per stack spent

-- The most Fervor this body can hold.
function As.Max(npc)
	return As.MAX + P.G(npc, "fervorCap");
end

function As.Set(npc, rec, n)
	n = clamp(math.floor(n), 0, As.Max(npc));
	rec.fervor = n;
	P.SetStacks(npc, As.MOD, n);
	return n;
end

function As.Sync(npc, rec)
	P.SetStacks(npc, As.MOD, rec.fervor or 0);
end

-- Fervor never cools below this.
function As.Floor(npc)
	return P.Layer(npc, "SRF_SP_Asura_Skull");
end

function As.OnOpen(npc, rec, o)
	if o.src ~= "combat" and o.src ~= "sacrifice" then return; end
	if (o.peak or 0) < 0.08 then return; end
	local add = 1;
	if math.random() < 0.1 * P.Layer(npc, "SRF_SP_Asura_WarDrum") then add = 2; end
	As.Set(npc, rec, (rec.fervor or 0) + add);
	rec.fervorAcc = 0;
end

function As.OnLanded(npc, rec, target)
	local need = (P.Layer(npc, "SRF_SP_Asura_Arms") >= 3) and (As.HITS - 1) or As.HITS;
	need = math.max(1, need - P.G(npc, "fervorHits"));
	rec.fervorHits = (rec.fervorHits or 0) + 1;
	if rec.fervorHits >= need then
		rec.fervorHits = 0;
		As.Set(npc, rec, (rec.fervor or 0) + 1);
	end
	rec.fervorAcc = 0;
	-- the phantom arms strike beside the two of flesh
	local L = P.Layer(npc, "SRF_SP_Asura_SixArms");
	if L > 0 and (rec.fervor or 0) >= 5 and math.random() < 0.08 * L and alive(target) then
		fx("phantom_arm", npc, { target = target });
		P.Hit(npc, target, power(npc) * 0.5, { title = npc:GetName() .. "'s phantom arm", pen = 0.2, mult = 0.5, wound = "Fracture2" });
	end
end

function As.Tick(npc, rec, dt)
	local f = rec.fervor or 0;
	if f <= 0 then return; end
	if SRF.Combat.InFight(npc) then rec.fervorAcc = 0; return; end
	if f <= As.Floor(npc) then return; end
	rec.fervorAcc = (rec.fervorAcc or 0) + dt;
	if rec.fervorAcc >= As.DECAY then
		rec.fervorAcc = 0;
		As.Set(npc, rec, f - 1);
	end
end

function As.Regen(npc, rec)
	if not SRF.Combat.InFight(npc) then return 1; end
	return 1 + (0.15 + 0.01 * P.Layer(npc, "SRF_SP_Asura_ScarSkin")) * (rec.fervor or 0);
end

-- Wound-for-Wound: one blow, heavier for every wound open on the one who throws it.
function As.WoundForWound(npc, target)
	if not alive(target) then return false, "no target"; end
	local rec = SRF.Data.Rec(npc, true);
	local n = 0;
	for _ in pairs(rec.open) do n = n + 1; end
	local k = 1.2 + 0.4 * math.min(n, 9);
	fx("wound_for_wound", npc, { part = "RightHand", target = target, power = math.min(n, 9) });
	P.Hit(npc, target, power(npc) * k, { title = npc:GetName() .. "'s Wound-for-Wound", pen = 0.3, mult = k, wound = "Fracture2" });
	As.Set(npc, rec, (rec.fervor or 0) + 2);
	rec.fervorAcc = 0;
	say("%s: Wound-for-Wound, with %d wound%s of their own behind it.", npc:GetName(), n, (n == 1) and "" or "s");
	return true, n, k;
end

-- Second Wind: the Fervor is spent on the body. Every stack closes part of every wound.
function As.SecondWind(npc)
	local rec = SRF.Data.Rec(npc, true);
	local f = rec.fervor or 0;
	if f < As.WIND_MIN then return false, "fervor"; end
	local n = P.Mend(npc, As.WIND_SHARE * (1 + P.G(npc, "wind")) * f);
	As.Set(npc, rec, math.min(f, As.Floor(npc)));
	fx("second_wind", npc, { power = f });
	say("%s: Second Wind. %d Battle Fervor spent; %d wound%s closing.", npc:GetName(), f, n, (n == 1) and "" or "s");
	return true, f, n;
end

--------------------------------------------------------------------------
-- Bone Sovereign: armour. Bone plates grow over the body; each makes it
-- tougher, and each one a landed blow breaks goes into whoever broke it.
--------------------------------------------------------------------------
Bn.MOD_PLATE = "SRF_Mod_BonePlates";
Bn.PLATE_VIT = 3;          -- Vitality to grow one plate

function Bn.PlateCost(npc)
	return Bn.PLATE_VIT * (1 - P.G(npc, "plateCost"));
end

function Bn.MaxPlates(npc)
	return math.min(12, 2 + 2 * stageOf(npc) + math.floor(P.Layer(npc, "SRF_SP_Bone_Carapace") / 2)) + P.G(npc, "plates");
end

function Bn.SetPlates(npc, rec, n)
	n = clamp(math.floor(n), 0, Bn.MaxPlates(npc));
	rec.plates = n;
	P.SetStacks(npc, Bn.MOD_PLATE, n);
	return n;
end

function Bn.Sync(npc, rec)
	if rec.plates == nil then rec.plates = Bn.MaxPlates(npc); end
	Bn.SetPlates(npc, rec, rec.plates);
end

function Bn.OnStruck(npc, rec, from, landed)
	if not landed then return; end
	local n = rec.plates or 0;
	if n <= 0 then return; end
	if math.random() >= 0.06 * P.Layer(npc, "SRF_SP_Bone_Ossuary") then Bn.SetPlates(npc, rec, n - 1); end
	if from == nil then return; end
	answer("Bone.Splinters", function()
		if not alive(from) then return; end
		fx("bone_splinters", npc, { part = "Chest", target = from });
		P.Hit(npc, from, power(npc) * (0.25 + 0.05 * P.Layer(npc, "SRF_SP_Bone_RibFan")) * (1 + P.G(npc, "splinter")),
			{ title = npc:GetName() .. "'s bone splinters", pen = 0.3, wounds = 1, wound = "Puncture" });
	end);
end

function Bn.Tick(npc, rec, dt)
	local max = Bn.MaxPlates(npc);
	local n = rec.plates;
	if n == nil then n = Bn.SetPlates(npc, rec, max); end
	if n >= max then rec.plateAcc = 0; return; end
	rec.plateAcc = (rec.plateAcc or 0) + dt;
	local gap = math.max(3, 12 - 1.5 * stageOf(npc) - P.Layer(npc, "SRF_SP_Bone_MarrowFurnace"));
	local cost = Bn.PlateCost(npc);
	if rec.plateAcc >= gap and (rec.vit or 0) >= cost then
		rec.plateAcc = 0;
		rec.vit = rec.vit - cost;
		Bn.SetPlates(npc, rec, n + 1);
	end
end

-- Burst the Carapace: every plate at once, outward. The ribs that threw them break.
function Bn.BurstCarapace(npc)
	local rec = SRF.Data.Rec(npc, true);
	local n = rec.plates or 0;
	if n < 2 then return false, "plates"; end
	local r = 3 + 0.4 * P.Layer(npc, "SRF_SP_Bone_SpineDragon");
	local foes = P.Foes(npc, npc.ViewPos, r);
	fx("carapace_burst", npc, { power = n, radius = r });
	local v = power(npc) * 0.6 * n * (1 + P.G(npc, "splinter"));
	local title = npc:GetName() .. "'s Burst Carapace";
	local hit = 0;
	for _, o in ipairs(foes) do
		if alive(o) then
			P.Hit(npc, o, v, { title = title, pen = 0.5, mult = 0.6 * n, wound = "Puncture" });
			hit = hit + 1;
		end
	end
	Bn.SetPlates(npc, rec, 0);
	rec.plateAcc = 0;
	local C = SRF.Combat;
	local target = C.Target(npc);
	local grade = (target ~= nil) and SRF.Breaks.GradeOf(npc, "combat", target) or C.SelfGrade(npc);
	-- the ribs, or on a body that has none (a demon's), whichever bone is least reforged
	local rib = C.PartInfo(npc, rec, (math.random() < 0.5) and "LeftRibs1" or "RightRibs1") or C.PickPart(npc, rec, "Bone", 0.3);
	if rib ~= nil then
		SRF.Breaks.Inflict(npc, rib.name, "SRF_Dmg_BoneBurst", 0.35 + math.random() * 0.3, { src = "sacrifice", mark = "Blade", grade = grade });
	end
	say("%s bursts the carapace: %d plates into %d enem%s.", npc:GetName(), n, hit, (hit == 1) and "y" or "ies");
	return true, n, hit;
end

--------------------------------------------------------------------------
-- Hundred Poisons: constant, over time. Rot is laid on an enemy by a blow
-- landed, by a blow taken, by the miasma; it eats at them every moment it
-- lasts, and every new dose makes it worse.
--------------------------------------------------------------------------
P.rot = P.rot or {};       -- thing id -> { thing, n, left, acc, ticks, from }
Po.ROT_MAX = 10;
Po.ROT_TIME = 20;          -- game seconds a dose lasts
Po.ROT_GAP = 2;            -- game seconds between two bites
Po.ROT_K = 0.07;           -- attack powers per stack and bite
Po.EXHALE_COST = 20;
Po.DISTIL_MIN = 10;
Po.DISTIL_MAX = 40;

function Po.RotMax(npc)
	return Po.ROT_MAX + 2 * P.Layer(npc, "SRF_SP_Poison_Sovereign");
end

function Po.AddRot(npc, target, n)
	if not isNpc(target) or not alive(target) then return 0; end
	-- another walker of this path breathes it like air
	if SRF.Core.tracked[target.ID] ~= nil and SRF.Reforge.PathOf(target) == "Poison" then return 0; end
	local id = target.ID;
	local r = P.rot[id];
	if r == nil then
		r = { thing = target, n = 0, acc = 0, ticks = 0 };
		P.rot[id] = r;
	end
	r.n = math.min(Po.RotMax(npc), r.n + n);
	r.left = Po.ROT_TIME;
	r.from = npc;
	return r.n;
end

-- Stacks of Rot on a thing right now.
function Po.RotOn(target)
	local r = nil;
	pcall(function() r = P.rot[target.ID]; end);
	return r and r.n or 0;
end

-- Every Rot in the world takes its bite. dt is game seconds.
function P.RotTick(dt)
	for id, r in pairs(P.rot) do
		r.left = r.left - dt;
		r.acc = r.acc + dt;
		if r.left <= 0 or not alive(r.thing) or not alive(r.from) then
			P.rot[id] = nil;
		elseif r.acc >= Po.ROT_GAP then
			r.acc = 0;
			r.ticks = r.ticks + 1;
			local from, thing = r.from, r.thing;
			SRF.Util.Try("Poison.Rot", function()
				fx("rot_tick", thing, { power = r.n });
				P.reacting = true;
				local title = from:GetName() .. "'s rot";
				P.Hit(from, thing, power(from) * Po.ROT_K * r.n, { element = XW.g_emElementKind.Mu, title = title, pen = 1 });
				P.reacting = false;
				-- the bite itself: small with one dose, deep with ten
				if alive(thing) then P.Wound(thing, "SRF_Dmg_Rot", math.min(0.6, 0.04 + 0.03 * r.n), title); end
			end);
			P.reacting = false;
		end
	end
end

function Po.OnStruck(npc, rec, from, landed)
	if not landed or from == nil then return; end
	local t = rec.toxin or 0;
	if t < 3 then return; end
	rec.toxin = t - 3;
	answer("Poison.Skin", function()
		if Po.AddRot(npc, from, 1 + math.floor(P.Layer(npc, "SRF_SP_Poison_Skin") / 2)) > 0 then
			fx("venom_touch", npc, { part = "Chest", target = from });
		end
	end);
end

-- Exhale Miasma: a breath of the reservoir over one enemy and whoever stands with them.
function Po.Exhale(npc, target)
	if not alive(target) then return false, "no target"; end
	local rec = SRF.Data.Rec(npc, true);
	if (rec.toxin or 0) < Po.EXHALE_COST then return false, "toxin"; end
	rec.toxin = rec.toxin - Po.EXHALE_COST;
	local r = 3 + 0.5 * P.Layer(npc, "SRF_SP_Poison_Lungs");
	local list = P.Foes(npc, target.ViewPos, r);
	local seen = false;
	for _, o in ipairs(list) do if o.ID == target.ID then seen = true; end end
	if not seen then list[#list + 1] = target; end
	fx("miasma_breath", npc, { part = "Throat", target = target, radius = r });
	local level = clamp(stageOf(npc), 1, 3);
	local hit = 0;
	for _, o in ipairs(list) do
		if Po.AddRot(npc, o, 4) > 0 then
			P.Wound(o, Po.POISON[level], 0.3 + math.random() * 0.4, npc:GetName() .. "'s miasma");
			hit = hit + 1;
		end
	end
	P.SetStacks(npc, Po.MOD, (rec.toxin >= 10) and 1 or 0);
	say("%s exhales miasma over %d enem%s.", npc:GetName(), hit, (hit == 1) and "y" or "ies");
	return true, hit;
end

-- Distil the Venom: the reservoir is turned into Vitality, and the body's own
-- poison wounds half close.
function Po.Distil(npc)
	local rec = SRF.Data.Rec(npc, true);
	local t = rec.toxin or 0;
	if t < Po.DISTIL_MIN then return false, "toxin"; end
	local spend = math.min(t, Po.DISTIL_MAX);
	rec.toxin = t - spend;
	rec.vit = math.min(SRF.Data.VitMax(rec), (rec.vit or 0) + 1.5 * spend);
	local n = P.Mend(npc, 0.5, function(o) return o.mark == "Venom"; end);
	P.SetStacks(npc, Po.MOD, (rec.toxin >= 10) and 1 or 0);
	fx("distil", npc, {});
	say("%s distils %d of the Toxin Reservoir into Vitality; %d poison wound%s closing.", npc:GetName(), math.floor(spend), n, (n == 1) and "" or "s");
	return true, spend, n;
end

--------------------------------------------------------------------------
-- Five Furnaces: regeneration. Harmony drives the healing, the body pays
-- less for it, and what it has it can share.
--------------------------------------------------------------------------
Fu.BREATH_FOOD = 3;        -- food burned by one breath
Fu.SHARE_FOOD = 25;

function Fu.Regen(npc, rec)
	return 1 + 0.2 * (1 + P.G(npc, "harmony")) * (rec.harmony or 0) + 0.05 * P.Layer(npc, "SRF_SP_Furnace_Liver");
end

function Fu.Cost(npc, rec)
	return 1 - 0.05 * P.Layer(npc, "SRF_SP_Furnace_Kidneys");
end

local function foodOf(npc)
	local f = 0;
	pcall(function() f = npc.Needs:GetNeedValue(XW.g_emNeedType.Food); end);
	return f;
end

-- What a technique of this path costs in food, after the spleen has had its say.
function Fu.FoodCost(npc, base)
	return base * (1 - 0.08 * P.Layer(npc, "SRF_SP_Furnace_Spleen"));
end

function Fu.BreathTicks(npc)
	return 5 + math.floor(P.Layer(npc, "SRF_SP_Furnace_Lungs") / 2);
end

-- One breath of Five-Fire Breath. False when the belly cannot pay for it.
function Fu.Breath(npc, target, i)
	if not alive(target) then return false; end
	local rec = SRF.Data.Rec(npc, true);
	if not rec.enemy then
		local cost = Fu.FoodCost(npc, Fu.BREATH_FOOD);
		if foodOf(npc) < SRF.Regen.FOOD_FLOOR * 0.5 + cost then return false; end
		pcall(function() npc.Needs:AddNeedValue(XW.g_emNeedType.Food, -cost); end);
	end
	local k = 0.35 + 0.07 * (rec.harmony or 0) + 0.03 * P.Layer(npc, "SRF_SP_Furnace_Heart");
	fx("fire_breath", npc, { part = "Throat", target = target, n = i or 0, lit = Fu.Lit and Fu.Lit(rec) or nil });
	P.Hit(npc, target, power(npc) * k, { element = XW.g_emElementKind.Huo, title = npc:GetName() .. "'s Five-Fire Breath",
		pen = 0.3 + 0.1 * P.Layer(npc, "SRF_SP_Furnace_Eyes"), mult = k, wound = "Scald2" });
	return true;
end

-- Share the Hearth: everyone of the cultivator's own side nearby mends.
function Fu.Share(npc)
	local rec = SRF.Data.Rec(npc, true);
	if not rec.enemy then
		local cost = Fu.FoodCost(npc, Fu.SHARE_FOOD);
		if foodOf(npc) < cost + 5 then return false, "food"; end
		pcall(function() npc.Needs:AddNeedValue(XW.g_emNeedType.Food, -cost); end);
	end
	local h = rec.harmony or 0;
	local r = 5 + 0.5 * P.Layer(npc, "SRF_SP_Furnace_FiveQi");
	local share = (0.15 + 0.03 * h) * (1 + P.G(npc, "share"));
	local people, wounds = 0, 0;
	fx("hearth", npc, { radius = r });
	for _, o in ipairs(P.Allies(npc, npc.ViewPos, r)) do
		if alive(o) then
			local n = P.Mend(o, share);
			if SRF.Core.tracked[o.ID] ~= nil then
				local orec = SRF.Data.Rec(o, true);
				orec.vit = math.min(SRF.Data.VitMax(orec), (orec.vit or 0) + 20 + 4 * h);
			end
			if n > 0 then
				people = people + 1;
				wounds = wounds + n;
				if o.ID ~= npc.ID then fx("hearth_touch", o, {}); end
			end
		end
	end
	say("%s shares the hearth: %d wound%s on %d of their own mend.", npc:GetName(), wounds, (wounds == 1) and "" or "s", people);
	return true, people, wounds;
end

--------------------------------------------------------------------------
-- Mountain-Bearing: toughness. Under the burden a blow hurts less than it
-- should, and what it would have done is stored. Cast off, it all goes out.
--------------------------------------------------------------------------
Mo.STAND_MOD = "SRF_Mod_MountainStand";

function Mo.StoredCap(npc)
	return 100 + 20 * P.Layer(npc, "SRF_SP_Mountain_Peaks") + P.G(npc, "storedCap");
end

function Mo.Standing(npc)
	return stack(npc, Mo.STAND_MOD) > 0;
end

-- How much of a blow the burden takes off (0-0.45).
function Mo.Cut(npc, rec)
	local b = rec.burden or 0;
	if b <= 0 and not Mo.Standing(npc) then return 0; end
	return math.min(0.6, 0.035 * b + 0.01 * P.Layer(npc, "SRF_SP_Mountain_Skin") + (Mo.Standing(npc) and 0.10 or 0) + P.G(npc, "cut"));
end

function Mo.OnOpen(npc, rec, o, d)
	if o.src ~= "combat" or d == nil then return; end
	local cut = Mo.Cut(npc, rec);
	if cut <= 0 then return; end
	SRF.Sched.After(0, function()
		SRF.Util.Try("Mountain.Cut", function()
			if d.IsVaild then
				local p = d:GetProgress();
				npc.PropertyMgr.BodyData:UpdateDamageP(d, math.max(0.004, p * (1 - cut)));
			end
		end);
	end, "mountain cut");
end

function Mo.OnStruck(npc, rec, from, landed)
	local b = rec.burden or 0;
	local standing = Mo.Standing(npc);
	if b <= 0 and not standing then return; end
	local gain = 2 + 0.6 * b + 0.5 * P.Layer(npc, "SRF_SP_Mountain_Shoulders");
	if standing then gain = gain * 2 + P.Layer(npc, "SRF_SP_Mountain_Legs"); end
	rec.stored = math.min(Mo.StoredCap(npc), (rec.stored or 0) + gain);
end

function Mo.Regen(npc, rec)
	if not Mo.Standing(npc) then return 1; end
	return 1 + 0.2 * P.Layer(npc, "SRF_SP_Mountain_Pulse");
end

-- What Cast Off the Mountain throws at everything near: the burden and all that was stored under it.
function Mo.Shock(npc, rec, b)
	local stored = rec.stored or 0;
	rec.stored = 0;
	local mult = 1 + 0.05 * stored + 0.2 * b;
	local v = power(npc) * mult;
	local title = "the mountain " .. npc:GetName() .. " cast off";
	local hit = 0;
	for _, o in ipairs(P.Foes(npc, npc.ViewPos, 4)) do
		if alive(o) then
			P.Hit(npc, o, v, { element = XW.g_emElementKind.Tu, title = title, pen = 0.5, mult = mult, wound = "Fracture2" });
			hit = hit + 1;
		end
	end
	return hit, stored, v;
end

-- Stand as the Mountain: rooted, and far harder to hurt.
function Mo.Stand(npc)
	P.SetStacks(npc, Mo.STAND_MOD, 0);
	-- the trunk's flesh lets the stance be held longer
	local ok = pcall(function() npc:AddModifier(Mo.STAND_MOD, 1, false, 1, 20 + P.G(npc, "stand"), false, -1); end);
	if not ok then pcall(function() npc.LuaHelper:AddModifier(Mo.STAND_MOD); end); end
	fx("mountain_stand", npc, {});
	return true;
end

--------------------------------------------------------------------------
-- Nirvana Ash: explosive, and fragile. The closer to death the harder it
-- burns; it burns itself to burn others; and dying sets off the pyre.
--------------------------------------------------------------------------
Ni.LOW_MOD = "SRF_Mod_BurningLow";
Ni.SHED_MOD = "SRF_Mod_AshShed";

function Ni.Sync(npc, rec)
	local n = math.floor((1 - P.Health(npc)) / 0.15) + math.floor(P.Layer(npc, "SRF_SP_Nirvana_Heart") / 2);
	n = clamp(n, 0, 8);
	if n ~= rec.low then
		rec.low = n;
		P.SetStacks(npc, Ni.LOW_MOD, n);
	end
end

function Ni.OnStruck(npc, rec, from, landed)
	if not landed or from == nil then return; end
	local L = P.Layer(npc, "SRF_SP_Nirvana_Skin");
	if L <= 0 or math.random() >= 0.08 * L then return; end
	answer("Nirvana.Scorch", function()
		if not alive(from) then return; end
		fx("scorch", npc, { part = "Chest", target = from });
		P.Hit(npc, from, power(npc) * 0.3, { element = XW.g_emElementKind.Huo, title = npc:GetName() .. "'s burning skin", pen = 0.4, wounds = 1, wound = "Scald2" });
	end);
end

-- The flare of a body going up: on the pyre, or dying with an Ember left.
function Ni.Flare(npc)
	local mult = 4 + stageOf(npc) + 0.5 * P.Layer(npc, "SRF_SP_Nirvana_True");
	local v = power(npc) * mult;
	local title = npc:GetName() .. "'s death flare";
	local hit = 0;
	for _, o in ipairs(P.Foes(npc, npc.ViewPos, 5)) do
		if alive(o) then
			P.Hit(npc, o, v, { element = XW.g_emElementKind.Huo, title = title, pen = 0.6, mult = mult, wound = "Scald3" });
			hit = hit + 1;
		end
	end
	fx("death_flare", npc, {});
	return hit, v;
end

-- Immolate: the body's own flesh is the fuel. Heavier the closer to death.
function Ni.Immolate(npc)
	local C = SRF.Combat;
	local rec = SRF.Data.Rec(npc, true);
	local missing = 1 - P.Health(npc);
	local r = 3.5 + 0.4 * P.Layer(npc, "SRF_SP_Nirvana_Wings");
	local mult = 3.5 * (1 + P.G(npc, "immolate")) * (1 + missing);
	local v = power(npc) * mult;
	local title = npc:GetName() .. "'s Immolation";
	local linger = 0.2 * P.Layer(npc, "SRF_SP_Nirvana_Breath");
	fx("immolate", npc, { radius = r, power = 1 + missing });
	local hit = 0;
	for _, o in ipairs(P.Foes(npc, npc.ViewPos, r)) do
		if alive(o) then
			P.Hit(npc, o, v, { element = XW.g_emElementKind.Huo, title = title, pen = 0.5, mult = mult + ((math.random() < linger) and 1 or 0), wound = "Scald3" });
			hit = hit + 1;
		end
	end
	local target = C.Target(npc);
	local grade = (target ~= nil) and SRF.Breaks.GradeOf(npc, "combat", target) or C.SelfGrade(npc);
	local used = {};
	for i = 1, 3 do
		local part = nil;
		for try = 1, 6 do
			local c = C.PickPart(npc, rec, "Flesh", 0.3);
			if c ~= nil and not used[c.name] then part = c; break; end
		end
		if part ~= nil then
			used[part.name] = true;
			SRF.Breaks.Inflict(npc, part.name, "SRF_Dmg_Immolate", 0.3 + math.random() * 0.3, { src = "sacrifice", mark = "Ash", grade = grade });
		end
	end
	Ni.Sync(npc, rec);
	say("%s burns their own flesh: %d enem%s caught in it.", npc:GetName(), hit, (hit == 1) and "y" or "ies");
	return true, hit, v;
end

-- Shed the Ash: every wound is burned away at once. Once a day; the new skin is raw.
function Ni.ShedAsh(npc)
	local rec = SRF.Data.Rec(npc, true);
	local day = SRF.Data.Day();
	if rec.shedDay == day then return false, "day"; end
	local bd = npc.PropertyMgr.BodyData;
	local scar = XW.g_emDamageLable.OldScar;
	local list = {};
	SRF.Util.EachDict(bd.m_DamageID, function(id, d)
		if d.IsVaild and d.def.Lable ~= scar then
			local o = rec.open[tostring(d.ID)];
			local part = o and rec.parts[o.part] or nil;
			local held = (part ~= nil and part.sealed == true) or (o ~= nil and o.def == "SRF_Dmg_FleshRiot");
			if not held then list[#list + 1] = d; end
		end
	end);
	if #list == 0 then return false, "whole"; end
	rec.shedDay = day;
	fx("ash_shed", npc, {});
	for _, d in ipairs(list) do
		pcall(function() bd:RemoveDamage(d); end);
	end
	SRF.Breaks.Scan(npc, rec);
	P.SetStacks(npc, Ni.SHED_MOD, 0);
	local ok = pcall(function() npc:AddModifier(Ni.SHED_MOD, 1, false, 1, 90 * (1 - P.G(npc, "shed")), false, -1); end);
	if not ok then pcall(function() npc.LuaHelper:AddModifier(Ni.SHED_MOD); end); end
	Ni.Sync(npc, rec);
	say("%s sheds the ash: %d wound%s burned away.", npc:GetName(), #list, (#list == 1) and "" or "s");
	return true, #list;
end

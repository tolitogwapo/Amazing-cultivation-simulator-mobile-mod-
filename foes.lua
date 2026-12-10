-- Shatter & Reforge: body cultivators who are not the player's.
-- A challenger is an ordinary enemy made a walker of one of the seven paths:
-- the game's own fight code moves and strikes for them, the path's hooks in
-- core/arts.lua apply to them as to anyone, and a small set of rules here
-- decides when they use their path's techniques. They are tracked by the core
-- like the player's own, with `rec.enemy` set: they mend, but do not reforge.
SRF = SRF or {};
local F = SRF.Foes or {};
SRF.Foes = F;

local XW = CS.XiaWorld;

F.list = F.list or {};         -- npc id -> npc, the ones alive on the map
F.GONG = {
	Thunder = "SRF_Gong_Thunder", Asura = "SRF_Gong_Asura", Bone = "SRF_Gong_Bone", Poison = "SRF_Gong_Poison",
	Furnace = "SRF_Gong_Furnace", Mountain = "SRF_Gong_Mountain", Nirvana = "SRF_Gong_Nirvana",
};
F.PATHS = { "Thunder", "Asura", "Bone", "Poison", "Furnace", "Mountain", "Nirvana" };
F.MARK_OF = { Asura = "Blade", Thunder = "Thunder", Bone = "Blade", Poison = "Venom", Furnace = "Furnace", Mountain = "Weight", Nirvana = "Ash" };
F.TITLE = {
	Thunder = "Storm-Caller", Asura = "Asura", Bone = "Bone-Wearer", Poison = "Venom-Drinker", Furnace = "Furnace-Keeper",
	Mountain = "Mountain-Bearer", Nirvana = "Ash-Walker",
};
-- By stage of the law (1-4): the Reforge tier of every part, the level of the
-- path's mark, and levels of ordinary tempering per tier.
F.TIER = { 1, 3, 5, 7 };
F.MARK = { 1, 2, 4, 6 };
F.BASE_PER_TIER = 12;
-- The essences a walker of each path feeds their body with, the dearest first. A challenger carries veins of them
-- (one in every part an essence favours), and the relic they leave gives them back when devoured.
F.ESSENCES = {
	Thunder = { "JieMie", "EXJin", "Jin", "Huo" }, Asura = { "GuShouJingXue", "Huo", "EXHuo", "Mu" }, Bone = { "GuShouGuFen", "Tu", "EXTu", "Jin" },
	Poison = { "WuHui", "Mu", "EXMu", "Shui" }, Furnace = { "ShengMingLv2", "Xia", "Chun", "Mu", "Huo" }, Mountain = { "Tu", "EXTu", "GuShouGuFen", "Shui" },
	Nirvana = { "XiongFengYuanJing", "SiWang", "Huo", "Mu" },
};
F.VEIN_MAX = 12;       -- the deepest vein a challenger may carry

local function clamp(v, lo, hi) return SRF.Util.Clamp(v, lo, hi); end

local function saved()
	local root = SRF.Data.Root();
	root.foes = root.foes or {};
	return root.foes;
end

function F.Is(npc)
	local yes = false;
	pcall(function() yes = npc ~= nil and F.list[npc.ID] ~= nil; end);
	return yes;
end

--------------------------------------------------------------------------
-- Secret bodies in use
--------------------------------------------------------------------------

-- Puts the strongest attack and defence secret bodies of this mod into the
-- character's open slots. With `onlyIfEmpty`, a kind that already has
-- anything in it is left as the player set it.
function F.Equip(npc, onlyIfEmpty)
	local done = 0;
	pcall(function()
		local pr = npc.PropertyMgr.Practice;
		local bp = pr.BodyPracticeData;
		local K = XW.g_emSuperPartEquptKind;
		local pools = { Attack = {}, Defense = {} };
		local seen = {};
		local function consider(name)
			local n = tostring(name);
			if seen[n] then return; end
			seen[n] = true;
			local sp = bp:GetSuperPartData(n);
			if sp == nil or sp.Level < 1 or not sp.IsRuning then return; end
			local kind = tostring(PracticeMgr:GetBPSuperPartDef(n).EquptAdvise);
			-- the path's own bodies come before the two every body law starts with
			local own = (string.sub(n, 1, 7) == "SRF_SP_") and 10 or 0;
			for k, pool in pairs(pools) do
				if string.find(kind, k, 1, true) then pool[#pool + 1] = { name = n, level = sp.Level + own }; end
			end
		end
		for _, e in ipairs(SRF.Bodies.Law(npc)) do
			if e.name ~= nil then consider(e.name); end
		end
		for k, pool in pairs(pools) do
			table.sort(pool, function(a, b) return a.level > b.level; end);
			local found, slots = bp.EquptSuperParts:TryGetValue(K[k]);
			local open, used = {}, false;
			if found and slots ~= nil then
				for i = 0, slots.Count - 1 do
					local s = slots[i];
					if s == nil or s == "" then open[#open + 1] = i;
					elseif string.sub(tostring(s), 1, 3) ~= "_L_" then used = true; end
				end
			end
			if not (onlyIfEmpty and used) then
				for i, slot in ipairs(open) do
					local pick = pool[i];
					if pick == nil then break; end
					if bp:EquptSuperPart(K[k], pick.name, slot) then done = done + 1; end
				end
			end
		end
	end);
	return done;
end

--------------------------------------------------------------------------
-- Making one
--------------------------------------------------------------------------

-- A new enemy, already a walker of `path` at `stage` (1-4). Not on the map yet.
local function notices()
	local set = {};
	pcall(function()
		local root = CS.FairyGUI.GRoot.inst;
		for i = 0, root.numChildren - 1 do
			local c = root:GetChildAt(i);
			if c.visible and c:GetType().Name == "Wnd_Message" then set[c] = true; end
		end
	end);
	return set;
end

function F.Make(path, stage)
	stage = clamp(math.floor(stage or 1), 1, 4);
	local npc = XW.ThingMgr.Instance:CallNpc("Human", XW.g_emNpcRichLable.Normal, 0, 0, 0, 0, true);
	if npc == nil then return nil; end
	local before = notices();
	local pr = npc.PropertyMgr.Practice;
	pr:Up2Disciple(F.GONG[path], 0);
	for s = 2, stage do
		pr:AddPractice(1e12, true);
		pr:BrokenNeck(false);
	end
	-- the law's XML lists no starting secret bodies (core/bodies.lua gives them)
	SRF.Util.Try("Bodies.Ensure", function() SRF.Bodies.Ensure(npc); end);
	for c in pairs(notices()) do
		if not before[c] then pcall(function() c:Hide(); end); end
	end
	return npc;
end

-- The parts the character's unlocked secret bodies of this mod are made of.
local function signatureParts(npc)
	local set = {};
	pcall(function()
		local pr = npc.PropertyMgr.Practice;
		local bp = pr.BodyPracticeData;
		local function take(name)
			local n = tostring(name);
			if string.sub(n, 1, 7) ~= "SRF_SP_" or bp:GetSuperPartData(n) == nil then return; end
			local def = PracticeMgr:GetBPSuperPartDef(n);
			if string.find(tostring(def.EquptAdvise), "Effect", 1, true) then return; end
			SRF.Util.EachList(def.Parts, function(p) set[tostring(p.Name)] = true; end);
		end
		for _, e in ipairs(SRF.Bodies.Law(npc)) do
			if e.name ~= nil then take(e.name); end
		end
	end);
	return set;
end

-- Grows veins of the path's essences in a challenger's body, one level at a time everywhere, until the body's
-- three totals (Tank, Regen, Damage) weigh what `goal` asks. Returns the level reached.
function F.Veins(npc, rec, path, goal)
	local E = SRF.Ess;
	if E == nil or SRF.Func == nil then return 0; end
	local list = {};
	for _, id in ipairs(F.ESSENCES[path] or {}) do
		local d = E.DEF["Item_BodyPractice_" .. id];
		if d ~= nil then list[#list + 1] = d; end
	end
	local parts = SRF.Combat.Parts(npc, rec);
	local want = (goal.tank or 0) + (goal.regen or 0) + (goal.dmg or 0);
	local function weight()
		SRF.Func.Sync(npc, rec);
		local a = rec.axis or { tank = 0, regen = 0, dmg = 0 };
		return a.tank + a.regen + a.dmg;
	end
	local level = 0;
	while level < F.VEIN_MAX and weight() < want do
		level = level + 1;
		for _, p in ipairs(parts) do
			local part = SRF.Data.Part(rec, p.name);
			part.kind = p.kind;
			for _, d in ipairs(list) do
				if E.Favours(d, p.name, p.kind) then
					part.ess = { [d.item] = level };
					break;
				end
			end
		end
	end
	rec.veinLevel = level;
	SRF.Func.Sync(npc, rec);
	return level;
end

-- Gives the body what a walker of that stage would have earned: tiers, the
-- path's mark, secret bodies in use, and the path's own stores.
-- `tier` may be a fraction: 1.3 is a body with every part at tier 1 and three
-- in ten at tier 2. The parts of the walker's own attack and defence secret
-- bodies are always rounded up, so a challenger can use what their path gave them.
-- `goal` = { tank, regen, dmg, stars }: what the sect's best body weighs (core/world.lua); the challenger keeps up with it.
function F.Arm(npc, path, stage, tier, goal)
	local P = SRF.Paths;
	local rec = SRF.Data.Rec(npc, true);
	rec.enemy = true;
	rec.path = path;
	rec.stars = math.max(stage - 1, (goal ~= nil and goal.stars) or 0);
	rec.cd = {};
	local bp = npc.PropertyMgr.Practice.BodyPracticeData;
	tier = clamp(tier or F.TIER[stage], 0, 9);
	local whole, frac = math.floor(tier), tier - math.floor(tier);
	local mark, markName = F.MARK[stage], F.MARK_OF[path];
	local own = signatureParts(npc);
	for _, p in ipairs(SRF.Combat.Parts(npc, rec)) do
		local part = SRF.Data.Part(rec, p.name);
		local t = whole;
		if frac > 0 and (own[p.name] or math.random() < frac) then t = t + 1; end
		t = math.min(9, t);
		part.tier = t;
		if t > 0 then
			part.marks[markName] = mark;
			pcall(function()
				bp:AddLabel(p.name, SRF.Data.KIND_LABEL[p.kind], t, true);
				bp:AddLabel(p.name, SRF.Data.BASE_LABEL[p.kind], F.BASE_PER_TIER * t, true);
				bp:AddLabel(p.name, SRF.Data.MarkLabel(markName), mark, true);
			end);
			part.shown = { m = markName, n = mark };
		end
	end
	SRF.Reforge.RecheckBodies(npc);
	F.Equip(npc, false);
	if path == "Thunder" then rec.marrow = 40;
	elseif path == "Poison" then rec.toxin = 60;
	elseif path == "Asura" then rec.fervor = 2;
	elseif path == "Nirvana" then rec.embers = 0; rec.emberDay = SRF.Data.Day();
	elseif path == "Furnace" then P.by.Furnace.Sync(npc, rec);
	elseif path == "Mountain" then P.by.Mountain.Set(npc, math.max(1, P.by.Mountain.MaxBurden(npc) - 2));
	end
	P.SyncRole(npc, rec);
	if goal ~= nil then SRF.Util.Try("Foes.Veins", function() F.Veins(npc, rec, path, goal); end); end
	rec.vit = SRF.Data.VitMax(rec);
	pcall(function()
		local id = npc:AddTitle(F.TITLE[path], 0, XW.g_emNpcTitleType.Normal, clamp(stage, 1, 4));
		if id > 0 then npc:SetTitle(id); end
	end);
	return rec;
end

-- Onto the map near `key`, as an attacker who waits `wait` seconds first.
function F.Send(npc, path, stage, key, wait)
	local ok = false;
	pcall(function() ok = Map:AddEnemyAtKey(npc, "E", math.floor(key), wait or 20, 100, 0, 0, 41, 0); end);
	if not ok then
		pcall(function() XW.ThingMgr.Instance:RemoveThing(npc); end);
		return false;
	end
	-- they came to test cultivators: the sect's mortals are not their business (1 = disciples only)
	pcall(function() npc.TargetMode = 1; end);
	F.list[npc.ID] = npc;
	saved()[tostring(npc.ID)] = { path = path, stage = stage, day = SRF.Data.Day() };
	return true;
end

-- One challenger of `path` and `stage`, arriving at `key`. Returns the character.
function F.Spawn(path, stage, key, wait, tier, goal)
	local npc = nil;
	local ok, err = pcall(function() npc = F.Make(path, stage); end);
	if not ok or npc == nil then SRF.Util.Log("Foes.Make failed: %s", tostring(err)); return nil; end
	if not F.Send(npc, path, stage, key, wait) then return nil; end
	SRF.Util.Try("Foes.Arm", function() F.Arm(npc, path, stage, tier, goal); end);
	if SRF.Core ~= nil then SRF.Core.refreshIn = 0; end
	return npc;
end

--------------------------------------------------------------------------
-- Keeping track
--------------------------------------------------------------------------

local function forget(key)
	local root = SRF.Data.Root();
	saved()[key] = nil;
	root.npc[key] = nil;
	F.list[tonumber(key)] = nil;
end

-- Called by the core on every refresh: who is still out there. Adds them to `into`.
function F.Refresh(into)
	for key, info in pairs(saved()) do
		local id = tonumber(key);
		local npc = F.list[id];
		if npc == nil then
			pcall(function() npc = ThingMgr:FindThingByID(id); end);
		end
		local here = false;
		pcall(function() here = npc ~= nil and not npc:Equals(nil) and not npc.IsDeath and npc.AtG; end);
		if here then
			F.list[id] = npc;
			into[id] = npc;
			local rec = SRF.Data.Rec(npc, true);
			rec.enemy = true;
			rec.cd = rec.cd or {};
			SRF.Util.Try("Foes.SyncRole", function() SRF.Paths.SyncRole(npc, rec); end);
		else
			forget(key);
		end
	end
end

--------------------------------------------------------------------------
-- When they use what their path gives them
--------------------------------------------------------------------------
local function ready(rec, what, gap)
	local now = SRF.Combat.Now();
	if (rec.cd[what] or -1e9) + gap > now then return false; end
	rec.cd[what] = now;
	return true;
end

local function openWounds(rec)
	local n = 0;
	for _ in pairs(rec.open) do n = n + 1; end
	return n;
end

local RULES = {};

function RULES.Thunder(npc, rec, target, dt, P)
	local T = P.by.Thunder;
	T.Charge(npc, rec, 1 * dt);        -- no lightning falls on them here; the fight itself charges the marrow
	if (rec.marrow or 0) >= 40 and ready(rec, "ride", 45) then T.Ride(npc); return; end
	if (rec.marrow or 0) >= 60 and ready(rec, "reply", 20) then T.Reply(npc, target); end
end

function RULES.Asura(npc, rec, target, dt, P)
	local As = P.by.Asura;
	if P.Health(npc) < 0.5 and (rec.fervor or 0) >= 5 and ready(rec, "wind", 30) then As.SecondWind(npc); return; end
	if openWounds(rec) >= 2 and ready(rec, "wfw", 12) then As.WoundForWound(npc, target); end
end

function RULES.Bone(npc, rec, target, dt, P)
	if (rec.plates or 0) >= 4 and #P.Foes(npc, npc.ViewPos, 3) >= 1 and ready(rec, "burst", 25) then P.by.Bone.BurstCarapace(npc); end
end

function RULES.Poison(npc, rec, target, dt, P)
	rec.toxin = math.min(100, (rec.toxin or 0) + 1.0 * dt);
	if P.Health(npc) < 0.5 and rec.toxin >= 30 and ready(rec, "distil", 30) then P.by.Poison.Distil(npc); return; end
	if rec.toxin >= P.by.Poison.EXHALE_COST and ready(rec, "exhale", 14) then P.by.Poison.Exhale(npc, target); end
end

function RULES.Furnace(npc, rec, target, dt, P)
	local Fu = P.by.Furnace;
	if (rec.breaths or 0) > 0 then
		rec.breaths = rec.breaths - 1;
		Fu.Breath(npc, target, 5 - rec.breaths);
		return;
	end
	if P.Health(npc) < 0.6 and ready(rec, "share", 25) then Fu.Share(npc); return; end
	if ready(rec, "breath", 14) then rec.breaths = 4; end
end

function RULES.Mountain(npc, rec, target, dt, P)
	local Mo = P.by.Mountain;
	local b = rec.burden or 0;
	if b <= 0 then
		if ready(rec, "shoulder", 45) and rec.castAt ~= nil then rec.castAt = nil; Mo.Set(npc, math.max(1, Mo.MaxBurden(npc) - 2)); end
		return;
	end
	local h = P.Health(npc);
	if ((rec.stored or 0) >= 60 or h < 0.4) and #P.Foes(npc, npc.ViewPos, 4) >= 1 then
		rec.castAt = SRF.Combat.Now();
		rec.cd.shoulder = rec.castAt;
		Mo.CastOff(npc);
		return;
	end
	if h < 0.8 and ready(rec, "stand", 35) then Mo.Stand(npc); end
end

function RULES.Nirvana(npc, rec, target, dt, P)
	local Ni = P.by.Nirvana;
	local h = P.Health(npc);
	if h < 0.45 and openWounds(rec) >= 3 and rec.shedDay ~= SRF.Data.Day() then Ni.ShedAsh(npc); return; end
	if h > 0.2 and #P.Foes(npc, npc.ViewPos, 3.5) >= 1 and ready(rec, "immolate", 22) then Ni.Immolate(npc); end
end

-- One second in the life of a challenger. dt is game seconds.
function F.Think(npc, rec, dt)
	if not SRF.Combat.InFight(npc) then return; end
	local target = SRF.Combat.Target(npc);
	local live = false;
	pcall(function() live = target ~= nil and not target.IsDeath; end);
	if not live then return; end
	local rule = RULES[rec.path or ""];
	if rule ~= nil then rule(npc, rec, target, dt, SRF.Paths); end
end

--------------------------------------------------------------------------
-- When one falls
--------------------------------------------------------------------------
F.KINDS = { "Bone", "Flesh", "Organ" };

local function drop(name, key)
	local ok = false;
	pcall(function()
		local item = ThingMgr:AddItemThing(0, name, nil);
		if item ~= nil then Map:DropItem(item, key, true, true, false, true); ok = true; end
	end);
	return ok;
end

function F.OnDeath(npc)
	local info = saved()[tostring(npc.ID)];
	if info == nil then return; end
	local key = npc.Key;
	local path, stage = info.path, info.stage;
	-- an Ash-Walker goes up as they fall
	if path == "Nirvana" then
		SRF.Util.Try("Foes.Flare", function() SRF.Paths.by.Nirvana.Flare(npc); end);
	end
	local grade = clamp(stage, 1, 3);
	local left = {};
	for i = 1, stage do
		local kind = F.KINDS[math.random(1, #F.KINDS)];
		if drop(string.format("SRF_Item_%s_%d", kind, grade), key) then left[#left + 1] = string.lower(kind); end
	end
	-- what their body was fed with: a relic of the path, to be devoured for its essences
	for i = 1, 1 + math.floor(stage / 2) do drop("SRF_Item_Relic_" .. path, key); end
	-- the law they walked, if the sect does not have it yet
	local gong = F.GONG[path];
	local unlocked = true;
	pcall(function() unlocked = WorldLua:IsGongUnLocked(gong); end);
	local manual = false;
	if not unlocked then manual = drop("SRF_Item_Manual_" .. path, key); end
	local name = "The challenger";
	pcall(function() name = npc:GetName(); end);
	local law = gong;
	pcall(function() law = tostring(PracticeMgr:GetGongDef(gong).DisplayName); end);
	pcall(function()
		world:AddMsg(string.format("%s falls. What their body was made of is left where they fell%s.", name,
			manual and (", and with it the manual of the " .. law) or ""));
	end);
	forget(tostring(npc.ID));
end

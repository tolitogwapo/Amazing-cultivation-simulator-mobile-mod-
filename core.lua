-- Shatter & Reforge: wiring. Decides who is tracked, drives the tick, listens
-- to the game's events and turns what happens into effects and messages.
SRF = SRF or {};
local C = SRF.Core or {};
SRF.Core = C;

C.tracked = C.tracked or {};
C.lastFx = C.lastFx or {};

SRF.Settings = SRF.Settings or { gain = 1, fx = true, vanillaLaws = true, difficulty = "standard", cinematics = true };
-- defaults of settings added later, for saves made before them
SRF.DEFAULTS = { gain = 1, gifts = 1, fx = true, auras = true, vanillaLaws = true, difficulty = "standard", cinematics = true, foes = "normal", peddler = true };
for k, v in pairs(SRF.DEFAULTS) do
	if SRF.Settings[k] == nil then SRF.Settings[k] = v; end
end

local function wants(npc)
	if not SRF.Util.IsBodyCultivator(npc) then return false; end
	if npc.IsDeath and not npc.IsLingering then return false; end
	if SRF.Settings.vanillaLaws then return true; end
	return SRF.Reforge.PathOf(npc) ~= nil;
end

-- A character already on one of this mod's laws learns whatever a newer
-- version of the law added (techniques and stances are only handed out when
-- the law is first taken).
function C.SyncLaw(npc)
	if SRF.Reforge.PathOf(npc) == nil then return; end
	pcall(function()
		local pr = npc.PropertyMgr.Practice;
		local gong = pr.Gong;
		if gong.Magic ~= nil then
			local taught = {};
			SRF.Util.EachList(gong.Magic, function(name)
				taught[tostring(name)] = true;
				if not pr:CheckMagic(name) then pr:AddMagic(name); end
			end);
			-- and what an older version taught but this one keeps for another path is forgotten
			local drop = {};
			SRF.Util.EachList(pr.Magics, function(name)
				local n = tostring(name);
				if string.sub(n, 1, 10) == "SRF_Magic_" and not taught[n] then drop[#drop + 1] = name; end
			end);
			for _, name in ipairs(drop) do pr.Magics:Remove(name); end
		end
		if gong.BodyAttitude ~= nil then
			SRF.Util.EachList(gong.BodyAttitude, function(name) pr.BodyPracticeData:UnLockAttitude(name, false); end);
		end
	end);
	-- the law's secret bodies, each in the definition this body can carry
	SRF.Util.Try("Bodies.Ensure", function() SRF.Bodies.Ensure(npc); end);
	if SRF.Foes ~= nil then SRF.Foes.Equip(npc, true); end
end

function C.Refresh()
	local now = {};
	for _, npc in ipairs(SRF.Util.PlayerNpcs()) do
		local ok, yes = pcall(wants, npc);
		if ok and yes then
			now[npc.ID] = npc;
			local rec = SRF.Data.Rec(npc, true);
			if C.tracked[npc.ID] == nil then
				rec.resync = true;
				SRF.Breaks.Scan(npc, rec);
				C.SyncLaw(npc);
			elseif SRF.Bodies ~= nil then
				-- a law taken, or a Great Shattering passed, since the last look
				SRF.Util.Try("Bodies.Ensure", function() SRF.Bodies.Ensure(npc); end);
			end
			-- Until the Great Shattering hands out Reforge Stars, each stage of
			-- the law is worth one regeneration rung.
			if SRF.Combat ~= nil then
				rec.rungBonus = math.max(0, SRF.Combat.StageOf(npc) - 1 - (rec.stars or 0));
			end
			if SRF.Paths ~= nil and SRF.Paths.SyncRole ~= nil then
				SRF.Util.Try("Paths.SyncRole", function() SRF.Paths.SyncRole(npc, rec); end);
			end
			-- what the parts of this body give, and the modifiers that carry it
			if SRF.Func ~= nil then
				SRF.Util.Try("Func.Sync", function() SRF.Func.Sync(npc, rec); end);
			end
			-- rung 6: pain no longer stops the body
			pcall(function()
				local h = npc.LuaHelper;
				local want = SRF.Data.Rung(rec) >= 6;
				local has = h:GetModifierStack("SRF_Mod_Headless") > 0;
				if want and not has then h:AddModifier("SRF_Mod_Headless"); end
				if has and not want then h:RemoveModifier("SRF_Mod_Headless"); end
			end);
		end
	end
	if SRF.Foes ~= nil then
		SRF.Util.Try("Foes.Refresh", function() SRF.Foes.Refresh(now); end);
	end
	C.tracked = now;
end

-- Picks up saved settings and makes every character re-attach, so tracked
-- injuries are matched against the loaded save.
function C.ApplySaved()
	local root = SRF.Data.Root();
	if root.settings ~= nil then
		for k, v in pairs(root.settings) do SRF.Settings[k] = v; end
	end
	for k, v in pairs(SRF.DEFAULTS) do
		if SRF.Settings[k] == nil then SRF.Settings[k] = v; end
	end
	root.settings = SRF.Settings;
	C.tracked = {};
	C.refreshIn = 0;
end

function C.Start()
	C.tracked = {};
	C.acc = 0;
	C.refreshIn = 0;
	C.lastFx = {};
	C.ApplySaved();

	local ev = GameMain:GetMod("_Event");
	C.h = C.h or { health = {}, hit = {}, cut = {} };
	ev:RegisterEvent(g_emEvent.NpcHealthChanged, function(self, thing, objs)
		if thing == nil then return; end
		local npc = C.tracked[thing.ID];
		if npc ~= nil then SRF.Breaks.Scan(npc, SRF.Data.Rec(npc, true)); end
	end, C.h.health);
	-- A blow landed (FightBodyBeHit) or was stopped (WillFightBodyBeHit). The
	-- victim remembers who struck; an attacker of ours gets its stance and path.
	local function onHit(landed)
		return function(self, thing, objs)
			if thing == nil then return; end
			local from = nil;
			pcall(function() if objs ~= nil and objs.Length > 2 then from = objs[2]; end end);
			local victim = C.tracked[thing.ID];
			if victim ~= nil then
				SRF.Breaks.lastHit[thing.ID] = { t = SRF.Sched.now, from = from };
				if SRF.Paths ~= nil and SRF.Paths.OnStruck ~= nil then
					SRF.Util.Try("Paths.OnStruck", function() SRF.Paths.OnStruck(victim, SRF.Data.Rec(victim, true), from, landed); end);
				end
			end
			if landed and from ~= nil and SRF.Combat ~= nil then
				local me = nil;
				pcall(function() me = C.tracked[from.ID]; end);
				if me ~= nil and me ~= thing then
					SRF.Util.Try("Combat.OnLanded", function() SRF.Combat.OnLanded(me, thing); end);
				end
			end
		end
	end
	C.h.will = C.h.will or {};
	ev:RegisterEvent(g_emEvent.FightBodyBeHit, onHit(true), C.h.hit);
	ev:RegisterEvent(g_emEvent.WillFightBodyBeHit, onHit(false), C.h.will);
	ev:RegisterEvent(g_emEvent.BodyPartBeCut, function(self, thing, objs)
		if thing == nil then return; end
		local npc = C.tracked[thing.ID];
		if npc == nil then return; end
		local name = nil;
		pcall(function() name = tostring(objs[0]); end);
		if name ~= nil then SRF.Breaks.OnCut(npc, SRF.Data.Rec(npc, true), name); end
	end, C.h.cut);
	C.h.linger = C.h.linger or {};
	ev:RegisterEvent(g_emEvent.NpcLingering, function(self, thing, objs)
		if thing == nil or SRF.Undying == nil then return; end
		local npc = C.tracked[thing.ID];
		if npc == nil then return; end
		-- a cultivator who is struck down lingers before dying, enemies included: for a challenger that is the end
		if SRF.Foes ~= nil and SRF.Foes.Is(npc) then
			SRF.Util.Try("Foes.OnDeath", function() SRF.Foes.OnDeath(npc); end);
			return;
		end
		SRF.Util.Try("Undying.OnLingering", function() SRF.Undying.OnLingering(npc); end);
	end, C.h.linger);
	C.h.death = C.h.death or {};
	ev:RegisterEvent(g_emEvent.NpcDeath, function(self, thing, objs)
		if thing == nil or SRF.Foes == nil or not SRF.Foes.Is(thing) then return; end
		SRF.Util.Try("Foes.OnDeath", function() SRF.Foes.OnDeath(thing); end);
	end, C.h.death);
	-- Also refresh on real time, so characters attach while the game is paused.
	local acc = 0;
	SRF.Sched.Every(function(age, dt)
		acc = acc + dt;
		if acc >= 3 then
			acc = 0;
			SRF.Util.Try("Core.Refresh", C.Refresh);
		end
		return false;
	end, nil, "Core.Refresh");
	SRF.Util.Log("core started");
end

-- dt is game time, so healing follows game speed and stops when paused.
function C.Step(dt)
	if C.acc == nil then return; end
	C.acc = C.acc + dt;
	C.refreshIn = C.refreshIn - dt;
	if C.refreshIn <= 0 then
		C.refreshIn = 5;
		SRF.Util.Try("Core.Refresh", C.Refresh);
		if SRF.World ~= nil then SRF.Util.Try("World.Tick", SRF.World.Tick); end
	end
	if C.acc < 1 then return; end
	local t = C.acc;
	C.acc = 0;
	if SRF.Paths ~= nil and SRF.Paths.RotTick ~= nil then
		SRF.Util.Try("Paths.RotTick", function() SRF.Paths.RotTick(t); end);
	end
	for id, npc in pairs(C.tracked) do
		SRF.Util.Try("Core.Tick", function()
			local rec = SRF.Data.Rec(npc, true);
			SRF.Breaks.Scan(npc, rec);
			SRF.Regen.Tick(npc, rec, t);
			if SRF.Paths ~= nil and SRF.Paths.Tick ~= nil then SRF.Paths.Tick(npc, rec, t); end
			if rec.enemy and SRF.Foes ~= nil then SRF.Foes.Think(npc, rec, t); end
		end);
	end
end

local function fx(npc, name, extra, gap)
	if not SRF.Settings.fx or SRF.Fx == nil or not SRF.Fx.ready then return; end
	local now = SRF.Sched.now;
	local last = C.lastFx[npc.ID] or -10;
	if now - last < (gap or 0.35) then return; end
	C.lastFx[npc.ID] = now;
	SRF.Fx.Play(name, npc, extra);
end

local function partName(npc, name)
	local disp = name;
	pcall(function() disp = npc.PropertyMgr.BodyData:GetPart(name).def.DisplayName; end);
	return tostring(disp);
end

-- kind: "open" (injury received), "heal", "tier", "regrown".
-- Bone, flesh and organs each break and mend in their own way; a tier gained
-- shows more the higher it is, and carries the mark of the character's path.
function C.Feedback(npc, kind, o, part, gain)
	local F = SRF.Fx or {};
	local breakOf, mendOf = F.BREAK_OF or {}, F.MEND_OF or {};
	if kind == "open" then
		if o.peak >= 0.30 then
			local c = F.MarkColor and F.MarkColor[o.mark] or nil;
			-- a plain blow keeps the recipe's own colour
			if o.mark == "Blade" then c = nil; end
			fx(npc, (o.mark == "Thunder") and "thunder_strike" or (breakOf[o.kind] or "bone_break"), { color = c, part = o.part });
		end
	elseif kind == "heal" then
		if (gain or 0) > 0 then fx(npc, mendOf[o.kind] or "regrow", { part = o.part }, 1.5); end
	elseif kind == "tier" then
		fx(npc, "tier_up", { tier = part.tier, part = o.part, path = SRF.Reforge.PathOf(npc) }, 0.1);
		pcall(function()
			world:AddMsg(string.format("%s: %s reforged to %s (%d).", npc:GetName(), partName(npc, o.part), SRF.Data.TIER_NAME[part.tier], part.tier));
		end);
	elseif kind == "regrown" then
		fx(npc, mendOf[o.kind] or "regrow", { part = o.part }, 0.1);
		pcall(function() world:AddMsg(string.format("%s: %s has grown back.", npc:GetName(), partName(npc, o.part))); end);
	end
end

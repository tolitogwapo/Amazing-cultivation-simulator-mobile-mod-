-- Shatter & Reforge: the Great Shattering, the breakthrough of this mod's laws.
-- Every part of the body breaks at once and re-forms. It is not reached by
-- accumulating practice: the gate is how far the body has been reforged. On
-- success the cultivator passes the law's breakthrough, gains a Reforge Star
-- (one more regeneration rung) and every part rises one tier.
SRF = SRF or {};
local GS = SRF.Shattering or {};
SRF.Shattering = GS;

local XW = CS.XiaWorld;

-- What the body must be before each Great Shattering (index = current stage).
GS.GATES = {
	{ parts = 12, tier = 1, marks = 0, markLevel = 0 },
	{ parts = 24, tier = 3, marks = 2, markLevel = 3 },
	{ parts = 36, tier = 5, marks = 1, markLevel = 6 },
};
GS.ORDINAL = { "First", "Second", "Third" };

-- Counts used by the gates and by the odds.
function GS.Survey(npc, rec)
	local s = { parts = 0, sum = 0, atTier = {}, marks = {}, open = 0 };
	for _, p in ipairs(SRF.Combat.Parts(npc, rec)) do
		s.parts = s.parts + 1;
		s.sum = s.sum + p.tier;
		for t = 1, p.tier do s.atTier[t] = (s.atTier[t] or 0) + 1; end
		local data = rec.parts[p.name];
		if data ~= nil and data.marks ~= nil then
			for m, n in pairs(data.marks) do
				if n > (s.marks[m] or 0) then s.marks[m] = n; end
			end
		end
	end
	s.avg = (s.parts > 0) and (s.sum / s.parts) or 0;
	for _ in pairs(rec.open) do s.open = s.open + 1; end
	return s;
end

local function marksAt(s, level)
	local n = 0;
	for _, v in pairs(s.marks) do
		if v >= level then n = n + 1; end
	end
	return n;
end

-- The checklist for the next Great Shattering.
-- Returns { stage, title, lines = { { text, ok } }, ready, chance } or nil when there is none.
function GS.Readiness(npc)
	if SRF.Reforge.PathOf(npc) == nil then return nil; end
	local rec = SRF.Data.Rec(npc, true);
	local stage = SRF.Combat.StageOf(npc);
	local gate = GS.GATES[stage];
	if gate == nil then return nil; end
	local s = GS.Survey(npc, rec);
	local r = { stage = stage, title = GS.ORDINAL[stage] .. " Great Shattering", lines = {}, survey = s };
	local have = s.atTier[gate.tier] or 0;
	-- the count is the one for a human body; a smaller body is asked for the same share of itself
	local need = SRF.Combat.Share(npc, gate.parts);
	r.need = need;
	r.lines[#r.lines + 1] = {
		text = string.format("%d parts reforged to %s or higher (%d / %d)", need, SRF.Data.TIER_NAME[gate.tier], math.min(have, need), need),
		ok = have >= need,
	};
	if gate.marks > 0 then
		local got = marksAt(s, gate.markLevel);
		r.lines[#r.lines + 1] = {
			text = string.format("%s Tempering Mark%s at %d or higher (%d / %d)", gate.marks == 1 and "One" or "Two different", gate.marks == 1 and "" or "s",
				gate.markLevel, math.min(got, gate.marks), gate.marks),
			ok = got >= gate.marks,
		};
	end
	r.lines[#r.lines + 1] = { text = string.format("No open injuries (%d open)", s.open), ok = s.open == 0 };
	local ash = (SRF.Reforge.PathOf(npc) == "Nirvana") and SRF.Paths.by.Nirvana or nil;
	if ash ~= nil then
		-- this path breaks through by dying: it needs an Ember, and the pyre spends the Vitality anyway
		local held = ash.Embers(rec);
		r.lines[#r.lines + 1] = { text = string.format("An Ember to return from (%d held)", held), ok = held >= 1 };
	else
		local vitOk = (rec.vit or 0) >= SRF.Data.VitMax(rec) * 0.5;
		r.lines[#r.lines + 1] = { text = "Vitality at least half full", ok = vitOk };
	end
	r.ready = true;
	for _, l in ipairs(r.lines) do
		if not l.ok then r.ready = false; end
	end
	r.chance = GS.Chance(npc, rec, s, { tier = gate.tier, parts = need });
	return r;
end

-- Odds of the body holding together.
function GS.Chance(npc, rec, s, gate)
	local c = 0.55;
	c = c + 0.20 * SRF.Util.Clamp((rec.vit or 0) / SRF.Data.VitMax(rec), 0, 1);
	-- reforged beyond what the gate asks
	local extra = (s.atTier[gate.tier] or 0) - gate.parts;
	c = c + SRF.Util.Clamp(extra * 0.01, 0, 0.15);
	c = c - 0.20 * SRF.Util.Clamp(SRF.Combat.Pain(npc), 0, 1);
	pcall(function()
		-- mind state 0 (worst) to 4 (best)
		local lv = npc.Needs:GetNeedLevel(XW.g_emNeedType.MindState);
		c = c + (tonumber(lv) - 2) * 0.04;
	end);
	c = c - 0.004 * (rec.wild or 0);
	return SRF.Util.Clamp(c, 0.15, 0.95);
end

local function partTitle(npc, name)
	local disp = name;
	pcall(function() disp = npc.PropertyMgr.BodyData:GetPart(name).def.DisplayName; end);
	return tostring(disp);
end

-- Applies a success: breakthrough, star, one tier on everything.
function GS.Succeed(npc, rec)
	local pr = npc.PropertyMgr.Practice;
	local bp = pr.BodyPracticeData;
	local before = SRF.Combat.StageOf(npc);
	-- the game's own breakthrough: fill the stage, then pass its neck
	pcall(function() pr:AddPractice(1.0e12, true); end);
	local passed = false;
	pcall(function() passed = pr:BrokenNeck(false); end);
	rec.stars = (rec.stars or 0) + 1;
	local raised = 0;
	local parts = SRF.Combat.Parts(npc, rec);
	for i, p in ipairs(parts) do
		local data = SRF.Data.Part(rec, p.name);
		if data.tier < 9 then
			data.tier = data.tier + 1;
			raised = raised + 1;
			pcall(function() bp:AddLabel(p.name, SRF.Data.KIND_LABEL[p.kind], 1, i < #parts); end);
		end
	end
	SRF.Util.Try("Bodies.Ensure", function() SRF.Bodies.Ensure(npc); end);
	SRF.Reforge.RecheckBodies(npc);
	rec.vit = SRF.Data.VitMax(rec);
	rec.wild = math.max(0, (rec.wild or 0) - 40);
	local L = rec.ledger;
	L.count = (L.count or 0) + 1;
	L.bySource.shattering = (L.bySource.shattering or 0) + 1;
	L.suffering = (L.suffering or 0) + 100 * #parts;
	L.shattered = (L.shattered or 0) + #parts;
	L.seq = (L.seq or 0) + 1;
	L.log[#L.log + 1] = { u = L.seq, d = SRF.Data.Day(), p = "TheWholeBody", n = "Great Shattering", s = "shattering", m = "Blade", g = 9, v = 1, f = "", r = raised, t = nil };
	while #L.log > SRF.Data.LEDGER_LOG_MAX do table.remove(L.log, 1); end
	pcall(function() npc.LuaHelper:AddModifier("SRF_Mod_ReforgeStar"); end);
	SRF.Core.Refresh();
	return { passed = passed, raised = raised, stageBefore = before, stageAfter = SRF.Combat.StageOf(npc), stars = rec.stars };
end

-- Applies a failure, by difficulty. Returns what happened, for the screen.
function GS.Fail(npc, rec)
	local mode = (SRF.Settings and SRF.Settings.difficulty) or "standard";
	local out = { mode = mode, crippled = {}, died = false };
	if mode == "forgiving" then
		for _, data in pairs(rec.parts) do data.rp = 0; end
		out.text = "The body did not hold. Every part loses the progress it had made toward its next tier.";
		rec.vit = math.max(0, (rec.vit or 0) * 0.25);
		return out;
	end
	if mode == "merciless" and math.random() < 0.3 then
		out.died = true;
		out.text = "The body did not hold, and did not come back together.";
		pcall(function() npc.PropertyMgr.BodyData:Kill("Great Shattering"); end);
		return out;
	end
	-- standard: several parts are left badly broken, and it costs years
	local pool = SRF.Combat.Parts(npc, rec);
	local n = math.min(#pool, 3 + math.random(0, 2));
	for i = 1, n do
		local at = math.random(1, #pool);
		local p = table.remove(pool, at);
		SRF.Breaks.Inflict(npc, p.name, SRF.Combat.SELF_DEF[p.kind], 0.85 + math.random() * 0.14, { src = "shattering", mark = "Blade", grade = SRF.Combat.SelfGrade(npc) + 2 });
		out.crippled[#out.crippled + 1] = partTitle(npc, p.name);
	end
	rec.vit = 0;
	local years = 0;
	pcall(function()
		years = math.max(1, math.floor(npc:GetProperty("MaxAge") * 0.05));
		npc.PropertyMgr:ModifierProperty("MaxAge", -years, 0, 0, 0);
	end);
	out.years = years;
	out.text = string.format("The body did not hold. %s are left shattered, Vitality is spent, and %d year%s of life are gone.", table.concat(out.crippled, ", "), years, years == 1 and "" or "s");
	return out;
end

-- Runs the Great Shattering for one character. `force` skips the checklist (tests).
-- Returns the result table, or nil and the reason. On the Nirvana Ash path the
-- breakthrough is a death: it goes through the pyre first, which calls back
-- here with `viaPyre` once the cultivator has returned.
function GS.Perform(npc, force, fixedRoll, viaPyre)
	if not viaPyre and SRF.Reforge.PathOf(npc) == "Nirvana" and SRF.Paths.by.Nirvana ~= nil then
		local ok, why = SRF.Paths.by.Nirvana.EnterPyre(npc, force, fixedRoll);
		if not ok then return nil, why; end
		return { pending = true, title = "Great Shattering" };
	end
	local ready = GS.Readiness(npc);
	if ready == nil then return nil, "no shattering"; end
	if not ready.ready and not force and not viaPyre then return nil, "not ready"; end
	local rec = SRF.Data.Rec(npc, true);
	local roll = fixedRoll or math.random();
	local result = { title = ready.title, chance = ready.chance, roll = roll, success = roll < ready.chance, name = npc:GetName(), stage = ready.stage };
	result.starsBefore = rec.stars or 0;
	result.tiers = {};
	for _, p in ipairs(SRF.Combat.Parts(npc, rec)) do result.tiers[p.name] = p.tier; end
	if result.success then
		local s = GS.Succeed(npc, rec);
		for k, v in pairs(s) do result[k] = v; end
		result.rung = SRF.Data.Rung(rec);
	else
		local f = GS.Fail(npc, rec);
		for k, v in pairs(f) do result[k] = v; end
	end
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play(result.success and "great_shattering" or "shattering_failed", npc, { tier = math.min(9, (result.stars or 1) + 2) }); end);
	end
	pcall(function()
		world:AddMsg(string.format("%s: %s %s", npc:GetName(), ready.title, result.success and "completed. A Reforge Star is earned." or "failed."));
	end);
	if SRF.Ceremony ~= nil and SRF.Settings.cinematics ~= false then
		SRF.Util.Try("Ceremony.Play", function() SRF.Ceremony.Play(npc, result); end);
	end
	return result;
end

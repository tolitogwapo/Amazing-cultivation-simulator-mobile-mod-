-- Shatter & Reforge: Star Ascension.
-- When the law has no Great Shattering left, the body can still be broken
-- whole and remade, but no longer for nothing: each Ascension is paid for with
-- rare essences from the cultivator's own stock. Stars 4, 5 and 6 open the last
-- three rungs of the regeneration ladder (Heart-Root, Headless, Undying Seed);
-- stars 7 to 9 keep deepening the body. An Ascension is an order
-- (core/work.lua): the offering is taken when it is given, and it takes time.
SRF = SRF or {};
local A = SRF.Ascend or {};
SRF.Ascend = A;

local PRE = "Item_BodyPractice_";
local LIFE = PRE .. "ShengMingLv3";
A.MAX = 9;
A.RETRY = 0.10;     -- added to the odds for each failed attempt at the same star
A.ORDINAL = { "First", "Second", "Third", "Fourth", "Fifth", "Sixth", "Seventh", "Eighth", "Ninth" };

-- parts: how many parts must stand at `level` (tier, counting the levels past Undying); deep: a second count at a higher level.
-- offer: what is paid. `item` is one essence; `any` is a choice among several (A.ANY); `distinct` asks for different kinds.
A.GATES = {
	[4] = { parts = 36, level = 6, offer = { { item = LIFE, n = 3 }, { item = PRE .. "JieMie", n = 1 } } },
	[5] = { parts = 36, level = 7, offer = { { item = LIFE, n = 5 }, { item = PRE .. "JiaoLongYuanJing", n = 1 }, { item = PRE .. "XiongFengYuanJing", n = 1 },
		{ item = PRE .. "ZhuLongYuanJing", n = 1 } } },
	[6] = { parts = 36, level = 8, offer = { { item = LIFE, n = 10 }, { any = "marrow", n = 1 }, { any = "cosmic", n = 1 } } },
	[7] = { parts = 36, level = 9, offer = { { any = "cosmic", n = 3, distinct = true } } },
	[8] = { parts = 36, level = 9, deep = { parts = 12, level = 10 }, offer = { { any = "cosmic", n = 3, distinct = true } } },
	[9] = { parts = 36, level = 9, deep = { parts = 12, level = 11 }, offer = { { any = "cosmic", n = 3, distinct = true } } },
};
A.ANY = {
	marrow = { title = "Immortal or Divine Marrow", items = { PRE .. "XianSui", PRE .. "ShenSui" } },
	cosmic = { title = "cosmic essence", items = {} },
};

local function cosmics()
	local list = A.ANY.cosmic.items;
	if #list == 0 and SRF.Ess ~= nil then
		for _, d in ipairs(SRF.Ess.LIST) do
			if d.cosmic then list[#list + 1] = d.item; end
		end
	end
	return list;
end

-- "Destiny Life" for "Destiny Life Essence": the offering has to fit on a line.
local function short(item)
	local t = SRF.Ess.Title(item);
	return (string.gsub(t, " Essence$", ""));
end
A.Short = short;

-- "Glaze", "Undying", "Undying +2"
function A.LevelName(level)
	if level <= 9 then return SRF.Data.TIER_NAME[level] or ("tier " .. level); end
	return "Undying +" .. (level - 9);
end

-- Parts whose tier, counting the levels past Undying, is at least `level`.
function A.Count(npc, rec, level)
	local n = 0;
	for _, p in ipairs(SRF.Combat.Parts(npc, rec)) do
		local d = rec.parts[p.name];
		if p.tier + ((d ~= nil and d.over) or 0) >= level then n = n + 1; end
	end
	return n;
end

-- The star the next Ascension would give, or nil when none is open
-- (a vanilla law, a Great Shattering still ahead, or nine stars held).
function A.Next(npc, rec)
	if SRF.Reforge.PathOf(npc) == nil then return nil; end
	if SRF.Shattering.GATES[SRF.Combat.StageOf(npc)] ~= nil then return nil; end
	local star = (rec.stars or 0) + 1;
	if star > A.MAX then return nil; end
	return star;
end

-- What an offering would take from the stock.
-- Returns { { title, need, have, ok, pays = { { item, n } } } }, one entry for each line of the gate's offer.
function A.Offering(npc, gate)
	local E = SRF.Ess;
	cosmics();
	local out = {};
	for _, o in ipairs(gate.offer) do
		local line = { need = o.n, pays = {} };
		if o.item ~= nil then
			line.title = short(o.item);
			line.have = E.Count(npc, o.item);
			line.pays[1] = { item = o.item, n = o.n };
		else
			local any = A.ANY[o.any];
			local held = {};
			for _, item in ipairs(any.items) do
				local n = E.Count(npc, item);
				if n > 0 then held[#held + 1] = { item = item, n = n }; end
			end
			-- the kinds held in the greatest number go first: the scarce ones are kept
			table.sort(held, function(a, b)
				if a.n ~= b.n then return a.n > b.n; end
				return a.item < b.item;
			end);
			if o.distinct then
				line.title = "different " .. any.title .. "s";
				line.have = #held;
				for i = 1, math.min(o.n, #held) do line.pays[i] = { item = held[i].item, n = 1 }; end
			else
				line.title = any.title;
				line.have = 0;
				local left = o.n;
				for _, h in ipairs(held) do
					line.have = line.have + h.n;
					if left > 0 then
						local take = math.min(left, h.n);
						line.pays[#line.pays + 1] = { item = h.item, n = take };
						left = left - take;
					end
				end
			end
		end
		line.ok = line.have >= o.n;
		out[#out + 1] = line;
	end
	return out;
end

-- What is left of an offering when the body does not hold: half of each kind
-- (rounded down), and every second one of the kinds offered singly.
function A.Kept(pays)
	local out, single = {}, 0;
	for _, p in ipairs(pays or {}) do
		local n = math.floor(p.n / 2);
		if p.n == 1 then
			single = single + 1;
			if single % 2 == 1 then n = 1; end
		end
		if n > 0 then out[#out + 1] = { item = p.item, n = n }; end
	end
	return out;
end

-- "3 Destiny Life, 1 Tribulation"
function A.PaysText(pays)
	local bits = {};
	for _, p in ipairs(pays or {}) do bits[#bits + 1] = string.format("%d %s", p.n, short(p.item)); end
	return (#bits > 0) and table.concat(bits, ", ") or "nothing";
end

-- Odds that the body holds: those of a Great Shattering, and a tenth more for each failed attempt.
function A.Chance(npc, rec, gate, have)
	local c = SRF.Shattering.Chance(npc, rec, { atTier = { [gate.level] = have } }, { tier = gate.level, parts = SRF.Combat.Share(npc, gate.parts) });
	return SRF.Util.Clamp(c + A.RETRY * (rec.ascendFails or 0), 0.15, 0.95);
end

-- The checklist for the next Ascension, in the shape of Shattering.Readiness:
-- { star, gate, title, lines = { { text, ok } }, offering, ready, chance } or nil.
function A.Readiness(npc)
	local rec = SRF.Data.Rec(npc, true);
	local star = A.Next(npc, rec);
	if star == nil then return nil; end
	local gate = A.GATES[math.max(4, star)];
	local r = { ascension = true, star = star, gate = gate, title = (A.ORDINAL[star] or "") .. " Star Ascension", lines = {} };
	local have = A.Count(npc, rec, gate.level);
	r.have = have;
	-- the counts are those for a human body; a smaller body (a Yaoguai's) is asked for the same share of itself
	local need = SRF.Combat.Share(npc, gate.parts);
	r.need = need;
	r.lines[#r.lines + 1] = {
		text = string.format("%d parts reforged to %s or higher (%d / %d)", need, A.LevelName(gate.level), math.min(have, need), need),
		ok = have >= need,
	};
	if gate.deep ~= nil then
		local deep = A.Count(npc, rec, gate.deep.level);
		local needDeep = SRF.Combat.Share(npc, gate.deep.parts);
		r.lines[#r.lines + 1] = {
			text = string.format("%d of them at %s or higher (%d / %d)", needDeep, A.LevelName(gate.deep.level), math.min(deep, needDeep), needDeep),
			ok = deep >= needDeep,
		};
	end
	local open = 0;
	for _ in pairs(rec.open) do open = open + 1; end
	local vitOk = (rec.vit or 0) >= SRF.Data.VitMax(rec) * 0.5;
	r.lines[#r.lines + 1] = { text = string.format("No open injuries (%d open), Vitality at least half full", open), ok = (open == 0) and vitOk };
	r.offering = A.Offering(npc, gate);
	local bits, paid = {}, true;
	for _, line in ipairs(r.offering) do
		bits[#bits + 1] = string.format("%s %d/%d", line.title, math.min(line.have, 99), line.need);
		if not line.ok then paid = false; end
	end
	r.lines[#r.lines + 1] = { text = "Offering: " .. table.concat(bits, ", "), ok = paid };
	r.ready = true;
	for _, l in ipairs(r.lines) do
		if not l.ok then r.ready = false; end
	end
	r.chance = A.Chance(npc, rec, gate, have);
	return r;
end

local function ordered(rec)
	if rec.work ~= nil and rec.work.kind == "ascend" then return true; end
	for _, o in ipairs(rec.queue or {}) do
		if o.kind == "ascend" then return true; end
	end
	return false;
end

-- What ordering the Ascension would do. Returns the plan (for Work.Order) and the checklist.
function A.Plan(npc)
	local r = A.Readiness(npc);
	local plan = { ok = false, kind = "ascend", effects = {} };
	if r == nil then plan.why = "No Star Ascension is open to this character."; return plan, r; end
	local rec = SRF.Data.Rec(npc, true);
	local D = SRF.Data;
	plan.star, plan.level, plan.chance = r.star, r.star, r.chance;
	plan.seconds = SRF.Work.Seconds(npc, "ascend", 1, r.star);
	plan.pays = {};
	for _, line in ipairs(r.offering) do
		for _, p in ipairs(line.pays) do plan.pays[#plan.pays + 1] = p; end
	end
	plan.ok = r.ready;
	if not r.ready then
		for _, l in ipairs(r.lines) do
			if not l.ok then plan.why = "Not ready: " .. l.text .. "."; break; end
		end
	end
	if ordered(rec) then plan.ok = false; plan.why = "The Ascension is ordered already."; end

	local after = setmetatable({ stars = (rec.stars or 0) + 1 }, { __index = rec });
	local rungNow, rungAfter = D.Rung(rec), D.Rung(after);
	local e = plan.effects;
	e[#e + 1] = { string.format("The offering is taken now: %s.", A.PaysText(plan.pays)), "text" };
	e[#e + 1] = { string.format("If the body holds (%d%%): the %s Reforge Star.", math.floor(r.chance * 100 + 0.5), string.lower(A.ORDINAL[r.star] or "next")), "good" };
	if rungAfter > rungNow then
		e[#e + 1] = { string.format("Regeneration rung %d to %d: %s.", rungNow, rungAfter, D.RUNG_NAME[rungAfter]), "good" };
	else
		e[#e + 1] = { "The ladder has no further rung. The star still deepens the body.", "dim" };
	end
	e[#e + 1] = { string.format("Vitality pool %d to %d, and filled. Body Strength +1.5, True Qi +300, lifespan +30 years. Wildness -40.", D.VitMax(rec), D.VitMax(after)), "good" };
	local mode = (SRF.Settings and SRF.Settings.difficulty) or "standard";
	local harm = (mode == "forgiving") and "every part loses the progress toward its next tier"
		or ((mode == "merciless") and "parts are left shattered, years are lost, and it can kill" or "several parts are left shattered and years of life are lost");
	e[#e + 1] = { string.format("If it does not: %s. Left of the offering: %s. The next attempt is %d%% surer.", harm, A.PaysText(A.Kept(plan.pays)), math.floor(A.RETRY * 100 + 0.5)), "bad" };
	return plan, r;
end

-- Orders the Ascension. Returns true, or false and why.
function A.Order(npc)
	local plan = A.Plan(npc);
	return SRF.Work.Order(npc, plan);
end

-- The order is done: the body is broken and it holds, or it does not.
-- (Called by core/work.lua. `fixedRoll` is for tests.)
function A.Finish(npc, rec, o, fixedRoll)
	local D = SRF.Data;
	local star = (rec.stars or 0) + 1;
	local gate = A.GATES[SRF.Util.Clamp(star, 4, A.MAX)];
	local have = A.Count(npc, rec, gate.level);
	local chance = A.Chance(npc, rec, gate, have);
	local roll = fixedRoll or A.fixedRoll or math.random();
	A.fixedRoll = nil;
	local result = { ascension = true, noTier = true, title = (A.ORDINAL[star] or "") .. " Star Ascension", chance = chance, roll = roll, success = roll < chance,
		name = npc:GetName(), stage = SRF.Combat.StageOf(npc), starsBefore = rec.stars or 0, rungBefore = D.Rung(rec), tiers = {}, offering = o.pays or {} };
	local parts = SRF.Combat.Parts(npc, rec);
	for _, p in ipairs(parts) do result.tiers[p.name] = p.tier; end
	if result.success then
		rec.stars = star;
		rec.ascendFails = nil;
		rec.vit = D.VitMax(rec);
		rec.wild = math.max(0, (rec.wild or 0) - 40);
		pcall(function() npc.LuaHelper:AddModifier("SRF_Mod_ReforgeStar"); end);
		local L = rec.ledger;
		L.count = (L.count or 0) + 1;
		L.bySource.shattering = (L.bySource.shattering or 0) + 1;
		L.suffering = (L.suffering or 0) + 100 * #parts;
		L.shattered = (L.shattered or 0) + #parts;
		L.seq = (L.seq or 0) + 1;
		L.log[#L.log + 1] = { u = L.seq, d = D.Day(), p = "TheWholeBody", n = "Star Ascension", s = "shattering", m = "Blade", g = 9, v = 1, f = "", r = 0, t = nil };
		while #L.log > D.LEDGER_LOG_MAX do table.remove(L.log, 1); end
		result.stars = star;
		result.rung = D.Rung(rec);
		SRF.Core.Refresh();
	else
		rec.ascendFails = (rec.ascendFails or 0) + 1;
		local kept = A.Kept(o.pays);
		pcall(function()
			local bp = npc.PropertyMgr.Practice.BodyPracticeData;
			for _, p in ipairs(kept) do bp:AddQuenchingItem(p.item, p.n); end
		end);
		local f = SRF.Shattering.Fail(npc, rec);
		for k, v in pairs(f) do result[k] = v; end
		result.kept = kept;
		result.text = (result.text or "The body did not hold.") .. string.format(" Left of the offering: %s.", A.PaysText(kept));
	end
	rec.lastAscend = { star = star, success = result.success, pays = o.pays, day = D.Day() };
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play(result.success and "great_shattering" or "shattering_failed", npc, { tier = 9 }); end);
	end
	pcall(function()
		world:AddMsg(string.format("%s: %s %s", npc:GetName(), result.title, result.success and "completed. A Reforge Star is earned." or "failed."));
	end);
	if SRF.Ceremony ~= nil and SRF.Settings.cinematics ~= false and not result.died then
		SRF.Util.Try("Ceremony.Play", function() SRF.Ceremony.Play(npc, result); end);
	end
	A.last = result;
	return result;
end

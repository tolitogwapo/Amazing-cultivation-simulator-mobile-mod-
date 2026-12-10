-- Shatter & Reforge: what a healed break is worth.
SRF = SRF or {};
local R = SRF.Reforge or {};
SRF.Reforge = R;

SRF.Data = SRF.Data or {};
local Data = SRF.Data;

-- Laws added by this mod and the path each one stands for.
R.PATH_OF_GONG = {
	SRF_Gong_Asura = "Asura", SRF_Gong_Thunder = "Thunder", SRF_Gong_Bone = "Bone", SRF_Gong_Poison = "Poison",
	SRF_Gong_Furnace = "Furnace", SRF_Gong_Mountain = "Mountain", SRF_Gong_Nirvana = "Nirvana",
};

function R.PathOf(npc)
	local name = nil;
	pcall(function() name = npc.PropertyMgr.Practice.Gong.Name; end);
	return name and R.PATH_OF_GONG[name] or nil;
end

-- How much a path favours a given break.
function R.PathMult(path, o)
	if path == "Asura" then
		if o.src == "combat" then return 2.0; end
		if o.src == "sacrifice" then return 1.5; end
		return 0.8;
	elseif path == "Thunder" then
		return (o.mark == "Thunder") and 2.0 or 0.9;
	elseif path == "Bone" then
		if o.kind == "Bone" then return 2.0; end
		return 0.5;
	elseif path == "Poison" then
		return (o.mark == "Venom") and 2.0 or 0.9;
	elseif path == "Furnace" then
		if o.kind == "Organ" then return 2.0; end
		return (o.mark == "Furnace" or o.mark == "Flame") and 1.3 or 0.8;
	elseif path == "Mountain" then
		return (o.mark == "Weight") and 2.0 or 0.9;
	elseif path == "Nirvana" then
		return (o.mark == "Ash") and 3.0 or 0.7;
	end
	return 1.0;
end

-- The vanilla "Tempered" label a part trains (organs have their own).
local function baseLabel(npc, partName, kind)
	local label = Data.BASE_LABEL[kind];
	pcall(function()
		local def = npc.PropertyMgr.BodyData:GetPart(partName).def;
		local cacheName = def.BPQLabelBaseCache;
		if cacheName ~= nil and cacheName ~= "" and cacheName ~= "BaseCache" then
			local cache = PracticeMgr:GetBPLabelCacheDef(cacheName);
			if cache ~= nil and cache.Labels ~= nil and cache.Labels.Count > 0 then
				label = cache.Labels[0].Label;
			end
		end
	end);
	return label;
end

-- Shows the part's strongest mark as its mark label.
function R.SyncMark(bp, partName, part)
	local mark, n = Data.DominantMark(part);
	if mark == nil then return false; end
	local shown = part.shown;
	if shown ~= nil and shown.m == mark then
		if n > shown.n then
			bp:AddLabel(partName, Data.MarkLabel(mark), n - shown.n, false);
			shown.n = n;
			return true;
		end
		return false;
	end
	-- a different mark took over; adding a label of the same group replaces the old one
	bp:AddLabel(partName, Data.MarkLabel(mark), n, false);
	part.shown = { m = mark, n = n };
	return true;
end

-- What a healed break would be worth, without changing anything.
-- o = { part, kind, src, mark, grade }. Returns { gain, grade, gf, novelty, mult, tier, rp, tierAfter, rpAfter, over, overAfter }.
-- Award applies exactly this, so what the chart shows before a click is what happens.
function R.Estimate(npc, rec, o, sev)
	local part = rec.parts[o.part] or {};
	local tier = part.tier or 0;
	-- a blow that breaks the body counts, whoever threw it
	local grade = o.grade;
	if o.src == "combat" then
		if sev >= 1.0 then grade = math.max(grade, math.min(9, tier)); elseif sev >= 0.6 then grade = math.max(grade, math.min(9, tier - 1)); end
	end
	local diff = grade - tier;
	local gf = (diff <= -2) and 0.1 or SRF.Util.Clamp(0.7 + 0.15 * diff, 0.4, 2.2);
	local seen = part.seen ~= nil and part.seen[o.mark] or nil;
	local n = (seen ~= nil and grade <= seen.g) and seen.n or 0;
	local novelty = o.fresh and 1 or (1 / (1 + n / 4));
	local mult = R.PathMult(R.PathOf(npc), o) * ((SRF.Settings and SRF.Settings.gain) or 1);
	local gain = sev * gf * novelty * mult;
	local rp, t = (part.rp or 0) + gain, tier;
	while t < 9 and rp >= Data.TIER_NEED[t + 1] do
		rp = rp - Data.TIER_NEED[t + 1];
		t = t + 1;
	end
	-- past Undying the part keeps earning levels
	local over = part.over or 0;
	if t >= 9 then
		while rp >= Data.OverNeed(over) do
			rp = rp - Data.OverNeed(over);
			over = over + 1;
		end
	end
	return { gain = gain, grade = grade, gf = gf, novelty = novelty, mult = mult, tier = tier, rp = part.rp or 0, tierAfter = t, rpAfter = rp,
		over = part.over or 0, overAfter = over };
end

-- Called when a tracked injury has healed. Returns Reforge Points gained and
-- the part's tier afterwards.
function R.Award(npc, rec, o, sev)
	if not o.forge or sev <= 0 then return 0, nil; end
	if rec.enemy then return 0, nil; end        -- a challenger mends, but does not grow in the middle of a fight
	local bp = nil;
	pcall(function() bp = npc.PropertyMgr.Practice.BodyPracticeData; end);
	if bp == nil then return 0, nil; end
	local part = Data.Part(rec, o.part);
	local kind = o.kind;

	part.kind = kind;
	local est = R.Estimate(npc, rec, o, sev);
	local grade, gain = est.grade, est.gain;
	local seen = part.seen[o.mark];
	if seen == nil then seen = { g = 0, n = 0 }; part.seen[o.mark] = seen; end
	if grade > seen.g then seen.g = grade; seen.n = 0; end
	seen.n = seen.n + 1;

	part.rp = (part.rp or 0) + gain;
	part.breaks = (part.breaks or 0) + 1;
	local ups = 0;
	while part.tier < 9 and part.rp >= Data.TIER_NEED[part.tier + 1] do
		part.rp = part.rp - Data.TIER_NEED[part.tier + 1];
		part.tier = part.tier + 1;
		ups = ups + 1;
	end
	local overs = 0;
	if part.tier >= 9 then
		while part.rp >= Data.OverNeed(part.over or 0) do
			part.rp = part.rp - Data.OverNeed(part.over or 0);
			part.over = (part.over or 0) + 1;
			overs = overs + 1;
		end
	end

	-- vanilla tempering levels, so breaking stands in for essence grinding
	local base = math.floor(4 * sev * grade + 0.5);
	if base > 0 then
		pcall(function() bp:AddLabel(o.part, baseLabel(npc, o.part, kind), base, false); end);
	end
	if sev >= 0.25 then
		part.marks[o.mark] = math.min(9, (part.marks[o.mark] or 0) + 1);
		pcall(function() R.SyncMark(bp, o.part, part); end);
	end
	if ups > 0 then
		pcall(function() bp:AddLabel(o.part, Data.KIND_LABEL[kind], ups, false); end);
		if SRF.Combat ~= nil and SRF.Combat.InFight(npc) then
			pcall(function() npc.LuaHelper:AddModifier("SRF_Mod_FreshForged"); end);
		end
	end
	-- a new tier, or a level past Undying, is a new point for the part's group
	if (ups > 0 or overs > 0) and SRF.Func ~= nil then SRF.Util.Try("Func.Sync", function() SRF.Func.Sync(npc, rec); end); end

	if SRF.Core ~= nil and SRF.Core.Feedback ~= nil then
		SRF.Core.Feedback(npc, (ups > 0 or overs > 0) and "tier" or "heal", o, part, gain);
	end
	return gain, part.tier;
end

-- A lost part finished regrowing: the harshest break there is.
function R.AwardRegrown(npc, rec, partName, lost, kind)
	local o = { part = partName, kind = kind, forge = true, src = lost.src, mark = lost.mark, grade = lost.grade, peak = 1, u = lost.u };
	local gain, tier = R.Award(npc, rec, o, 1.5);
	local L = rec.ledger;
	for i = #L.log, 1, -1 do
		if L.log[i].u == lost.u then L.log[i].r = gain; L.log[i].t = tier; break; end
	end
	return gain, tier;
end

-- Asks the game to recheck the layer of every secret body the character's law
-- knows. Needed after labels were changed in bulk without the per-label update.
function R.RecheckBodies(npc)
	pcall(function()
		local pr = npc.PropertyMgr.Practice;
		local bp = pr.BodyPracticeData;
		local seen = {};
		local function recheck(name)
			if seen[name] then return; end
			seen[name] = true;
			local sp = bp:GetSuperPartData(name);
			if sp ~= nil then bp:UpdateSuperPartBaseValue(sp, false); end
		end
		for _, e in ipairs(SRF.Bodies.Law(npc)) do
			if e.name ~= nil then recheck(e.name); end
		end
	end);
end

-- Shatter & Reforge: injury tracking and the Ledger of Scars.
-- Every injury on a tracked character is followed from the moment it appears
-- to the moment it has healed. Opening one writes the ledger; closing one hands
-- it to Reforge.Award.
SRF = SRF or {};
local B = SRF.Breaks or {};
SRF.Breaks = B;

local XW = CS.XiaWorld;

B.ctx = nil;                   -- set by the mod while it inflicts an injury itself
B.lastHit = B.lastHit or {};   -- character id -> { t = time, from = attacker }
B.scanning = B.scanning or {};

local function clamp(v, lo, hi) return SRF.Util.Clamp(v, lo, hi); end

-- This mod's own injuries, where neither the label nor the name would tell.
B.OWN_MARK = {
	SRF_Dmg_StationWeight = "Weight", SRF_Dmg_StationBlade = "Blade", SRF_Dmg_StationSpirit = "Spirit", SRF_Dmg_StationFurnace = "Furnace",
	SRF_Dmg_StationAsh = "Ash", SRF_Dmg_FurnaceOverload = "Furnace", SRF_Dmg_FurnaceBacklash = "Furnace", SRF_Dmg_Burden = "Weight",
	SRF_Dmg_Immolate = "Ash",
};

-- Which tempering an injury counts as, from its label and its name.
function B.Classify(def)
	local own = B.OWN_MARK[tostring(def.Name)];
	if own ~= nil then return own; end
	local name = string.lower(tostring(def.Name));
	if string.find(name, "thunder", 1, true) then return "Thunder"; end
	if string.find(name, "frost", 1, true) or string.find(name, "cold", 1, true) or string.find(name, "freez", 1, true) then return "Frost"; end
	if string.find(name, "scald", 1, true) or string.find(name, "burn", 1, true) or string.find(name, "fire", 1, true) or string.find(name, "boil", 1, true) then return "Flame"; end
	if string.find(name, "poison", 1, true) or string.find(name, "venom", 1, true) or string.find(name, "corrosion", 1, true) or string.find(name, "infection", 1, true) then return "Venom"; end
	if string.find(name, "petrif", 1, true) or string.find(name, "weather", 1, true) then return "Weight"; end
	local L = XW.g_emDamageLable;
	local lab = def.Lable;
	if lab == L.Huo then return "Flame"; end
	if lab == L.Shui then return "Frost"; end
	if lab == L.Mu or lab == L.Poison then return "Venom"; end
	if lab == L.Tu then return "Weight"; end
	if lab == L.Ling or lab == L.Soul then return "Spirit"; end
	if lab == L.Dfood then return "Furnace"; end
	return "Blade";
end

-- Severity from how much of the part's integrity the injury took at its worst.
function B.Severity(peak)
	if peak < 0.05 then return 0, "scratch"; end
	if peak < 0.30 then return 0.25, "wound"; end
	if peak < 0.60 then return 0.6, "broken"; end
	return 1.0, "shattered";
end

local function isScar(def)
	return def.Lable == XW.g_emDamageLable.OldScar;
end

local function attackerOf(npc)
	local h = B.lastHit[npc.ID];
	if h ~= nil and (SRF.Sched.now - h.t) < 15 and h.from ~= nil then
		local ok, dead = pcall(function() return h.from:Equals(nil); end);
		if ok and not dead then return h.from; end
	end
	local from = nil;
	pcall(function()
		local id = npc.FightBody.TargetID;
		if id ~= nil and id > 0 then from = ThingMgr:FindThingByID(id); end
	end);
	return from;
end

-- Harshness 1-9 of whatever caused the injury.
function B.GradeOf(npc, src, from)
	if src == "combat" or src == "sparring" then
		local g = 2;
		pcall(function()
			if from ~= nil then
				if from.IsBoss then
					g = 9;
				elseif from.IsDisciple then
					g = clamp(math.ceil(from.PropertyMgr.Practice.LogicStage * 0.75), 1, 9);
				elseif from.IsEliteEnemy then
					g = 4;
				end
			end
		end);
		return (src == "sparring") and math.max(1, g - 2) or g;
	end
	if src == "tribulation" then
		local g = 6;
		pcall(function() g = clamp(4 + math.ceil(npc.PropertyMgr.Practice.LogicStage / 3), 5, 9); end);
		return g;
	end
	return 2;
end

local function inFight(npc)
	local f = false;
	pcall(function() f = npc.FightBody ~= nil and npc.FightBody.IsFighting; end);
	return f;
end

local function bump(tbl, key, by)
	tbl[key] = (tbl[key] or 0) + (by or 1);
end

-- A new injury appeared.
function B.OnOpen(npc, rec, d, quiet)
	local def = d.def;
	local part = d.Part;
	local kind = nil;
	local forge = false;
	pcall(function()
		kind = SRF.Data.KindName(part.def.Kind);
		forge = (kind ~= nil) and (part.def.CantPractice == 0) and tostring(def.Name) ~= "SRF_Dmg_FleshRiot";
	end);
	local ctx = B.ctx;
	local src, mark, grade, from = nil, nil, nil, nil;
	if ctx ~= nil then
		src, mark, grade = ctx.src, ctx.mark, ctx.grade;
	elseif inFight(npc) then
		src = "combat";
		from = attackerOf(npc);
	else
		local m = B.Classify(def);
		if m == "Thunder" then src = "tribulation";
		elseif m == "Furnace" then src = "hunger";
		elseif m == "Spirit" then src = "qi";
		else src = "other"; end
	end
	mark = mark or B.Classify(def);
	grade = grade or B.GradeOf(npc, src, from);
	local peak = d:GetValue();
	local L = rec.ledger;
	L.seq = (L.seq or 0) + 1;
	local o = {
		part = tostring(d.PartName), def = tostring(def.Name), prev = tostring(def.Previous or ""), next = tostring(def.Next or ""),
		kind = kind, forge = forge, src = src, mark = mark, grade = grade, peak = peak, u = L.seq,
	};
	rec.open[tostring(d.ID)] = o;
	if quiet then return o; end

	bump(L, "count");
	bump(L.bySource, src);
	bump(L.byPart, o.part);
	bump(L.byMark, mark);
	L.suffering = (L.suffering or 0) + peak * 100;
	local note = "";
	pcall(function() if d.From ~= nil then note = string.sub(tostring(d.From), 1, 40); end end);
	local entry = { u = o.u, d = SRF.Data.Day(), p = o.part, n = tostring(def.DisplayName), s = src, m = mark, g = grade, v = peak, f = note };
	L.log[#L.log + 1] = entry;
	while #L.log > SRF.Data.LEDGER_LOG_MAX do table.remove(L.log, 1); end

	if SRF.Core ~= nil and SRF.Core.Feedback ~= nil then
		SRF.Core.Feedback(npc, "open", o);
	end
	if SRF.Paths ~= nil and SRF.Paths.OnOpen ~= nil then
		SRF.Util.Try("Paths.OnOpen", function() SRF.Paths.OnOpen(npc, rec, o, d); end);
	end
	-- Tempering Guard may move a blow taken in a fight onto a part marked for it.
	if ctx == nil and src == "combat" and forge and SRF.Combat ~= nil then
		SRF.Util.Try("Combat.OnCombatInjury", function() SRF.Combat.OnCombatInjury(npc, rec, tostring(d.ID), o); end);
	end
	return o;
end

-- A tracked injury is gone: healed, or its part was restored.
function B.OnClose(npc, rec, o)
	local sev, band = B.Severity(o.peak);
	local L = rec.ledger;
	if band == "broken" then bump(L, "broken"); end
	if band == "shattered" then bump(L, "shattered"); end
	local gain, tier = 0, nil;
	if SRF.Reforge ~= nil then
		gain, tier = SRF.Reforge.Award(npc, rec, o, sev);
	end
	for i = #L.log, 1, -1 do
		local e = L.log[i];
		if e.u == o.u then
			e.v = o.peak; e.r = gain; e.t = tier;
			break;
		end
	end
end

-- Compares the live injuries of a character with what is being tracked.
function B.Scan(npc, rec)
	local id = npc.ID;
	if B.scanning[id] then return; end
	B.scanning[id] = true;
	local ok, err = xpcall(function()
		local bd = npc.PropertyMgr.BodyData;
		local live, fresh = {}, {};
		SRF.Util.EachDict(bd.m_DamageID, function(did, d)
			if d.IsVaild and not isScar(d.def) then
				local key = tostring(did);
				live[key] = d;
				local o = rec.open[key];
				if o == nil then
					fresh[#fresh + 1] = d;
				else
					local v = d:GetValue();
					if v > o.peak then
						rec.ledger.suffering = (rec.ledger.suffering or 0) + (v - o.peak) * 100;
						o.peak = v;
					end
				end
			end
		end);

		-- After a load the ids may not line up; match by part and injury instead.
		if rec.resync then
			rec.resync = nil;
			local old = rec.open;
			rec.open = {};
			for _, d in ipairs(fresh) do
				local found = nil;
				for key, o in pairs(old) do
					if o.part == tostring(d.PartName) and o.def == tostring(d.def.Name) then found = key; break; end
				end
				if found ~= nil then
					rec.open[tostring(d.ID)] = old[found];
					old[found] = nil;
				else
					B.OnOpen(npc, rec, d, true);
				end
			end
			for key, d in pairs(live) do
				if rec.open[key] == nil and old[key] ~= nil then rec.open[key] = old[key]; end
			end
			return;
		end

		local closed = {};
		for key, o in pairs(rec.open) do
			if live[key] == nil then closed[#closed + 1] = { key = key, o = o }; end
		end
		-- An injury that improved or worsened into its neighbouring stage is the
		-- same injury, not a new one.
		for _, c in ipairs(closed) do
			for i, d in ipairs(fresh) do
				local dn = tostring(d.def.Name);
				if tostring(d.PartName) == c.o.part and (dn == c.o.prev or dn == c.o.next) then
					c.o.def = dn;
					c.o.prev = tostring(d.def.Previous or "");
					c.o.next = tostring(d.def.Next or "");
					local v = d:GetValue();
					if v > c.o.peak then c.o.peak = v; end
					rec.open[tostring(d.ID)] = c.o;
					c.moved = true;
					table.remove(fresh, i);
					break;
				end
			end
		end
		for _, c in ipairs(closed) do
			rec.open[c.key] = nil;
			if not c.moved then B.OnClose(npc, rec, c.o); end
		end
		for _, d in ipairs(fresh) do
			B.OnOpen(npc, rec, d);
		end
	end, debug.traceback);
	B.scanning[id] = nil;
	if not ok then SRF.Util.Log("Breaks.Scan error: %s", tostring(err)); end
end

-- The mod injures a character itself (self-break, station, sacrifice ...).
-- ctx = { src =, mark =, grade = }. Returns the injury or nil.
function B.Inflict(npc, partName, defName, progress, ctx)
	local dmg = nil;
	B.ctx = ctx;
	local ok, err = pcall(function()
		dmg = npc.PropertyMgr.BodyData:AddDamage(partName, defName, progress, false, false, 0, 0);
	end);
	B.ctx = nil;
	if not ok then SRF.Util.Log("Breaks.Inflict error: %s", tostring(err)); end
	-- make sure it is recorded even if the health event did not reach us
	local rec = SRF.Data.Rec(npc, true);
	B.ctx = ctx;
	B.Scan(npc, rec);
	B.ctx = nil;
	return dmg;
end

-- A part was cut away (only ever by an explicit act for body cultivators).
function B.OnCut(npc, rec, partName)
	local L = rec.ledger;
	bump(L, "lost");
	local p = SRF.Data.Part(rec, partName);
	local ctx = B.ctx or {};
	p.lost = { src = ctx.src or (inFight(npc) and "combat" or "other"), mark = ctx.mark or "Blade", grade = ctx.grade or B.GradeOf(npc, inFight(npc) and "combat" or "other", attackerOf(npc)), prog = 0 };
	L.suffering = (L.suffering or 0) + 100;
	L.seq = (L.seq or 0) + 1;
	p.lost.u = L.seq;
	bump(L, "count");
	bump(L.bySource, p.lost.src);
	bump(L.byPart, partName);
	bump(L.byMark, p.lost.mark);
	local disp = partName;
	pcall(function() disp = npc.PropertyMgr.BodyData:GetPart(partName).def.DisplayName; end);
	L.log[#L.log + 1] = { u = p.lost.u, d = SRF.Data.Day(), p = partName, n = "Lost", s = p.lost.src, m = p.lost.mark, g = p.lost.grade, v = 1, f = "" };
	while #L.log > SRF.Data.LEDGER_LOG_MAX do table.remove(L.log, 1); end
end

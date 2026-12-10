-- Shatter & Reforge: Wildness.
-- A body that regrows faster than its owner can control starts to grow on its
-- own account. The gauge (0-100) rises while healing outruns control and sinks
-- when it does not. At 30 and at 60 a part mutates; at 100 flesh riots.
SRF = SRF or {};
local Wd = SRF.Wild or {};
SRF.Wild = Wd;

local XW = CS.XiaWorld;
Wd.LABELS = { "Sinew", "Hide", "Spurs", "Marrow", "Pulse", "Knot" };
Wd.GAIN = 12;       -- gauge per unit of integrity healed beyond control
Wd.WOUNDS = 3;      -- wounds healing at once that a body with no star keeps in hand
Wd.PER_STAR = 0.5;  -- and how many more for each Reforge Star
Wd.DECAY = 0.12;    -- gauge lost per second while healing is under control
Wd.MAX_MUTATIONS = 6;
Wd.RIOT = "SRF_Dmg_FleshRiot";

-- How much healing per second (in parts restored) this character can keep in hand.
-- It is measured in wounds: `one` is what a single wound restores in a second at
-- this character's own pace, so a faster body is not punished for being faster.
function Wd.Control(npc, rec, one)
	if one == nil then
		local D = SRF.Data;
		one = (D.RUNG_RATE[D.Rung(rec)] - D.RUNG_RATE[0]) * 0.9;
	end
	local c = (Wd.WOUNDS + Wd.PER_STAR * (rec.stars or 0)) * one;
	pcall(function()
		local lv = tonumber(npc.Needs:GetNeedLevel(XW.g_emNeedType.MindState)) or 2;
		c = c * (1 + (lv - 2) * 0.1);
	end);
	c = c * (1 + SRF.Func.Get(rec, "control"));
	return math.max(0.01, c);
end

local function mutations(rec)
	local n = 0;
	for _, p in pairs(rec.parts) do
		if p.wild ~= nil then n = n + 1; end
	end
	return n;
end

-- Gives one part an unstable mutation. Returns the label key or nil.
function Wd.Mutate(npc, rec, partName)
	if mutations(rec) >= Wd.MAX_MUTATIONS then return nil; end
	local Cm = SRF.Combat;
	local info = partName and Cm.PartInfo(npc, rec, partName) or nil;
	if info == nil or (rec.parts[partName] and rec.parts[partName].wild) then
		local pool = {};
		for _, p in ipairs(Cm.Parts(npc, rec)) do
			if not (rec.parts[p.name] and rec.parts[p.name].wild) then pool[#pool + 1] = p; end
		end
		if #pool == 0 then return nil; end
		info = pool[math.random(1, #pool)];
	end
	local key = Wd.LABELS[math.random(1, #Wd.LABELS)];
	local ok = pcall(function() npc.PropertyMgr.Practice.BodyPracticeData:AddLabel(info.name, "SRF_Label_Wild_" .. key, 1, false); end);
	if not ok then return nil; end
	SRF.Data.Part(rec, info.name).wild = key;
	pcall(function()
		local title = info.name;
		pcall(function() title = tostring(npc.PropertyMgr.BodyData:GetPart(info.name).def.DisplayName); end);
		world:AddMsg(string.format("%s: the %s grew back wrong. Wildness has left a mutation.", npc:GetName(), title));
	end);
	return key, info.name;
end

-- Flesh that keeps growing: an injury the body will not heal by itself.
function Wd.Riot(npc, rec)
	local Cm = SRF.Combat;
	local part = Cm.PickPart(npc, rec, "Flesh", 0.5);
	if part == nil then return nil; end
	local d = SRF.Breaks.Inflict(npc, part.name, Wd.RIOT, 0.5 + math.random() * 0.4, { src = "other", mark = "Furnace", grade = 1 });
	if d == nil then return nil; end
	rec.wild = 50;
	rec.wildStep = 1;
	pcall(function()
		local title = part.name;
		pcall(function() title = tostring(npc.PropertyMgr.BodyData:GetPart(part.name).def.DisplayName); end);
		world:AddMsg(string.format("%s: Flesh Riot in the %s. It will not heal by itself: cut the part away (Harvest), or Seal it and wait.", npc:GetName(), title));
	end);
	return part.name;
end

-- Called by the regeneration engine every tick with what it restored.
function Wd.Feed(npc, rec, healed, dt, lastPart, one)
	if dt <= 0 then return; end
	local wild = rec.wild or 0;
	local rate = healed / dt;
	local c = Wd.Control(npc, rec, one);
	if rate > c then
		wild = math.min(100, wild + (rate - c) * Wd.GAIN * dt);
	else
		wild = math.max(0, wild - Wd.DECAY * (1 + SRF.Func.Get(rec, "sink")) * dt);
	end
	rec.wild = wild;
	-- thresholds fire once on the way up, and re-arm once the gauge has sunk well below them
	local step = rec.wildStep or 0;
	if wild < 15 then step = 0; elseif wild < 45 and step > 1 then step = 1; end
	if step < 1 and wild >= 30 then
		step = 1;
		Wd.Mutate(npc, rec, lastPart);
	elseif step < 2 and wild >= 60 then
		step = 2;
		Wd.Mutate(npc, rec, lastPart);
	end
	rec.wildStep = step;
	if wild >= 100 then Wd.Riot(npc, rec); end
end

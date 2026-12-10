-- Shatter & Reforge: which definition of a secret body a character uses, and
-- handing out the secret bodies of a law.
--
-- The game lets a body learn a secret body only when it has every part the
-- secret body names, and its own windows then take every part for granted.
-- A Yaoguai's body is not a human's (a snake has 23 parts to a human's 65,
-- and no limbs), so for each secret body it could not learn there is a
-- definition of its own, made of parts that body does have
-- (SRF.BodyVariants, written by Source/Tools/gen_content.py). Everything else
-- in the mod names a secret body by its human definition and asks here which
-- one this character really carries.
SRF = SRF or {};
local Bd = SRF.Bodies or {};
SRF.Bodies = Bd;

Bd.RETRY = 20;              -- game seconds before a refused secret body is tried again
Bd.refused = Bd.refused or {};

local function bpOf(npc) return npc.PropertyMgr.Practice.BodyPracticeData; end

-- "SRF_SP_Bone_Crown_Y2" is a Yaoguai definition of "SRF_SP_Bone_Crown".
function Bd.Base(name)
	return (string.gsub(tostring(name), "_Y%d+$", ""));
end

-- The names of all the parts of this body, those cut off included.
function Bd.PartSet(npc)
	local set = {};
	pcall(function()
		local bd = npc.PropertyMgr.BodyData;
		SRF.Util.EachDict(bd.m_mapName2Part, function(name, p) set[tostring(name)] = true; end);
		SRF.Util.EachList(bd.RemovedParts, function(p) set[tostring(p.def.Name)] = true; end);
	end);
	return set;
end

-- Does this body have every part the definition names?
function Bd.Fits(npc, defName, set)
	local ok = false;
	pcall(function()
		local def = PracticeMgr:GetBPSuperPartDef(defName);
		if def == nil then return; end
		ok = true;
		if def.Parts == nil then return; end
		set = set or Bd.PartSet(npc);
		SRF.Util.EachList(def.Parts, function(pd)
			if not set[tostring(pd.Name)] then ok = false; end
		end);
	end);
	return ok;
end

-- The definition of a secret body this character carries or would learn:
-- the one it knows already, else its body's own, else the human one.
-- nil when its body has no use for that secret body at all.
function Bd.Name(npc, name)
	local base = Bd.Base(name);
	local found = nil;
	local variants = SRF.BodyVariants ~= nil and SRF.BodyVariants[base] or nil;
	pcall(function()
		local bp = bpOf(npc);
		if bp:GetSuperPartData(base) ~= nil then found = base; return; end
		if variants == nil then return; end
		for _, v in pairs(variants) do
			if bp:GetSuperPartData(v) ~= nil then found = v; return; end
		end
	end);
	if found ~= nil then return found; end
	if variants ~= nil then
		local body = nil;
		pcall(function() body = tostring(npc.Race.Body); end);
		if body ~= nil and variants[body] ~= nil then return variants[body]; end
	end
	local set = Bd.PartSet(npc);
	if Bd.Fits(npc, base, set) then return base; end
	-- a body this mod was not written for: any definition all of whose parts it has
	if variants ~= nil then
		local names = {};
		for _, v in pairs(variants) do names[#names + 1] = v; end
		table.sort(names);
		for _, v in ipairs(names) do
			if Bd.Fits(npc, v, set) then return v; end
		end
	end
	return nil;
end

-- The secret body, as this character knows it (nil when it does not).
function Bd.Data(npc, name)
	local sp = nil;
	pcall(function()
		local bp = bpOf(npc);
		sp = bp:GetSuperPartData(name);
		if sp ~= nil then return; end
		local eff = Bd.Name(npc, name);
		if eff ~= nil and eff ~= name then sp = bp:GetSuperPartData(eff); end
	end);
	return sp;
end

-- The secret bodies of the character's law, in the order they are gained:
-- { { base, name, neck, due } }. `name` is the definition this character uses
-- (nil when its body has no use for the secret body), `neck` the breakthrough
-- that hands it out (nil = with the law), `due` whether it should be known by now.
function Bd.Law(npc)
	local out = {};
	pcall(function()
		local pr = npc.PropertyMgr.Practice;
		local gong = pr.Gong;
		if gong == nil then return; end
		local seen = {};
		local function add(base, neck, due)
			base = tostring(base);
			if seen[base] then return; end
			seen[base] = true;
			out[#out + 1] = { base = base, name = Bd.Name(npc, base), neck = neck, due = due };
		end
		local law = SRF.LawBodies ~= nil and SRF.LawBodies[tostring(gong.Name)] or nil;
		if law ~= nil then
			for _, n in ipairs(law.start) do add(n, nil, true); end
		end
		if gong.SuperParts ~= nil then SRF.Util.EachList(gong.SuperParts, function(n) add(n, nil, true); end); end
		local stage = SRF.Combat.StageOf(npc);
		local at = 0;
		SRF.Util.EachList(gong.Stages, function(st)
			at = at + 1;
			if st.Necks == nil then return; end
			local passed = (law ~= nil) and (stage > at);
			SRF.Util.EachList(st.Necks, function(neck)
				if neck.SuperParts == nil then return; end
				SRF.Util.EachList(neck.SuperParts, function(n) add(n, tostring(neck.DisplayName), passed); end);
			end);
		end);
	end);
	return out;
end

-- Gives a character on one of this mod's laws every secret body it should
-- know by now, each in the definition its body can carry. Returns how many
-- were given. (The law's XML lists none to start with, so that the game does
-- not refuse a Yaoguai one by one in a row of messages.)
function Bd.Ensure(npc)
	if SRF.Reforge.PathOf(npc) == nil then return 0; end
	local given = 0;
	local now = SRF.Combat.Now();
	for _, e in ipairs(Bd.Law(npc)) do
		if e.due and e.name ~= nil then
			pcall(function()
				local bp = bpOf(npc);
				if bp:GetSuperPartData(e.name) ~= nil then return; end
				local key = tostring(npc.ID) .. ":" .. e.name;
				if Bd.refused[key] ~= nil and now - Bd.refused[key] < Bd.RETRY and now >= Bd.refused[key] then return; end
				-- the game answers with a text when it refuses (a part is cut off just now)
				local why = bp:UnLockSuperPart(e.name, false);
				if bp:GetSuperPartData(e.name) ~= nil then
					given = given + 1;
					Bd.refused[key] = nil;
				else
					Bd.refused[key] = now;
					Bd.lastRefusal = tostring(why);
				end
			end);
		end
	end
	return given;
end

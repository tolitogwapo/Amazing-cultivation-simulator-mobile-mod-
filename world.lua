-- Shatter & Reforge: what the world sends to a sect that walks the body path.
--   Challengers: body cultivators of the seven paths who come to test the
--     sect's bodies. Only a sect that has a body cultivator of its own draws them.
--   The scarred peddler: a wanderer who carries the manuals of the laws the
--     sect does not have. The first one is a gift; this is how a save that was
--     started before the mod, or without an inheritance, comes by a path.
SRF = SRF or {};
local W = SRF.World or {};
SRF.World = W;

local XW = CS.XiaWorld;

-- Days between two challenges, by the setting.
W.FOE_GAP = { off = 0, rare = 24, normal = 12, often = 6 };
W.FIRST_FOE = 10;              -- days after the sect's first body cultivator before anyone comes
W.PEDDLER_FIRST = 2;           -- days into a save without a path before the peddler first passes
W.PEDDLER_GAP = 20;
W.PRICE = 150;                 -- spirit stones for a manual, plus PRICE_STEP for every path the sect already has
W.PRICE_STEP = 75;
W.STONE = "Item_LingStone";

local function state()
	local root = SRF.Data.Root();
	root.world = root.world or {};
	return root.world;
end

local function lawName(gong)
	local name = gong;
	pcall(function() name = tostring(PracticeMgr:GetGongDef(gong).DisplayName); end);
	return name;
end

-- The player's body cultivators: how many, the highest stage among them, and
-- the highest average Reforge tier of one body.
local function sectBodies()
	local n, top, best = 0, 1, 0;
	for id, npc in pairs(SRF.Core.tracked) do
		if not SRF.Foes.Is(npc) then
			n = n + 1;
			top = math.max(top, SRF.Combat.StageOf(npc));
			local rec = SRF.Data.Rec(npc, true);
			local parts = SRF.Combat.Parts(npc, rec);
			local sum = 0;
			for _, p in ipairs(parts) do sum = sum + p.tier; end
			if #parts > 0 then best = math.max(best, sum / #parts); end
		end
	end
	return n, top, best;
end
W.SectBodies = sectBodies;

-- The sect's strongest body: the record whose three totals (Tank, Regen, Damage) weigh the most.
local function bestBody()
	local best, bw = nil, -1;
	for id, npc in pairs(SRF.Core.tracked) do
		if not SRF.Foes.Is(npc) then
			local rec = SRF.Data.Rec(npc, true);
			local a = rec.axis;
			local w = (a ~= nil) and (a.tank + a.regen + a.dmg) or 0;
			if w > bw then best, bw = rec, w; end
		end
	end
	return best;
end
W.BestBody = bestBody;
-- how much of the best body's weight a challenger is built to, by difficulty, and how many stars they stay behind
W.KEEP_UP = { forgiving = 0.8, standard = 0.95, merciless = 1.1 };
W.STARS_BEHIND = { forgiving = 2, standard = 1, merciless = 0 };

-- What a challenger sent today should weigh: { tank, regen, dmg, stars }, or nil when the sect has no body yet.
function W.Goal()
	local b = bestBody();
	if b == nil or b.axis == nil then return nil; end
	local mode = SRF.Settings.difficulty or "standard";
	local k = W.KEEP_UP[mode] or 0.95;
	return { tank = b.axis.tank * k, regen = b.axis.regen * k, dmg = b.axis.dmg * k, stars = math.max(0, (b.stars or 0) - (W.STARS_BEHIND[mode] or 1)) };
end

local function anchor()
	local list = SRF.Util.PlayerNpcs();
	return list[1];
end

--------------------------------------------------------------------------
-- Challengers
--------------------------------------------------------------------------

-- Sends `count` challengers of one path. Everything may be given (tests); what
-- is not is chosen from the state of the sect. Returns the characters.
function W.Challenge(path, stage, count, tier, goal)
	local F = SRF.Foes;
	local _, top, best = sectBodies();
	-- and they keep up with what the sect has devoured: veins, and stars past the third
	if goal == nil then goal = W.Goal(); end
	path = path or F.PATHS[math.random(1, #F.PATHS)];
	stage = stage or SRF.Util.Clamp(top - ((math.random() < 0.5) and 1 or 0), 1, 4);
	-- a challenger is built like the sect's best body: a little under it, half a tier under on Forgiving,
	-- half a tier over on Merciless, and never beyond what their stage allows
	if tier == nil then
		local lean = (SRF.Settings.difficulty == "forgiving") and -0.5 or ((SRF.Settings.difficulty == "merciless") and 0.5 or 0);
		tier = SRF.Util.Clamp(best * 0.9 + lean, 0.2, F.TIER[stage] + 1);
	end
	if count == nil then
		count = 1;
		if SRF.Data.Day() > 60 and math.random() < 0.5 then count = count + 1; end
		if SRF.Settings.difficulty == "merciless" then count = count + 1; end
	end
	local key = nil;
	pcall(function()
		local dirs = { g_emThingDir.Up, g_emThingDir.Down, g_emThingDir.Left, g_emThingDir.Right };
		key = Map:GetRandomSideKey(dirs[math.random(1, #dirs)]);
	end);
	if key == nil or key <= 0 then
		local a = anchor();
		if a == nil then return {}; end
		key = a.Key;
	end
	local out = {};
	for i = 1, count do
		local npc = F.Spawn(path, stage, key, 30, tier, goal);
		if npc ~= nil then out[#out + 1] = npc; end
	end
	if #out > 0 then
		local law = lawName(F.GONG[path]);
		pcall(function()
			if #out == 1 then
				world:AddMsg(string.format("A challenger has come: %s, a walker of the %s. They want to know what the sect's bodies are made of.", out[1]:GetName(), law));
			else
				world:AddMsg(string.format("Challengers have come: %d walkers of the %s. They want to know what the sect's bodies are made of.", #out, law));
			end
		end);
	end
	return out;
end

--------------------------------------------------------------------------
-- The scarred peddler
--------------------------------------------------------------------------

-- This mod's laws the sect has not unlocked.
function W.Locked()
	local out = {};
	for _, path in ipairs(SRF.Foes.PATHS) do
		local gong = SRF.Foes.GONG[path];
		local unlocked = false;
		pcall(function() unlocked = WorldLua:IsGongUnLocked(gong); end);
		if not unlocked then out[#out + 1] = path; end
	end
	return out;
end

function W.Stones()
	local n = 0;
	pcall(function() n = n + Map:GetSpaceRingItemCount(W.STONE); end);
	pcall(function()
		SRF.Util.EachList(Map.Things:GetNameItemList(W.STONE), function(id)
			local item = ThingMgr:FindThingByID(id);
			if item ~= nil and item.AtG then n = n + item.FreeCount; end
		end);
	end);
	return n;
end

function W.GiveManual(path)
	local a = anchor();
	if a == nil then return false; end
	local ok = false;
	pcall(function()
		local item = ThingMgr:AddItemThing(0, "SRF_Item_Manual_" .. path, nil);
		if item ~= nil then Map:DropItem(item, a.Key, true, true, false, true); ok = true; end
	end);
	return ok;
end

-- Shows the peddler's offer. Returns true when it was shown.
function W.Peddler()
	local locked = W.Locked();
	if #locked == 0 then return false; end
	local st = state();
	local first = not st.peddled;
	local price = first and 0 or (W.PRICE + W.PRICE_STEP * (#SRF.Foes.PATHS - #locked));
	-- two of the manuals they carry, chosen at random
	local offer = {};
	for i = 1, math.min(2, #locked) do
		offer[i] = table.remove(locked, math.random(1, #locked));
	end
	local options = {};
	for i, path in ipairs(offer) do
		local law = lawName(SRF.Foes.GONG[path]);
		local role = SRF.Paths.ROLE[path];
		options[i] = first and string.format("Take the %s (%s)", law, role.style) or string.format("Buy the %s (%s): %d spirit stones", law, role.style, price);
	end
	options[#options + 1] = "Send them on their way";
	local text = "A wanderer stops at the gate, scarred from scalp to heel, with a bundle of scrolls on their back. They look the disciples over the way a smith looks at ore.\n\n"
		.. "\"Body laws. No Qi, no artifacts, no pills: you break, you grow back harder. I carry what I could not walk myself.\"\n\n"
		.. (first and "\"The first costs you nothing. Somebody gave me mine.\"" or string.format("\"%d spirit stones. Ink is not free.\"", price));
	WorldLua:ShowStoryBox(text, "The Scarred Peddler", options, function(index)
		local path = offer[index + 1];
		st.nextPeddler = SRF.Data.Day() + W.PEDDLER_GAP;
		if path == nil then
			return "The wanderer shoulders the bundle and goes. They will pass this way again.";
		end
		if price > 0 then
			if W.Stones() < price then
				return string.format("The sect does not have %d spirit stones to hand. The wanderer shrugs. \"Next time, then.\"", price);
			end
			pcall(function() Map:CostItemInMap(W.STONE, price); end);
		end
		if not W.GiveManual(path) then return "Something went wrong; the scroll could not be left."; end
		st.peddled = true;
		return string.format("The scroll is left on the ground: the %s. Have a disciple read it (select the scroll) to open the law for the sect.", lawName(SRF.Foes.GONG[path]));
	end);
	return true;
end

--------------------------------------------------------------------------
-- The calendar
--------------------------------------------------------------------------

-- Looked at once every few game seconds by the core.
function W.Tick()
	local st = state();
	local day = SRF.Data.Day();
	local S = SRF.Settings;

	-- challengers
	local gap = W.FOE_GAP[S.foes or "normal"] or 0;
	if gap > 0 then
		local bodies = sectBodies();
		if bodies > 0 then
			if st.nextFoe == nil then st.nextFoe = day + W.FIRST_FOE; end
			if day >= st.nextFoe then
				st.nextFoe = day + gap + math.random(0, math.floor(gap / 3));
				SRF.Util.Try("World.Challenge", function() W.Challenge(); end);
			end
		end
	end

	-- the peddler
	if S.peddler ~= false then
		if st.nextPeddler == nil then st.nextPeddler = day + W.PEDDLER_FIRST; end
		if day >= st.nextPeddler and not (SRF.Start ~= nil and SRF.Start.Busy ~= nil and SRF.Start.Busy()) then
			local shown = false;
			SRF.Util.Try("World.Peddler", function() shown = W.Peddler(); end);
			-- nothing left to sell: look again much later (a law may be lost with a new game plus)
			if not shown then st.nextPeddler = day + W.PEDDLER_GAP; end
		end
	end
end

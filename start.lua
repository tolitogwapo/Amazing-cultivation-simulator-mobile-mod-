-- Shatter & Reforge: starting on a path.
-- An inheritance chosen at character creation unlocks one of this mod's laws
-- for the sect. On the first days of that game the mod asks who will walk the
-- path, makes that character a body cultivator at once and plays the First
-- Shattering, so the start is a body cultivator's start from day one.
SRF = SRF or {};
local S = SRF.Start or {};
SRF.Start = S;

local XW = CS.XiaWorld;
S.LAST_DAY = 5;          -- the offer is only made this early in a game
S.BLOCKING = { Wnd_StorySelect = true, Wnd_TalkPanel = true, Wnd_SelectGongs2 = true, Wnd_Message = true, Wnd_NpcGentrate = true };
S.STARTER_ESSENCE = 30;  -- life essence handed to the first disciple

-- This mod's laws that the sect has unlocked and nobody practises yet.
function S.OpenLaws()
	local out = {};
	local practised = {};
	for _, npc in ipairs(SRF.Util.PlayerNpcs()) do
		pcall(function()
			local g = npc.PropertyMgr.Practice.Gong;
			if g ~= nil then practised[tostring(g.Name)] = true; end
		end);
	end
	for gong, path in pairs(SRF.Reforge.PATH_OF_GONG) do
		local unlocked = false;
		pcall(function() unlocked = WorldLua:IsGongUnLocked(gong); end);
		if unlocked and not practised[gong] and PracticeMgr:GetGongDef(gong) ~= nil then
			out[#out + 1] = gong;
		end
	end
	table.sort(out);
	return out;
end

-- Outer disciples who could take the first step.
function S.Candidates()
	local out = {};
	for _, npc in ipairs(SRF.Util.PlayerNpcs()) do
		local ok = false;
		pcall(function()
			ok = (not npc.IsDisciple) and (not npc.IsDeath) and npc.Race.RaceType == XW.g_emNpcRaceType.Wisdom
				and not npc.IsPuppet and not npc.IsZombie;
		end);
		if ok then out[#out + 1] = npc; end
	end
	return out;
end

local function busy()
	local root = CS.FairyGUI.GRoot.inst;
	for i = 0, root.numChildren - 1 do
		local c = root:GetChildAt(i);
		if c.visible and S.BLOCKING[c:GetType().Name] then return true; end
	end
	return false;
end

S.Busy = busy;

local function notices()
	local set = {};
	local root = CS.FairyGUI.GRoot.inst;
	for i = 0, root.numChildren - 1 do
		local c = root:GetChildAt(i);
		if c.visible and c:GetType().Name == "Wnd_Message" then set[c] = true; end
	end
	return set;
end

-- Makes one character the sect's first walker of a path.
function S.Initiate(npc, gong)
	-- Taking a body law raises one notice per secret body, method and stance
	-- gained; the story box already says what happened, so those are closed.
	local before = notices();
	npc.PropertyMgr.Practice:Up2Disciple(gong, 0);
	for c in pairs(notices()) do
		if not before[c] then pcall(function() c:Hide(); end); end
	end
	local rec = SRF.Data.Rec(npc, true);
	rec.vit = SRF.Data.VitMax(rec);
	pcall(function() npc.PropertyMgr.Practice.BodyPracticeData:AddQuenchingItem("Item_BodyPractice_ShengMingLv1", S.STARTER_ESSENCE); end);
	SRF.Core.Refresh();
	-- The First Shattering: two bones, by the character's own hand.
	SRF.Sched.After(1.2, function()
		SRF.Util.Try("FirstShattering", function()
			SRF.Combat.ShatterSelf(npc, nil, true);
			SRF.Sched.After(0.7, function() SRF.Util.Try("FirstShattering2", function() SRF.Combat.ShatterSelf(npc, nil, true); end); end, "first shattering");
		end);
	end, "first shattering");
	return true;
end

-- Unlocked laws without a walker that the player has not been asked about yet.
function S.Pending()
	local root = SRF.Data.Root();
	local out = {};
	for _, g in ipairs(S.OpenLaws()) do
		if not (root.offered and root.offered[g]) then out[#out + 1] = g; end
	end
	return out;
end

-- Asks who walks the path. Returns true when the question was shown.
-- `gong` names the law (tests); otherwise the first pending one.
function S.Offer(gong)
	local root = SRF.Data.Root();
	local who = S.Candidates();
	gong = gong or S.Pending()[1];
	if gong == nil or #who == 0 then return false; end
	local def = PracticeMgr:GetGongDef(gong);
	local law = tostring(def.DisplayName);
	local options = {};
	local shown = {};
	for i = 1, math.min(#who, 7) do
		shown[i] = who[i];
		options[i] = who[i]:GetName();
	end
	options[#options + 1] = "Decide later";
	local text = string.format(
		"The inheritance is opened for the first time. %s is a law without Qi, without artifacts, pills or talismans: only a body that is broken, and grows back harder each time.\n\nSomeone must take the first step while the sect is young. From that moment they will never circulate Qi; they will break their own bones tonight.\n\nWho walks the path?", law);
	WorldLua:ShowStoryBox(text, "The Path of the Body", options, function(index)
		-- the game numbers the answers from 0
		local npc = shown[index + 1];
		root.offered = root.offered or {};
		root.offered[gong] = true;
		if npc == nil then
			return "The scroll is rolled up again. The law stays in the sect's library; any outer disciple can be promoted onto it later, the usual way.";
		end
		local ok = SRF.Util.Try("Start.Initiate", function() S.Initiate(npc, gong); end);
		if not ok then return "Something went wrong; the law stays unlocked for the sect."; end
		-- another unlocked path still without a walker?
		SRF.Sched.After(6, function() S.Check(); end, "start offer");
		return string.format("%s kneels, and does not get up the same. The First Shattering begins.\n\nOpen the Reforging Chart (the I key, or the Reforging Chart button on the character) to see every part of the body, its tier, and the Ledger of Scars.", npc:GetName());
	end);
	return true;
end

-- True when the game was started with the "Body Inheritance" (which names no
-- law) and the path has not been chosen yet.
function S.HasChoice()
	local root = SRF.Data.Root();
	if root.choice ~= nil then return false; end
	for _, npc in ipairs(SRF.Util.PlayerNpcs()) do
		local found = false;
		pcall(function()
			SRF.Util.EachList(npc.PropertyMgr.ExperienceList, function(def)
				if string.sub(tostring(def.Name), 1, 15) == "SRF_Exp_Choice_" then found = true; end
			end);
		end);
		if found then return true; end
	end
	return false;
end

-- Offers when the conditions hold, waiting for the game's own first-day windows to close.
function S.Check(tries)
	tries = tries or 0;
	local root = SRF.Data.Root();
	local choose = S.HasChoice();
	if not choose then
		if SRF.Data.Day() > S.LAST_DAY then return; end
		if #S.Pending() == 0 then return; end
	end
	if busy() or (SRF.PathSelect ~= nil and SRF.PathSelect.IsOpen()) then
		if tries < 90 then SRF.Sched.After(2, function() S.Check(tries + 1); end, "start wait"); end
		return;
	end
	if choose then
		-- the path is chosen first; choosing it asks who walks it
		if SRF.PathSelect ~= nil then SRF.PathSelect.Show(); end
		return;
	end
	S.Offer();
end

function S.Arm()
	S.h = S.h or {};
	GameMain:GetMod("_Event"):RegisterEvent(g_emEvent.OnGameStart, function()
		SRF.Sched.After(5, function() SRF.Util.Try("Start.Check", S.Check); end, "start check");
	end, S.h);
	-- also covers a game saved before anyone answered
	SRF.Sched.After(9, function() SRF.Util.Try("Start.Check", S.Check); end, "start check");
end

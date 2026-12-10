-- Shatter & Reforge: mod entry point.
SRF = SRF or {};
local tbMod = GameMain:NewMod("ShatterReforge");
SRF.Mod = tbMod;

local UE = CS.UnityEngine;

function tbMod:OnInit()
	SRF.save = SRF.save or { version = 1, npc = {} };
end

-- Runs SRF.<mod>.<fn> if it exists; one failing part must not stop the others.
-- The development tools (Dev, Probe) are not part of a released copy: `optional` keeps the log quiet about them.
local function step(mod, fn, optional)
	local m = SRF[mod];
	if m ~= nil and m[fn] ~= nil then
		SRF.Util.Try(mod .. "." .. fn, m[fn]);
	elseif not optional then
		SRF.Util.Log("missing %s.%s", mod, fn);
	end
end

function tbMod:OnEnter()
	local U = SRF.Util;
	U.Log("enter v%s root=%s", SRF.VERSION, tostring(U.ModRoot()));
	SRF.Sched.tasks = {};
	step("Dev", "Arm", true);
	step("Fx", "Init");
	step("Core", "Start");
	step("Start", "Arm");
	step("Hud", "Arm");
	step("Entry", "Arm");
	step("Ess", "Arm");
	step("Work", "Arm");
	step("Card", "Arm", true);
	step("Aura", "Arm");
	step("Probe", "Arm", true);
end

function tbMod:OnRender(dt)
	local rdt = UE.Time.unscaledDeltaTime;
	if rdt > 0.1 then rdt = 0.1; end
	local ok, err = pcall(SRF.Sched.Tick, rdt);
	if not ok then tbMod.renderErrors = (tbMod.renderErrors or 0) + 1; if tbMod.renderErrors <= 3 then SRF.Util.Log("Sched.Tick error: %s", tostring(err)); end end
	if SRF.Fx ~= nil and SRF.Fx.Tick ~= nil then pcall(SRF.Fx.Tick, rdt); end
end

function tbMod:OnStep(dt)
	if SRF.Core == nil or SRF.Core.Step == nil then return; end
	local ok, err = pcall(SRF.Core.Step, dt);
	if not ok then tbMod.stepErrors = (tbMod.stepErrors or 0) + 1; if tbMod.stepErrors <= 3 then SRF.Util.Log("Core.Step error: %s", tostring(err)); end end
end

function tbMod:OnLeave()
	SRF.Util.Log("leave: records=%d", (function() local c = 0; for _ in pairs((SRF.save or {}).npc or {}) do c = c + 1; end return c; end)());
	if SRF.Fx ~= nil then pcall(SRF.Fx.Clear); end
	if SRF.Sched ~= nil then SRF.Sched.tasks = {}; end
	-- Windows built by code live on the UI root, which outlives the world.
	for _, name in ipairs({ "Chart", "Hud", "Entry", "Wheel", "Ceremony", "PathSelect", "Card" }) do
		local w = SRF[name];
		if w ~= nil and w.Dispose ~= nil then pcall(w.Dispose); end
	end
end

function tbMod:OnSave()
	SRF.save = SRF.save or { version = 1, npc = {} };
	SRF.save.saves = (SRF.save.saves or 0) + 1;
	return SRF.save;
end

-- How far along a character's record is: stars, then every part's tier and points.
local function progress(rec)
	if type(rec) ~= "table" then return -1; end
	local n = (rec.stars or 0) * 100000 + (rec.vit or 0) * 0.01;
	if type(rec.parts) == "table" then
		for _, p in pairs(rec.parts) do
			if type(p) == "table" then n = n + (p.tier or 0) * 100 + (p.rp or 0); end
		end
	end
	return n;
end

-- Mobile: moving to another map (or back) can hand OnLoad an older copy of the save, or none at all.
-- Never let that wipe progress made since: per character, keep whichever record is further along.
function tbMod:OnLoad(tbLoad)
	local mem = SRF.save;
	local loaded = tbLoad or { version = 1, npc = {} };
	loaded.npc = loaded.npc or {};
	local kept = 0;
	if mem ~= nil and mem.npc ~= nil then
		for key, rec in pairs(mem.npc) do
			if progress(rec) > progress(loaded.npc[key]) then
				loaded.npc[key] = rec;
				kept = kept + 1;
			end
		end
		if tbLoad == nil and mem.settings ~= nil then loaded.settings = mem.settings; end
	end
	SRF.save = loaded;
	SRF.Util.Log("load: saves=%s fromSave=%s keptNewerRecords=%d", tostring(loaded.saves), tostring(tbLoad ~= nil), kept);
	if SRF.Core ~= nil and SRF.Core.ApplySaved ~= nil then SRF.Util.Try("Core.ApplySaved", SRF.Core.ApplySaved); end
end

function tbMod:OnSetHotKey()
	local keys = {
		-- I is the one letter the game's own table leaves free (J is the fishing key of a DLC).
		-- The old Left Shift + B still works as the second key.
		{ ID = "SRF_Chart", Name = "Reforging Chart", Type = "Mod", InitialKey1 = "I", InitialKey2 = "LeftShift+B" },
		{ ID = "SRF_Wheel", Name = "Sacrifice Wheel", Type = "Mod", InitialKey1 = "LeftShift+V" },
	};
	-- the effect gallery is a development aid
	if SRF.Dev ~= nil then
		keys[#keys + 1] = { ID = "SRF_Gallery", Name = "Shatter & Reforge effect gallery", Type = "Mod", InitialKey1 = "LeftShift+G" };
	end
	return keys;
end

function tbMod:OnHotKey(id, state)
	if state ~= "down" then return; end
	if id == "SRF_Chart" and SRF.Chart ~= nil then
		SRF.Util.Try("Chart.Toggle", SRF.Chart.Toggle);
	elseif id == "SRF_Wheel" and SRF.Wheel ~= nil then
		SRF.Util.Try("Wheel.Toggle", SRF.Wheel.Toggle);
	elseif id == "SRF_Gallery" and SRF.Gallery ~= nil then
		SRF.Util.Try("Gallery.Next", SRF.Gallery.Next);
	end
end

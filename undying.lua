-- Shatter & Reforge: the top of the regeneration ladder.
-- Rung 5, Heart-Root: a death is survived if the Vitality pool can pay for it.
-- Rung 6, Headless: pain no longer stops the body, and Heart-Root recovers sooner.
-- Rung 7, Undying Seed: the body returns even with nothing left, at the price of years.
-- A disciple who dies first "lingers" for a while; that is the moment used here.
SRF = SRF or {};
local U = SRF.Undying or {};
SRF.Undying = U;

U.HEART_DAYS = 3;        -- days between two Heart-Root returns (rung 5)
U.HEART_DAYS_6 = 1;      -- the same from rung 6
U.SEED_DAYS = 1;         -- days between two returns of the Undying Seed
U.HEART_DELAY = 2.5;     -- seconds (real time) before the body moves again
U.SEED_DELAY = 6.0;
U.SEED_AGE = 0.04;       -- share of maximum lifespan one seed return costs

local function day() return SRF.Data.Day(); end

-- Which return, if any, is open to this character right now.
function U.Available(npc, rec)
	local rung = SRF.Data.Rung(rec);
	if rung < 5 then return nil; end
	local d = day();
	local gap = (rung >= 6) and U.HEART_DAYS_6 or U.HEART_DAYS;
	if (rec.vit or 0) >= SRF.Data.VitMax(rec) * 0.5 and d - (rec.heartDay or -99) >= gap then return "heart"; end
	if rung >= 7 and d - (rec.seedDay or -99) >= U.SEED_DAYS then return "seed"; end
	return nil;
end

function U.OnLingering(npc)
	local rec = SRF.Data.Rec(npc, false);
	if rec == nil then return; end
	-- a walker of the Nirvana Ash path returns from an Ember before anything else is tried
	local ash = SRF.Paths ~= nil and SRF.Paths.by.Nirvana or nil;
	if ash ~= nil and SRF.Reforge.PathOf(npc) == "Nirvana" and ash.OnLingering(npc, rec) then return; end
	local mode = U.Available(npc, rec);
	if mode == nil then return; end
	if rec.returning then return; end
	rec.returning = mode;
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play("regrow", npc, { color = (mode == "seed") and { 1.0, 0.55, 0.35 } or nil }); end);
	end
	SRF.Sched.After((mode == "seed") and U.SEED_DELAY or U.HEART_DELAY, function()
		SRF.Util.Try("Undying.Return", function() U.Return(npc, mode); end);
	end, "undying return");
end

function U.Return(npc, mode)
	local rec = SRF.Data.Rec(npc, true);
	rec.returning = nil;
	local lingering = false;
	pcall(function() lingering = npc.IsLingering; end);
	if not lingering then return false; end
	npc:Resurrection();
	local back = false;
	pcall(function() back = not npc.IsDeath; end);
	if not back then return false; end

	-- the body was rebuilt whole: what was open is gone, and is not rewarded
	rec.open = {};
	for _, p in pairs(rec.parts) do p.lost = nil; end
	rec.deaths = (rec.deaths or 0) + 1;
	if mode == "heart" then
		rec.heartDay = day();
		rec.vit = 0;
		pcall(function() npc.LuaHelper:AddModifier("SRF_Mod_Reknitting"); end);
	else
		rec.seedDay = day();
		rec.vit = math.min(rec.vit or 0, SRF.Data.VitMax(rec) * 0.25);
		pcall(function()
			local years = math.max(1, math.floor(npc:GetProperty("MaxAge") * U.SEED_AGE));
			npc.PropertyMgr:ModifierProperty("MaxAge", -years, 0, 0, 0);
		end);
	end
	-- dying and returning leaves the Ash mark on the heart
	local heart = SRF.Data.Part(rec, "Heart");
	heart.marks.Ash = math.min(9, (heart.marks.Ash or 0) + 1);
	pcall(function() SRF.Reforge.SyncMark(npc.PropertyMgr.Practice.BodyPracticeData, "Heart", heart); end);

	local L = rec.ledger;
	L.count = (L.count or 0) + 1;
	L.bySource.other = (L.bySource.other or 0) + 1;
	L.byMark.Ash = (L.byMark.Ash or 0) + 1;
	L.suffering = (L.suffering or 0) + 1000;
	L.seq = (L.seq or 0) + 1;
	L.log[#L.log + 1] = { u = L.seq, d = day(), p = "TheWholeBody", n = (mode == "heart") and "Died; Heart-Root" or "Died; Undying Seed", s = "other", m = "Ash", g = 9, v = 1, f = "", r = 0 };
	while #L.log > SRF.Data.LEDGER_LOG_MAX do table.remove(L.log, 1); end

	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play("tier_up", npc, { color = (mode == "seed") and { 1.0, 0.55, 0.35 } or { 0.52, 1.0, 0.72 } }); end);
	end
	pcall(function()
		world:AddMsg(string.format("%s was dead, and is not. %s", npc:GetName(), (mode == "heart") and "Heart-Root held; the Vitality pool is spent." or "The Undying Seed opened; years of life were paid."));
	end);
	SRF.Core.Refresh();
	return true;
end

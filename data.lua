-- Shatter & Reforge: constants and the per-character record.
SRF = SRF or {};
local Data = SRF.Data or {};
SRF.Data = Data;

Data.TIER_NAME = { "Iron", "Bronze", "Silver", "Gold", "Jade", "Glaze", "Vajra", "Star", "Undying" };
-- Reforge Points needed to go from tier n-1 to tier n.
Data.TIER_NEED = { 1, 2, 4, 7, 11, 16, 22, 29, 37 };
Data.MARKS = { "Thunder", "Flame", "Frost", "Venom", "Weight", "Blade", "Spirit", "Furnace", "Ash" };
Data.KIND_LABEL = { Bone = "SRF_Label_Reforged_Bone", Flesh = "SRF_Label_Reforged_Flesh", Organ = "SRF_Label_Reforged_Organ" };
Data.BASE_LABEL = { Bone = "QuenchingLabel_Lv0_Base_Bone", Flesh = "QuenchingLabel_Lv0_Base_Flesh", Organ = "QuenchingLabel_Lv0_Base_Organ" };
-- Vitality spent per 1.0 of integrity restored, by kind of part.
Data.HEAL_COST = { Bone = 20, Flesh = 10, Organ = 40 };
-- Vitality spent to regrow a lost part.
Data.REGROW_COST = { Bone = 120, Flesh = 80, Organ = 150 };
-- Healing speed (injury progress per second) for regeneration rungs 0-7.
-- Rung 0 is the vanilla base rate; rung 1 is about four times that.
Data.RUNG_RATE = { [0] = 0.005, 0.02, 0.05, 0.10, 0.20, 0.40, 0.80, 1.50 };
Data.RUNG_NAME = { [0] = "Mortal Flesh", "Closing Wounds", "Knitting Bone", "Limb Regrowth", "Organ Renewal", "Heart-Root", "Headless", "Undying Seed" };
Data.SOURCES = { "combat", "sparring", "station", "tribulation", "weather", "self", "sacrifice", "shattering", "burden", "hunger", "qi", "other" };
Data.LEDGER_LOG_MAX = 80;

-- A part at Undying keeps earning: Reforge Points needed for the next level past it ("Undying +N").
-- Each level is one more point for the part's group, and every third opens a vein slot.
function Data.OverNeed(level)
	return 40 + 5 * (level or 0);
end

-- "Glaze", "Undying", "Undying +2"
function Data.TierTitle(tier, over)
	if (tier or 0) <= 0 then return "Untempered"; end
	local t = Data.TIER_NAME[tier] or ("tier " .. tier);
	if (over or 0) > 0 then t = t .. " +" .. over; end
	return t;
end

function Data.MarkLabel(mark)
	return "SRF_Label_Mark_" .. mark;
end

function Data.Root()
	SRF.save = SRF.save or { version = 1, npc = {} };
	SRF.save.npc = SRF.save.npc or {};
	return SRF.save;
end

local function newRec()
	return {
		vit = 60, stars = 0, wild = 0, burn = false,
		parts = {},
		open = {},
		ledger = { count = 0, suffering = 0, broken = 0, shattered = 0, lost = 0, bySource = {}, byPart = {}, byMark = {}, log = {} },
	};
end

-- The saved record of a character; created on first use when `create` is set.
function Data.Rec(npc, create)
	local root = Data.Root();
	local key = tostring(npc.ID);
	local rec = root.npc[key];
	if rec == nil and create then
		rec = newRec();
		root.npc[key] = rec;
	end
	if rec ~= nil then
		-- tolerate records written by older versions
		rec.parts = rec.parts or {};
		rec.open = rec.open or {};
		rec.ledger = rec.ledger or newRec().ledger;
		local l = rec.ledger;
		l.bySource = l.bySource or {}; l.byPart = l.byPart or {}; l.byMark = l.byMark or {}; l.log = l.log or {};
	end
	return rec;
end

function Data.Part(rec, name)
	local p = rec.parts[name];
	if p == nil then
		p = { tier = 0, rp = 0, marks = {}, seen = {}, breaks = 0 };
		rec.parts[name] = p;
	end
	p.marks = p.marks or {};
	p.seen = p.seen or {};
	return p;
end

-- The size of the Vitality pool; some paths hold more of it than others.
function Data.VitMax(rec)
	local k = 1;
	local pr = (SRF.Paths ~= nil and SRF.Paths.PROFILE ~= nil and rec.path ~= nil) and SRF.Paths.PROFILE[rec.path] or nil;
	if pr ~= nil then k = pr.vit or 1; end
	-- the heart, and what was devoured into it, widen the pool (core/func.lua)
	local gift = (rec.gift ~= nil and rec.gift.pool) or 0;
	return math.floor((100 + 50 * (rec.stars or 0)) * k * (1 + gift) + 0.5);
end

-- Regeneration rung: one per Reforge Star, plus whatever the path grants.
function Data.Rung(rec)
	local r = 1 + (rec.stars or 0) + (rec.rungBonus or 0);
	if r > 7 then r = 7; end
	if r < 0 then r = 0; end
	return r;
end

-- The strongest mark on a part and its count (nil when it has none).
function Data.DominantMark(part)
	local best, bestN = nil, 0;
	for _, m in ipairs(Data.MARKS) do
		local n = part.marks[m] or 0;
		if n > bestN then best, bestN = m, n; end
	end
	return best, bestN;
end

function Data.KindName(kind)
	local K = CS.XiaWorld.g_emBodyPartKind;
	if kind == K.Bone then return "Bone"; end
	if kind == K.Flesh then return "Flesh"; end
	if kind == K.Organ then return "Organ"; end
	return nil;
end

function Data.Day()
	local ok, d = pcall(function() return CS.XiaWorld.World.Instance.DayCount; end);
	return ok and d or 0;
end

-- Shatter & Reforge: essences devoured into the body.
-- The game's body cultivators already gather essences (breathing, devouring)
-- into a stock of their own. Here that stock becomes growth:
--   Infuse  an essence grows a vein in one part. A part holds 1 + tier / 3
--           different essences; a vein has no level cap; level n costs n.
--           Each essence favours certain parts (whole gift there, half elsewhere).
--   Quench  one essence dresses an open wound: the wound takes the essence's
--           mark, a harsher grade, and ignores novelty.
--   Purge   Immortal Essence removes a vein and frees its slot.
--   Imprint the eleven cosmic essences mark the whole body instead of one part.
-- All of them are orders (core/work.lua): they take time, like Remold.
SRF = SRF or {};
local E = SRF.Ess or {};
SRF.Ess = E;

local XW = CS.XiaWorld;
local PRE = "Item_BodyPractice_";
E.PURGE_ITEM = PRE .. "XianDaoJingHua";

E.FAM = {
	Metal = { t = "Metal", c = { 0.85, 0.88, 0.95 }, mark = "Thunder", fx = "spark" },
	Wood = { t = "Wood", c = { 0.45, 0.85, 0.45 }, mark = "Venom", fx = "knit" },
	Water = { t = "Water", c = { 0.40, 0.65, 1.00 }, mark = "Frost", fx = "ring" },
	Fire = { t = "Fire", c = { 1.00, 0.45, 0.25 }, mark = "Flame", fx = "flame" },
	Earth = { t = "Earth", c = { 0.80, 0.62, 0.35 }, mark = "Weight", fx = "dust" },
	Sun = { t = "Sun", c = { 1.00, 0.85, 0.35 }, mark = "Flame", fx = "glow" },
	Moon = { t = "Moon", c = { 0.70, 0.78, 1.00 }, mark = "Frost", fx = "ring" },
	Season = { t = "Seasons", c = { 0.65, 0.90, 0.60 }, mark = "Furnace", fx = "mote" },
	Life = { t = "Life", c = { 0.40, 0.95, 0.60 }, mark = "Furnace", fx = "knit" },
	Beast = { t = "Beasts", c = { 0.85, 0.55, 0.40 }, mark = "Blade", fx = "shards" },
	Sovereign = { t = "Sovereign", c = { 1.00, 0.70, 0.30 }, mark = "Blade", fx = "pillar" },
	FengShui = { t = "Feng Shui", c = { 0.75, 0.60, 0.95 }, mark = "Spirit", fx = "seal" },
	Death = { t = "Death", c = { 0.60, 0.55, 0.68 }, mark = "Ash", fx = "dust" },
	Heaven = { t = "Heaven", c = { 0.80, 0.75, 1.00 }, mark = "Thunder", fx = "spark" },
	Immortal = { t = "Immortal", c = { 0.95, 0.95, 0.80 }, mark = "Spirit", fx = "seal" },
	Cosmic = { t = "Cosmic", c = { 1.00, 1.00, 1.00 }, fx = "pillar" },
};

-- fav: group keys of core/func.lua, "bones" / "flesh" / "organs", "group:Kind", "@Part" or "all".
-- gift: per level, for a common essence in a favoured part.
-- (Power and Toughness were doubled when 1.1 was balanced: a fully invested body measures three times the best body of 1.0.)
local function ess(id, fam, fav, gift, extra)
	local d = { item = PRE .. id, fam = fam, fav = fav, gift = gift };
	if extra ~= nil then for k, v in pairs(extra) do d[k] = v; end end
	return d;
end
E.LIST = {
	ess("Jin", "Metal", { "lungs", "hands", "arms:Bone" }, { pen = 0.001 }), ess("EXJin", "Metal", { "lungs", "hands", "arms:Bone" }, { pen = 0.001 }),
	ess("Mu", "Wood", { "liver", "torso" }, { heal = 0.01 }), ess("EXMu", "Wood", { "liver", "torso" }, { heal = 0.01 }),
	ess("Shui", "Water", { "kidneys", "@Spine", "@Pelvis" }, { qi = 0.01, qicost = 0.002 }), ess("EXShui", "Water", { "kidneys", "@Spine", "@Pelvis" }, { qi = 0.01, qicost = 0.002 }),
	ess("Huo", "Fire", { "heart", "arms" }, { power = 0.01 }), ess("EXHuo", "Fire", { "heart", "arms" }, { power = 0.01 }),
	ess("Tu", "Earth", { "spleen", "legs", "torso" }, { tough = 0.01 }), ess("EXTu", "Earth", { "spleen", "legs", "torso" }, { tough = 0.01 }),
	ess("TaiYang", "Sun", { "eyes", "heart" }, { acc = 0.0025 }), ess("JiuYang", "Sun", { "eyes", "heart" }, { acc = 0.0025 }),
	ess("TaiYin", "Moon", { "senses", "kidneys" }, { guard = 0.0025 }), ess("XuanYue", "Moon", { "senses", "kidneys" }, { guard = 0.0025 }),
	ess("Chun", "Season", { "maw", "heart", "liver", "spleen", "lungs", "kidneys" }, { heal = 0.01 }),
	ess("Xia", "Season", { "maw", "heart", "liver", "spleen", "lungs", "kidneys" }, { pool = 0.02 }),
	ess("Qiu", "Season", { "maw", "heart", "liver", "spleen", "lungs", "kidneys" }, { cost = 0.005 }),
	ess("Dong", "Season", { "maw", "heart", "liver", "spleen", "lungs", "kidneys" }, { control = 0.02 }),
	ess("ShengMingLv1", "Life", { "heart", "kidneys" }, { pool = 0.02 }), ess("ShengMingLv2", "Life", { "heart", "kidneys" }, { pool = 0.02 }),
	ess("ShengMingLv3", "Life", { "heart", "kidneys" }, { pool = 0.02 }),
	ess("DaYaoYuanJing", "Beast", { "organs" }, { qi = 0.01 }),
	ess("GuShouJingXue", "Beast", { "flesh" }, { power = 0.01 }),
	ess("GuShouGuFen", "Beast", { "bones" }, { tough = 0.01, strong = 0.02 }),
	ess("JiaoLongYuanJing", "Sovereign", { "core" }, { strong = 0.02, tough = 0.01 }),
	ess("XiongFengYuanJing", "Sovereign", { "heart", "lungs" }, { heal = 0.01, pool = 0.01 }, { mark = "Ash" }),
	ess("ZhuLongYuanJing", "Sovereign", { "eyes", "brain" }, { acc = 0.0025, pen = 0.001 }, { mark = "Flame" }),
	ess("FengShuiLing", "FengShui", { "brain", "skull" }, { control = 0.02 }),
	ess("FengShuiSha", "FengShui", { "brain", "skull" }, { power = 0.01, control = -0.01 }),
	ess("SiWang", "Death", { "core" }, { power = 0.006, tough = 0.006 }),
	ess("WuHui", "Death", { "liver" }, { tough = 0.008 }, { mark = "Venom" }),
	ess("YongYe", "Death", { "kidneys" }, { age = 3 }, { mark = "Frost" }),
	ess("JieMie", "Heaven", { "skull", "core" }, { pen = 0.001, power = 0.01 }),
	ess("TaiXu", "Heaven", { "brain", "skull", "core" }, { catch = 0.004, guard = 0.0025 }, { mark = "Spirit" }),
	ess("XuanTian", "Heaven", { "brain", "skull", "core" }, { catch = 0.004, guard = 0.0025 }, { mark = "Spirit" }),
	ess("WuXing", "Heaven", { "brain", "skull", "core" }, { catch = 0.004, guard = 0.0025 }, { mark = "Spirit" }),
	ess("XianDaoJingHua", "Immortal", { "core" }, { qirec = 0.01 }),
	ess("XianSui", "Immortal", { "core" }, { strong = 0.02, power = 0.006, tough = 0.006 }),
	ess("ShenSui", "Immortal", { "core" }, { strong = 0.02, power = 0.006, tough = 0.006 }),
};
for _, id in ipairs({ "BaBao", "WanDao", "QiQing", "ZhouTian", "XuanYang", "Jian", "LingYu", "WanGu", "XuanCi", "QiSha", "XuanYin" }) do
	E.LIST[#E.LIST + 1] = ess(id, "Cosmic", { "all" }, {}, { cosmic = true });
end
E.DEF = {};
for _, d in ipairs(E.LIST) do E.DEF[d.item] = d; end

-- What an essence does for one path, per level of the vein (whatever part holds it).
-- `steps`: one more at levels 1, 3, 6, 10, 15.
E.PATH = {
	Thunder = { [PRE .. "JieMie"] = { key = "marrowCap", per = 10, say = "Thunder Marrow capacity +%s" } },
	Asura = { [PRE .. "GuShouJingXue"] = { key = "fervorCap", steps = true, say = "Battle Fervor can rise %s higher" } },
	Bone = { [PRE .. "GuShouGuFen"] = { key = "plates", per = 1, say = "%s more bone plate" } },
	Poison = { [PRE .. "WuHui"] = { key = "toxinCap", per = 10, say = "Toxin Reservoir +%s" } },
	Furnace = {},
	Mountain = { [PRE .. "Tu"] = { key = "storedCap", per = 5, say = "Stored weight cap +%s" }, [PRE .. "EXTu"] = { key = "storedCap", per = 5, say = "Stored weight cap +%s" } },
	Nirvana = { [PRE .. "XiongFengYuanJing"] = { key = "embers", steps = true, say = "%s more Ember" },
		[PRE .. "SiWang"] = { key = "emberDays", per = 0.5, say = "An Ember rekindles %s day sooner" } },
};
for _, id in ipairs({ "ShengMingLv1", "ShengMingLv2", "ShengMingLv3", "Chun", "Xia", "Qiu", "Dong" }) do
	E.PATH.Furnace[PRE .. id] = { key = "harmony", per = 0.02, pct = true, say = "Every harmony is worth %s more" };
end
E.STEPS = { 1, 3, 6, 10, 15 };

-- The five organs and the element each is at home with.
E.FIVE = { Liver = "Wood", Heart = "Fire", Spleen = "Earth", Lung = "Metal", Kidney = "Water" };

--------------------------------------------------------------------------
-- Facts about an essence
--------------------------------------------------------------------------
local defCache = {};
local function thingDef(item)
	local d = defCache[item];
	if d == nil then
		pcall(function() d = ThingMgr:GetDef(XW.g_emThingType.Item, item); end);
		defCache[item] = d or false;
	end
	return d or nil;
end

function E.Title(item)
	local d = thingDef(item);
	return d and tostring(d.ThingName) or item;
end

-- Rarity 1 to 4 from the item's quality (5, 7, 9, 12 in the game's own files).
function E.Rarity(item)
	local d = thingDef(item);
	local r = d and d.Rate or 5;
	if r <= 5 then return 1; elseif r <= 7 then return 2; elseif r <= 9 then return 3; end
	return 4;
end
E.RARITY_TITLE = { "Common", "Uncommon", "Rare", "Mythic" };
E.RARITY_MULT = { 1, 2, 4, 8 };
E.RARITY_TIME = { 1, 1.5, 2.5, 4 };
E.RARITY_COLOR = { { 0.80, 0.80, 0.80 }, { 0.45, 0.90, 0.55 }, { 0.55, 0.70, 1.00 }, { 1.00, 0.72, 0.30 } };

-- The value of a vein's levels: each level adds a little less than the one before, never nothing.
function E.H(n)
	local s = 0;
	for k = 1, n do s = s + 1 / (1 + (k - 1) / 4); end
	return s;
end

function E.Count(npc, item)
	local n = 0;
	pcall(function() n = npc.PropertyMgr.Practice.BodyPracticeData:GetQuenchingItemCount(item); end);
	return n;
end

-- The essences a character holds that this mod knows: { { item, count, def } }, rarest first.
function E.Stock(npc)
	local out = {};
	pcall(function()
		SRF.Util.EachDict(npc.PropertyMgr.Practice.BodyPracticeData.QuenchingMaterial, function(name, count)
			local d = E.DEF[tostring(name)];
			if d ~= nil and count > 0 then out[#out + 1] = { item = d.item, count = count, def = d, rar = E.Rarity(d.item) }; end
		end);
	end);
	table.sort(out, function(a, b)
		if a.rar ~= b.rar then return a.rar > b.rar; end
		return a.item < b.item;
	end);
	return out;
end

function E.Favours(def, partName, kind)
	local g = SRF.Func.groupOf[partName];
	local gk = g and g.key or nil;
	for _, f in ipairs(def.fav) do
		if f == "all" or f == gk then return true; end
		if (f == "bones" and kind == "Bone") or (f == "flesh" and kind == "Flesh") or (f == "organs" and kind == "Organ") then return true; end
		if string.sub(f, 1, 1) == "@" and string.sub(f, 2) == partName then return true; end
		local a, b = string.match(f, "^(%w+):(%w+)$");
		if a ~= nil and a == gk and b == kind then return true; end
	end
	return false;
end

-- "lungs, hands and the bones of the arms"
function E.FavText(def)
	local names = {};
	for _, f in ipairs(def.fav) do
		local a, b = string.match(f, "^(%w+):(%w+)$");
		if f == "all" then names[#names + 1] = "the whole body";
		elseif f == "bones" then names[#names + 1] = "every bone";
		elseif f == "flesh" then names[#names + 1] = "all flesh";
		elseif f == "organs" then names[#names + 1] = "every organ";
		elseif string.sub(f, 1, 1) == "@" then names[#names + 1] = string.lower(string.sub(f, 2));
		elseif a ~= nil then names[#names + 1] = string.lower(SRF.Func.byKey[a].title) .. " (" .. string.lower(b) .. ")";
		elseif SRF.Func.byKey[f] ~= nil then names[#names + 1] = string.lower(SRF.Func.byKey[f].title); end
	end
	return table.concat(names, ", ");
end

--------------------------------------------------------------------------
-- Veins
--------------------------------------------------------------------------
function E.Slots(part)
	return 1 + math.floor(((part.tier or 0) + (part.over or 0)) / 3);
end

function E.Used(part)
	local n = 0;
	if part.ess ~= nil then for _ in pairs(part.ess) do n = n + 1; end end
	return n;
end

local function steps(level)
	local n = 0;
	for _, s in ipairs(E.STEPS) do if level >= s then n = n + 1; end end
	return n;
end

local function pathAmount(pg, level)
	if pg.steps then return steps(level); end
	return pg.per * level;
end

-- Which resonances the veins of a body complete: { five = n, sunmoon = bool, sovereigns = bool, mult }.
function E.Resonance(rec)
	local r = { five = 0, sunmoon = false, sovereigns = false };
	local function has(partName, pred)
		local p = rec.parts[partName];
		if p == nil or p.ess == nil then return false; end
		for item in pairs(p.ess) do
			local d = E.DEF[item];
			if d ~= nil and pred(d) then return true; end
		end
		return false;
	end
	for organ, fam in pairs(E.FIVE) do
		if has(organ, function(d) return d.fam == fam; end) then r.five = r.five + 1; end
	end
	local sun = has("LeftEye", function(d) return d.fam == "Sun"; end) or has("RightEye", function(d) return d.fam == "Sun"; end);
	local moon = has("LeftEye", function(d) return d.fam == "Moon"; end) or has("RightEye", function(d) return d.fam == "Moon"; end);
	r.sunmoon = sun and moon;
	local eye = function(d) return d.item == PRE .. "ZhuLongYuanJing"; end;
	r.sovereigns = has("Spine", function(d) return d.item == PRE .. "JiaoLongYuanJing"; end) and has("Heart", function(d) return d.item == PRE .. "XiongFengYuanJing"; end)
		and (has("LeftEye", eye) or has("RightEye", eye));
	r.mult = 1 + 0.05 * r.five + ((r.five >= 5) and 0.25 or 0);
	return r;
end

-- The Imprints of the cosmic essences: points for every group and a share on every gift.
function E.Imprint(rec)
	local h = 0;
	if rec.imprint ~= nil then
		for _, n in pairs(rec.imprint) do h = h + E.H(n); end
	end
	return h, 1 + 0.03 * h;
end

-- Called by Func.Compute after the groups' own gifts: adds what the veins give.
function E.AddGifts(out, rec, path)
	local F = SRF.Func;
	local scale = (SRF.Settings ~= nil and SRF.Settings.gifts) or 1;
	local res = E.Resonance(rec);
	out.reson = res;
	local pts, share = E.Imprint(rec);
	-- an Imprint counts as that many points in every group
	if pts > 0 then
		for _, g in ipairs(F.GROUPS) do
			for _, gift in ipairs(g.gifts) do
				local st = F.STAT[gift[1]];
				out.stat[gift[1]] = (out.stat[gift[1]] or 0) + gift[2] * pts * F.Apt(path, st.axis) * scale;
			end
		end
	end
	local pset = path and E.PATH[path] or nil;
	out.veins = 0;
	for name, p in pairs(rec.parts) do
		if p.ess ~= nil and p.lost == nil then
			for item, level in pairs(p.ess) do
				local d = E.DEF[item];
				if d ~= nil and level > 0 then
					out.veins = out.veins + 1;
					local k = E.RARITY_MULT[E.Rarity(item)] * (E.Favours(d, name, p.kind) and 1 or 0.5) * E.H(level) * res.mult * scale;
					for key, base in pairs(d.gift) do
						local st = F.STAT[key];
						out.stat[key] = (out.stat[key] or 0) + base * k * ((base > 0) and F.Apt(path, st.axis) or 1);
					end
					local pg = pset and pset[item] or nil;
					if pg ~= nil then out.path[pg.key] = (out.path[pg.key] or 0) + pathAmount(pg, level); end
				end
			end
		end
	end
	if res.sunmoon then
		out.stat.acc = (out.stat.acc or 0) + 0.02 * scale;
		out.stat.guard = (out.stat.guard or 0) + 0.02 * scale;
	end
	if res.sovereigns then out.stat.heal = (out.stat.heal or 0) + 0.20 * scale; end
	if share > 1 then
		for k, v in pairs(out.stat) do out.stat[k] = v * share; end
	end
end

--------------------------------------------------------------------------
-- Plans: what an order would do, without doing it
--------------------------------------------------------------------------
local function partOf(npc, rec, partName)
	local info = SRF.Combat.PartInfo(npc, rec, partName);
	if info == nil then return nil, nil; end
	return info, SRF.Data.Part(rec, partName);
end

local function busyWith(rec, kind, partName, item)
	local function same(o) return o ~= nil and o.kind == kind and o.part == partName and o.item == item; end
	if same(rec.work) then return true; end
	for _, o in ipairs(rec.queue or {}) do if same(o) then return true; end end
	return false;
end

-- Infusing one more level of an essence into a part (or, for a cosmic essence, one more Imprint).
-- Returns { ok, why, kind, item, part, level, cost, have, seconds, fav, effects = { { text, tone } } }.
function E.PlanInfuse(npc, partName, item)
	local rec = SRF.Data.Rec(npc, true);
	local d = E.DEF[item];
	local F = SRF.Func;
	local path = SRF.Reforge.PathOf(npc);
	local plan = { ok = true, item = item, part = partName, effects = {} };
	if d == nil then plan.ok = false; plan.why = "This mod has no use for that essence."; return plan; end
	local rar = E.Rarity(item);
	plan.have = E.Count(npc, item);
	local scale = (SRF.Settings ~= nil and SRF.Settings.gifts) or 1;
	if d.cosmic then
		local now = (rec.imprint ~= nil and rec.imprint[item]) or 0;
		plan.kind = "imprint"; plan.part = nil; plan.level = now + 1; plan.cost = 1;
		plan.seconds = SRF.Work.Seconds(npc, "infuse", rar, now + 1);
		local add = E.H(now + 1) - E.H(now);
		plan.effects[1] = { string.format("Imprint %d: every group of the body counts %.2f more points, and every gift grows by %.1f%%.", now + 1, add, 3 * add), "good" };
	else
		local info, part = partOf(npc, rec, partName);
		if info == nil then plan.ok = false; plan.why = "Choose a part of the body that can be reforged."; return plan; end
		local now = (part.ess ~= nil and part.ess[item]) or 0;
		plan.kind = "infuse"; plan.level = now + 1; plan.cost = now + 1;
		plan.fav = E.Favours(d, partName, info.kind);
		plan.slots, plan.used = E.Slots(part), E.Used(part);
		plan.seconds = SRF.Work.Seconds(npc, "infuse", rar, now + 1);
		if now == 0 and plan.used >= plan.slots then
			plan.ok = false;
			plan.why = string.format("This part holds %d essence%s at its tier and has no free slot. Each three tiers open one more.", plan.slots, (plan.slots == 1) and "" or "s");
		end
		local res = E.Resonance(rec);
		local k = E.RARITY_MULT[rar] * (plan.fav and 1 or 0.5) * res.mult * scale;
		for _, key in ipairs(F.STAT_ORDER) do
			local base = d.gift[key];
			if base ~= nil then
				local apt = (base > 0) and F.Apt(path, F.STAT[key].axis) or 1;
				local a, b = base * k * E.H(now) * apt, base * k * E.H(now + 1) * apt;
				local fmt = function(v) return (v < 0) and ("-" .. string.sub(F.Format(key, -v), 2)) or F.Format(key, v); end
				plan.effects[#plan.effects + 1] = { string.format("%s from this vein: %s to %s", F.STAT[key].t, (now > 0) and fmt(a) or "nothing", fmt(b)), (base > 0) and "good" or "bad" };
			end
		end
		local pg = path and E.PATH[path] and E.PATH[path][item] or nil;
		if pg ~= nil then
			local a, b = pathAmount(pg, now), pathAmount(pg, now + 1);
			if b > a then
				plan.effects[#plan.effects + 1] = { string.format("%s: %s (now %s).", path, string.format(pg.say, F.Plain(b, pg)), F.Plain(a, pg)), "path" };
			else
				plan.effects[#plan.effects + 1] = { string.format("%s: %s. The next step comes at a later level.", path, string.format(pg.say, F.Plain(a, pg))), "path" };
			end
		end
		plan.effects[#plan.effects + 1] = { plan.fav and "This essence is at home in this part: the whole gift." or ("Not a part this essence favours: half the gift. It favours " .. E.FavText(d) .. "."),
			plan.fav and "good" or "dim" };
	end
	if busyWith(rec, plan.kind, plan.part, item) then plan.ok = false; plan.why = "The same order is already waiting."; end
	if plan.have < plan.cost then plan.ok = false; plan.why = plan.why or string.format("It takes %d of this essence; %d held.", plan.cost, plan.have); end
	return plan;
end

-- Dressing the open wound of a part with one essence.
function E.PlanQuench(npc, partName, item)
	local rec = SRF.Data.Rec(npc, true);
	local d = E.DEF[item];
	local plan = { ok = true, kind = "quench", item = item, part = partName, cost = 1, effects = {} };
	if d == nil or d.cosmic then plan.ok = false; plan.why = "This essence cannot dress a wound."; return plan; end
	local rar = E.Rarity(item);
	plan.have = E.Count(npc, item);
	plan.seconds = SRF.Work.Seconds(npc, "quench", rar, 1);
	local wound = nil;
	for _, o in pairs(rec.open) do
		if o.part == partName and o.forge and o.quench == nil then
			if wound == nil or (o.peak or 0) > (wound.peak or 0) then wound = o; end
		end
	end
	plan.mark = d.mark or E.FAM[d.fam].mark;
	plan.bonus = rar;
	if wound == nil then
		plan.ok = false; plan.why = "This part has no open wound to dress (or it is dressed already).";
	else
		local sev = SRF.Breaks.Severity(wound.peak);
		local before = SRF.Reforge.Estimate(npc, rec, wound, sev);
		local after = SRF.Reforge.Estimate(npc, rec, { part = wound.part, kind = wound.kind, src = wound.src, mark = plan.mark, grade = math.min(9, wound.grade + rar), fresh = true }, sev);
		plan.effects[#plan.effects + 1] = { string.format("The wound heals as a %s wound of grade %d (was %s, grade %d), and the body treats it as new.", plan.mark, math.min(9, wound.grade + rar), wound.mark, wound.grade), "text" };
		plan.effects[#plan.effects + 1] = { string.format("When it has healed: Reforge +%.2f instead of +%.2f, and the %s mark instead of %s.", after.gain, before.gain, plan.mark, wound.mark), "good" };
	end
	if busyWith(rec, "quench", partName, item) then plan.ok = false; plan.why = "The same order is already waiting."; end
	if plan.have < 1 then plan.ok = false; plan.why = plan.why or "None of this essence is held."; end
	return plan;
end

-- Removing a vein with Immortal Essence, one for each of its levels.
function E.PlanPurge(npc, partName, item)
	local rec = SRF.Data.Rec(npc, true);
	local plan = { ok = true, kind = "purge", item = item, part = partName, effects = {} };
	local part = rec.parts[partName];
	local level = (part ~= nil and part.ess ~= nil and part.ess[item]) or 0;
	plan.level = level;
	plan.cost = math.max(1, level);
	plan.pay = E.PURGE_ITEM;
	plan.have = E.Count(npc, E.PURGE_ITEM);
	plan.seconds = SRF.Work.Seconds(npc, "purge", 1, level);
	if level <= 0 then plan.ok = false; plan.why = "This part has no vein of that essence."; return plan; end
	plan.effects[1] = { string.format("The vein (level %d) is gone, with everything it gave. The essences that built it are not returned. The slot is free again.", level), "bad" };
	if plan.have < plan.cost then plan.ok = false; plan.why = string.format("It takes %d Immortal Essence; %d held.", plan.cost, plan.have); end
	return plan;
end

--------------------------------------------------------------------------
-- Doing it (called by core/work.lua when an order finishes)
--------------------------------------------------------------------------
function E.Apply(npc, rec, o)
	if o.kind == "imprint" then
		rec.imprint = rec.imprint or {};
		rec.imprint[o.item] = (rec.imprint[o.item] or 0) + 1;
	elseif o.kind == "infuse" then
		local info, part = partOf(npc, rec, o.part);
		if info == nil then return false; end
		part.kind = info.kind;
		part.ess = part.ess or {};
		part.ess[o.item] = (part.ess[o.item] or 0) + 1;
	elseif o.kind == "quench" then
		local d = E.DEF[o.item];
		local rar = E.Rarity(o.item);
		local wound = nil;
		for _, w in pairs(rec.open) do
			if w.part == o.part and w.forge and w.quench == nil then
				if wound == nil or (w.peak or 0) > (wound.peak or 0) then wound = w; end
			end
		end
		if wound == nil then return false; end   -- it closed while the dressing was being made: the essence is spent
		wound.quench = o.item;
		wound.mark = d.mark or E.FAM[d.fam].mark;
		wound.grade = math.min(9, wound.grade + rar);
		wound.fresh = true;
	elseif o.kind == "purge" then
		local part = rec.parts[o.part];
		if part ~= nil and part.ess ~= nil then part.ess[o.item] = nil; end
	end
	SRF.Func.Sync(npc, rec);
	return true;
end

-- Nirvana's Embers count the Phoenix veins too (the path code is loaded after this file).
function E.Arm()
	local Ni = SRF.Paths ~= nil and SRF.Paths.by ~= nil and SRF.Paths.by.Nirvana or nil;
	if Ni ~= nil and Ni.MaxEmbers ~= nil and not Ni.essWrapped then
		local base = Ni.MaxEmbers;
		Ni.MaxEmbers = function(rec) return base(rec) + SRF.Func.Get(rec, "embers"); end
		Ni.essWrapped = true;
	end
end

-- Shatter & Reforge: Overeat.
-- The game refuses to let a body cultivator devour an item above their devour
-- limit. This technique swallows it anyway. The essences are gained exactly as
-- the game gives them, and the stomach and one more organ break for it: the
-- further the item is above the limit, the harsher the break (Furnace mark).
-- Rare things can be eaten early, at a price the regeneration engine then pays.
SRF = SRF or {};
local O = SRF.Overeat or {};
SRF.Overeat = O;

local XW = CS.XiaWorld;
O.MAGIC = "SRF_Magic_Overeat";
O.DMG = "SRF_Dmg_Overeat";
O.LIFT = "SRF_Mod_Overeat";     -- lifts the devour limit for the moment of swallowing
O.GRADE_MAX = 13;

function O.Limit(npc)
	local v = 0;
	pcall(function() v = npc:GetProperty("BodyPractice_EatItemMaxRate"); end);
	return v or 0;
end

-- The essences an item gives when devoured, as the game's files state them: { { item, count, rate } }.
function O.Yields(item)
	local out = {};
	pcall(function()
		local def = item.def;
		if item.StuffDef ~= nil then def = item.StuffDef; end
		local dd = def.Item.DevourDatas;
		if dd ~= nil then
			SRF.Util.EachList(dd, function(d) out[#out + 1] = { item = tostring(d.Name), count = d.Count, rate = d.Rate }; end);
		end
	end);
	return out;
end

-- What overeating an item would do, without doing it.
-- `mine`: the caster's own cast is under way and holds the item, so it is not "free" (the game counts it reserved).
-- Returns { ok, why, rate, limit, over, grade, p, band, parts = { name, ... }, seconds, yields, effects }.
function O.Plan(npc, item, mine)
	local rec = SRF.Data.Rec(npc, true);
	local Cm = SRF.Combat;
	local plan = { ok = true, effects = {}, parts = {} };
	if item == nil then plan.ok = false; plan.why = "Choose an item."; return plan; end
	local rate, free, food = 0, 0, false;
	pcall(function() rate = item.Rate; free = item.FreeCount; food = item.TagData:CheckTag("Food") ~= 0; end);
	plan.rate = rate;
	plan.limit = O.Limit(npc);
	plan.over = rate - plan.limit;
	if free <= 0 and not mine then plan.ok = false; plan.why = "None of it is free to take."; return plan; end
	if plan.over <= 0 or food then
		plan.ok = false;
		plan.why = string.format("Within the devour limit (%.1f): devour it the usual way, at no price.", plan.limit);
		return plan;
	end
	local okBreak, why = Cm.MayBreak(npc, rec);
	if not okBreak then plan.ok = false; plan.why = "Stopped by this character's breaking limits (" .. tostring(why) .. ")."; end
	-- how hard the body is hit: the base grade of a break by one's own hand, and one more for each quality above the limit
	plan.grade = SRF.Util.Clamp(Cm.SelfGrade(npc) + math.ceil(plan.over), 1, O.GRADE_MAX);
	plan.p = SRF.Util.Clamp(0.45 + 0.08 * plan.over, 0.45, 0.96);
	local vmin, vmax = 0.1, 0.99;
	pcall(function()
		local d = XW.NpcMgr.Instance:GetDamageDef(O.DMG);
		vmin, vmax = d.ValueMin, d.ValueMax;
	end);
	local sev, band = SRF.Breaks.Severity(vmin + (vmax - vmin) * plan.p);
	plan.band = band;
	if Cm.PartInfo(npc, rec, "Stomach") ~= nil then plan.parts[1] = "Stomach"; end
	plan.organs = (#plan.parts == 0) and 2 or 1;      -- a body without a stomach pays with two organs
	plan.yields = O.Yields(item);
	local rar = (rate <= 5) and 1 or ((rate <= 7) and 2 or ((rate <= 9) and 3 or 4));
	plan.seconds = SRF.Work.Seconds(npc, "overeat", rar, 1);
	local e = plan.effects;
	e[#e + 1] = { string.format("Quality %d, devour limit %.1f: %.1f above it.", rate, plan.limit, plan.over), "text" };
	if #plan.yields > 0 then
		local bits = {};
		for i, y in ipairs(plan.yields) do
			if i <= 3 then bits[#bits + 1] = string.format("%s x%d (%d%%)", SRF.Ess ~= nil and SRF.Ess.Title(y.item) or y.item, y.count, math.floor(math.min(1, y.rate) * 100 + 0.5)); end
		end
		e[#e + 1] = { "Gives, as when devoured: " .. table.concat(bits, ", ") .. ((#plan.yields > 3) and " and others." or "."), "good" };
	else
		e[#e + 1] = { "Gives the essence of its element, as when devoured.", "good" };
	end
	e[#e + 1] = { string.format("The stomach and one more organ break: grade %d, %s, Furnace mark.", plan.grade, band or "broken"), "bad" };
	if #plan.parts > 0 then
		local est = SRF.Reforge.Estimate(npc, rec, { part = "Stomach", kind = "Organ", src = "self", mark = "Furnace", grade = plan.grade }, sev);
		e[#e + 1] = { string.format("When the stomach has healed: Reforge +%.2f.", est.gain), "good" };
	end
	return plan;
end

-- Swallows it. Returns the plan with what happened (`broke` = parts broken), or nil and why.
function O.Do(npc, item, mine)
	local plan = O.Plan(npc, item, mine);
	if not plan.ok then return nil, plan.why; end
	local rec = SRF.Data.Rec(npc, true);
	local bp = npc.PropertyMgr.Practice.BodyPracticeData;
	local before = {};
	for _, y in ipairs(plan.yields) do before[y.item] = bp:GetQuenchingItemCount(y.item); end
	local eaten = false;
	pcall(function() npc.PropertyMgr:AddModifier(O.LIFT, 1, false, 1, false, -1); end);
	pcall(function() eaten = bp:DevourItem(item); end);
	pcall(function() npc.PropertyMgr:RemoveModifier(O.LIFT, true); end);
	if not eaten then return nil, "The body would not take it."; end
	plan.gained = {};
	for _, y in ipairs(plan.yields) do
		local n = bp:GetQuenchingItemCount(y.item) - (before[y.item] or 0);
		if n > 0 then plan.gained[#plan.gained + 1] = string.format("%s x%d", SRF.Ess ~= nil and SRF.Ess.Title(y.item) or y.item, n); end
	end
	local name = "it";
	pcall(function() name = tostring(item:GetName()); end);
	pcall(function() item:SubCount(1); end);

	plan.broke = {};
	local function hit(partName)
		local d = SRF.Breaks.Inflict(npc, partName, O.DMG, SRF.Util.Clamp(plan.p + (math.random() - 0.5) * 0.06, 0.2, 0.96), { src = "self", mark = "Furnace", grade = plan.grade });
		if d ~= nil then plan.broke[#plan.broke + 1] = partName; end
	end
	for _, partName in ipairs(plan.parts) do hit(partName); end
	local taken = { Stomach = true };
	for i = 1, plan.organs do
		local pool = {};
		for _, p in ipairs(SRF.Combat.Parts(npc, rec)) do
			if p.kind == "Organ" and not taken[p.name] and p.integrity > 0.45 then pool[#pool + 1] = p.name; end
		end
		if #pool > 0 then
			local pick = pool[math.random(1, #pool)];
			taken[pick] = true;
			hit(pick);
		end
	end
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play("station_furnace", npc, { part = "Stomach" }); end);
	end
	pcall(function()
		world:AddMsg(string.format("%s overeats %s%s. %d part%s broke for it (grade %d).", npc:GetName(), name,
			(#plan.gained > 0) and (": " .. table.concat(plan.gained, ", ")) or "", #plan.broke, (#plan.broke == 1) and "" or "s", plan.grade));
	end);
	if SRF.Chart ~= nil and SRF.Chart.IsOpen() then pcall(SRF.Chart.Refresh); end
	return plan;
end

--------------------------------------------------------------------------
-- The technique: aimed at an item lying in the world.
--------------------------------------------------------------------------
local tb = GameMain:GetMod("MagicHelper"):GetMagic("SRF_Magic_Overeat");

function tb:TargetCheck(k, t)
	if t == nil or t.ThingType ~= XW.g_emThingType.Item then
		self:SetCheckMsg("Choose an item above the devour limit.");
		return false;
	end
	local plan = O.Plan(self.bind, t);
	if not plan.ok then
		self:SetCheckMsg(plan.why);
		return false;
	end
	-- the numbers before the click
	local lines = {};
	for _, l in ipairs(plan.effects) do lines[#lines + 1] = l[1]; end
	self:SetCheckMsg(table.concat(lines, "\n"));
	return true;
end

function tb:MagicEnter(IDs, IsThing)
	self.TargetID = IDs[0];
	self.target = ThingMgr:FindThingByID(self.TargetID);
	self.need = nil;
end

function tb:MagicStep(dt, duration)
	if self.target == nil then return -1; end
	if self.need == nil then
		local plan = O.Plan(self.bind, self.target, true);
		if not plan.ok then return -1; end
		self.need = plan.seconds;
	end
	self:SetProgress(duration / self.need);
	return (duration >= self.need) and 1 or 0;
end

function tb:MagicLeave(success)
	if success ~= true or self.target == nil then return; end
	local npc, item = self.bind, self.target;
	SRF.Util.Try("Overeat.Do", function() O.Do(npc, item, true); end);
end

function tb:OnLoadData(tbData, IDs, IsThing)
	self.TargetID = IDs[0];
	self.target = ThingMgr:FindThingByID(self.TargetID);
end

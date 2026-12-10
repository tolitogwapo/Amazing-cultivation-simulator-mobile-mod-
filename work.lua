-- Shatter & Reforge: orders. Everything that improves the body takes time,
-- the way Remold does: the cultivator sits and refines (technique
-- SRF_Magic_Refine), one order after another. An order is paid for when it is
-- given. Its progress lives in the save record, so an interruption loses
-- nothing, and an idle cultivator goes back to it.
SRF = SRF or {};
local W = SRF.Work or {};
SRF.Work = W;

W.MAGIC = "SRF_Magic_Refine";
-- techniques every body cultivator in the loop is taught (the laws of this mod list them too)
W.TAUGHT = { "SRF_Magic_Refine", "SRF_Magic_Overeat" };
W.BASE = { quench = 20, overeat = 30, infuse = 45, imprint = 60, purge = 60, settle = 60, ascend = 180 };
W.QUEUE_MAX = 6;
W.REFUND_UNTIL = 0.1;          -- an order cancelled before this share is done gives its price back
W.TITLE = { quench = "Dressing", infuse = "Infusing", imprint = "Imprinting", purge = "Purging", settle = "Settling the flesh", overeat = "Overeating", ascend = "Ascending" };
-- Settle the Flesh: paid from the Practice need (what Remold spends), more with each star
W.SETTLE_COST = 20;
W.SETTLE_DROP = 30;
W.casting = W.casting or {};   -- character id -> true while the technique runs
W.issued = W.issued or {};

local PRACTICE = CS.XiaWorld.g_emNeedType.Practice;

-- Game seconds an order takes: Remold's own formula and Remold's own speed property.
function W.Seconds(npc, kind, rarity, level)
	local speed = 1;
	pcall(function() speed = npc:GetProperty("BodyPratice_QuenchingSpeed"); end);
	if speed == nil or speed <= 0 then speed = 1; end
	local rt = (SRF.Ess ~= nil and SRF.Ess.RARITY_TIME[rarity or 1]) or 1;
	return (W.BASE[kind] or 45) * rt * (1 + 0.1 * (level or 1)) / speed;
end

function W.Count(rec)
	return ((rec.work ~= nil) and 1 or 0) + #(rec.queue or {});
end

function W.Progress(rec)
	local o = rec.work;
	if o == nil or (o.need or 0) <= 0 then return 0; end
	return SRF.Util.Clamp(o.done / o.need, 0, 1);
end

-- True when an order of this kind is running or waiting.
function W.Has(rec, kind)
	if rec.work ~= nil and rec.work.kind == kind then return true; end
	for _, o in ipairs(rec.queue or {}) do
		if o.kind == kind then return true; end
	end
	return false;
end

-- "Infusing Fire Essence into the Heart"
function W.Text(npc, o)
	local what = W.TITLE[o.kind] or o.kind;
	if o.kind == "ascend" then
		local ord = SRF.Ascend ~= nil and SRF.Ascend.ORDINAL[o.level or 0] or nil;
		return ord and string.format("%s to the %s star", what, string.lower(ord)) or what;
	end
	local ess = (o.item ~= nil and SRF.Ess ~= nil) and SRF.Ess.Title(o.item) or nil;
	local part = nil;
	if o.part ~= nil then
		part = o.part;
		pcall(function() part = tostring(npc.PropertyMgr.BodyData:GetPart(o.part).def.DisplayName); end);
	end
	if o.kind == "purge" then return string.format("%s the %s vein of the %s", what, ess or "?", part or "?"); end
	if o.kind == "quench" then return string.format("%s the %s with %s", what, part or "wound", ess or "?"); end
	if ess ~= nil and part ~= nil then return string.format("%s %s into the %s", what, ess, part); end
	if ess ~= nil then return string.format("%s %s", what, ess); end
	return what;
end

-- What an order was paid with: { { item, n } } (orders saved by an older build carry one item and a count).
local function paysOf(o)
	if o.pays ~= nil then return o.pays; end
	if o.pay ~= nil and (o.cost or 0) > 0 then return { { item = o.pay, n = o.cost } }; end
	return {};
end

-- Gives an order from a plan (Ess.Plan*, Work.PlanSettle, Ascend.Plan). Pays now. Returns true, or false and why.
-- A plan pays with `pays` = { { item, n } }, or with `cost` of `pay` (or of `item`); `jing` is taken from the Practice need.
function W.Order(npc, plan)
	if plan == nil or not plan.ok then return false, plan and plan.why or "no plan"; end
	local rec = SRF.Data.Rec(npc, true);
	rec.queue = rec.queue or {};
	if W.Count(rec) >= W.QUEUE_MAX then return false, string.format("%d orders are waiting already.", W.QUEUE_MAX); end
	local bp = npc.PropertyMgr.Practice.BodyPracticeData;
	local pays = plan.pays;
	if pays == nil then
		pays = {};
		local pay = plan.pay or plan.item;
		if pay ~= nil and (plan.cost or 0) > 0 then pays[1] = { item = pay, n = plan.cost }; end
	end
	for _, p in ipairs(pays) do
		local have = 0;
		pcall(function() have = bp:GetQuenchingItemCount(p.item); end);
		if have < p.n then return false, "The essence is not in the stock."; end
	end
	local jing = plan.jing or 0;
	if jing > 0 then
		local have = 0;
		pcall(function() have = npc.Needs:GetNeedValue(PRACTICE); end);
		if have < jing then return false, "Not enough Essence."; end
	end
	for _, p in ipairs(pays) do
		local paid = false;
		pcall(function() paid = bp:CostQuenchingItem(p.item, p.n); end);
		if not paid then return false, "The essence could not be taken from the stock."; end
	end
	if jing > 0 then pcall(function() npc.Needs:AddNeedValue(PRACTICE, -jing); end); end
	local o = { kind = plan.kind, part = plan.part, item = plan.item, level = plan.level, need = plan.seconds, done = 0,
		pays = pays, jing = jing, rar = (plan.item ~= nil and SRF.Ess ~= nil) and SRF.Ess.Rarity(plan.item) or 1 };
	if rec.work == nil then rec.work = o; else rec.queue[#rec.queue + 1] = o; end
	W.Start(npc);
	return true;
end

-- Cancels the running order (index 0) or a waiting one (1 ..). Returns how much was given back, and the order.
function W.Cancel(npc, index)
	local rec = SRF.Data.Rec(npc, true);
	rec.queue = rec.queue or {};
	local o = nil;
	if index == 0 then
		o = rec.work;
		rec.work = table.remove(rec.queue, 1);
	else
		o = table.remove(rec.queue, index);
	end
	if o == nil then return 0; end
	local back = 0;
	if o.need <= 0 or o.done / o.need < W.REFUND_UNTIL then
		for _, p in ipairs(paysOf(o)) do
			pcall(function() npc.PropertyMgr.Practice.BodyPracticeData:AddQuenchingItem(p.item, p.n); end);
			back = back + p.n;
		end
		if (o.jing or 0) > 0 then
			pcall(function() npc.Needs:AddNeedValue(PRACTICE, o.jing); end);
			back = back + o.jing;
		end
	end
	return back, o;
end

-- Settle the Flesh: the store Remold spends (the Practice need) is spent on quieting Wildness.
-- Returns { ok, why, kind, jing, have, seconds, effects }.
function W.PlanSettle(npc)
	local rec = SRF.Data.Rec(npc, true);
	local plan = { ok = true, kind = "settle", effects = {} };
	plan.jing = W.SETTLE_COST * (1 + (rec.stars or 0));
	plan.have = 0;
	pcall(function() plan.have = npc.Needs:GetNeedValue(PRACTICE); end);
	plan.seconds = W.Seconds(npc, "settle", 1, 1);
	local wild = rec.wild or 0;
	plan.effects[1] = { string.format("Wildness %d to %d.", math.floor(wild + 0.5), math.floor(math.max(0, wild - W.SETTLE_DROP) + 0.5)), "good" };
	if wild < 1 then plan.ok = false; plan.why = "The flesh is quiet: there is no Wildness to settle."; end
	if W.Has(rec, "settle") then plan.ok = false; plan.why = "It is ordered already."; end
	if plan.have < plan.jing then
		plan.ok = false;
		plan.why = plan.why or string.format("It takes %d of the Essence that Remold spends; %d held.", plan.jing, math.floor(plan.have));
	end
	return plan;
end

-- True for a few seconds after a blow reached the character. (The game's own "fighting" flag stays up for as long
-- as anything hostile is on the map, which would keep a cultivator from ever sitting down.)
function W.UnderAttack(npc)
	local h = SRF.Breaks ~= nil and SRF.Breaks.lastHit[npc.ID] or nil;
	return h ~= nil and (SRF.Sched.now - h.t) < 10;
end

-- The techniques of this mod that every body cultivator in the loop knows.
function W.Teach(npc)
	pcall(function()
		local pr = npc.PropertyMgr.Practice;
		for _, name in ipairs(W.TAUGHT) do
			if not pr:CheckMagic(name) then pr:AddMagic(name); end
		end
	end);
end

-- Sends the cultivator to refine, if there is something to do and they are not at it already.
function W.Start(npc)
	local rec = SRF.Data.Rec(npc, true);
	if W.Count(rec) == 0 or W.casting[npc.ID] then return false; end
	if W.UnderAttack(npc) or npc.IsDeath then return false; end
	W.Teach(npc);
	local ok = pcall(function()
		local keys = CS.System.Collections.Generic.List(CS.System.Int32)();
		keys:Add(npc.Key);
		local cmd = npc:AddCommand("MagicNormal", keys, false, W.MAGIC);
		cmd.WorkParam3 = W.MAGIC;
	end);
	W.issued[npc.ID] = SRF.Sched.now;
	return ok;
end

local KIND_COLOR = { settle = { 0.70, 0.45, 0.95 }, ascend = { 1.00, 0.86, 0.50 } };

local function fx(name, npc, o, extra)
	if not SRF.Settings.fx or SRF.Fx == nil or not SRF.Fx.ready then return; end
	local key = (o.item ~= nil and SRF.Ess.DEF[o.item] ~= nil) and SRF.Ess.DEF[o.item].fam or nil;
	local fam = key and SRF.Ess.FAM[key] or nil;
	local ctx = { fam = key, part = o.part or "Chest", color = fam and fam.c or KIND_COLOR[o.kind] or { 0.9, 0.85, 0.6 }, power = (o.kind == "ascend") and 4 or (o.rar or 1),
		accent = fam and fam.fx or ((o.kind == "ascend") and "pillar" or "mote"), kind = o.kind };
	if extra ~= nil then for k, v in pairs(extra) do ctx[k] = v; end end
	pcall(function() SRF.Fx.Play(name, npc, ctx); end);
end

function W.Finish(npc, rec, o)
	local ok = true;
	if o.kind == "ascend" then
		-- the Ascension tells its own story: effect, message and ceremony (core/ascend.lua)
		SRF.Util.Try("Ascend.Finish", function() SRF.Ascend.Finish(npc, rec, o); end);
		rec.lastWork = { kind = o.kind, level = o.level, at = SRF.Sched.now, ok = true };
		if SRF.Chart ~= nil and SRF.Chart.IsOpen() then pcall(SRF.Chart.Refresh); end
		return;
	end
	if o.kind == "settle" then
		rec.wild = math.max(0, (rec.wild or 0) - W.SETTLE_DROP);
		rec.wildStep = (rec.wild < 15) and 0 or rec.wildStep;
	elseif SRF.Ess ~= nil then
		ok = SRF.Ess.Apply(npc, rec, o);
	end
	fx((o.kind == "purge") and "refine_purge" or "refine_done", npc, o);
	rec.lastWork = { kind = o.kind, part = o.part, item = o.item, level = o.level, at = SRF.Sched.now, ok = ok };
	pcall(function()
		world:AddMsg(string.format("%s: %s, done.%s", npc:GetName(), string.lower(string.sub(W.Text(npc, o), 1, 1)) .. string.sub(W.Text(npc, o), 2),
			ok and "" or " The wound had already closed; the essence is spent."));
	end);
	if SRF.Chart ~= nil and SRF.Chart.IsOpen() then pcall(SRF.Chart.Refresh); end
end

-- One step of the technique. Returns 0 to go on, 1 when nothing is left.
function W.Step(npc, rec, dt)
	rec.queue = rec.queue or {};
	local o = rec.work;
	if o == nil then
		o = table.remove(rec.queue, 1);
		rec.work = o;
		if o == nil then return 1; end
	end
	if o.done <= 0 then fx("refine_begin", npc, o); end
	o.done = o.done + dt;
	o.beat = (o.beat or 0) + dt;
	if o.beat >= 1.6 then
		o.beat = 0;
		fx("refine_pulse", npc, o, { progress = o.done / o.need });
	end
	if o.done >= o.need then
		-- the order leaves the record before it is applied: an Ascension pauses the game and must not run twice
		rec.work = table.remove(rec.queue, 1);
		W.Finish(npc, rec, o);
		if rec.work == nil then return 1; end
	end
	return 0;
end

-- An idle cultivator with an unfinished order goes back to it.
function W.Tick()
	if SRF.Core == nil then return; end
	for id, npc in pairs(SRF.Core.tracked) do
		local rec = SRF.Data.Rec(npc, false);
		if rec ~= nil and not rec.enemy then
			if not W.taught[id] then W.taught[id] = true; W.Teach(npc); end
			if W.Count(rec) > 0 and not W.casting[id] and SRF.Sched.now - (W.issued[id] or -100) > 12 then W.Start(npc); end
		end
	end
end

function W.Arm()
	W.casting = {};
	W.issued = {};
	W.taught = {};
	local acc = 0;
	SRF.Sched.Every(function(age, dt)
		acc = acc + dt;
		if acc >= 4 then acc = 0; SRF.Util.Try("Work.Tick", W.Tick); end
		return false;
	end, nil, "Work.Tick");
end
W.taught = W.taught or {};

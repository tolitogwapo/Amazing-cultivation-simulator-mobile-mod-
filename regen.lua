-- Shatter & Reforge: regeneration engine.
-- Heals injuries directly, on top of the vanilla self-healing, and pays for it
-- from the character's Vitality. Also regrows lost parts.
SRF = SRF or {};
local G = SRF.Regen or {};
SRF.Regen = G;

SRF.Data = SRF.Data or {};
local Data = SRF.Data;
local XW = CS.XiaWorld;

local LIFE_ESSENCE = {
	{ item = "Item_BodyPractice_ShengMingLv1", vit = 5 },
	{ item = "Item_BodyPractice_ShengMingLv2", vit = 60 },
	-- the rarest kind is also what a Star Ascension is paid with: it is only burned for Vitality when the player allows it (rec.drawRare)
	{ item = "Item_BodyPractice_ShengMingLv3", vit = 500, rare = true },
};

-- Vitality income: a slow natural trickle, and life essence drawn from the
-- character's own stock when the pool runs low.
-- Food is turned into Vitality while the pool is not full: the body eats to
-- rebuild. It stops short of starving the character.
G.FOOD_FLOOR = 30;     -- never draw food below this
G.FOOD_RATE = 0.12;    -- food drawn per game second
G.FOOD_YIELD = 2.5;    -- Vitality per point of food

-- Vitality that did not fit in the pool is kept, up to five pools, and flows back in.
G.RESERVE_POOLS = 5;
G.RESERVE_FLOW = 5;      -- Vitality a second from the reserve into the pool

-- Breathing the way the game's body cultivators do (the Breathe job) also feeds the pool and quiets the flesh.
G.BREATH_VIT = 2.0;      -- Vitality a second, times the game's own three breathing factors (Qi of the place, mood, time spent there)
G.tuna = G.tuna or {};           -- character id -> the game's breathing clock when last seen
G.breathing = G.breathing or {}; -- character id -> Vitality a second gained from breathing right now (nil when not breathing)

-- Vitality a second this character would gain from breathing where they stand.
function G.BreathRate(npc)
	local k = 1;
	pcall(function()
		local bp = npc.PropertyMgr.Practice.BodyPracticeData;
		k = bp:TunaLingEffect(0) * bp:TunaMindStateEffect() * bp:TunaGridEffect();
	end);
	return G.BREATH_VIT * k;
end

function G.ReserveMax(rec)
	return Data.VitMax(rec) * G.RESERVE_POOLS;
end

function G.Income(npc, rec, dt)
	local max = Data.VitMax(rec);
	rec.vit = math.min(max, (rec.vit or 0) + 0.04 * dt);
	-- the game's breathing clock only moves while the character is breathing
	local keep = nil;
	pcall(function() keep = npc.PropertyMgr.Practice.BodyPracticeData.LTunaKeep; end);
	local id = npc.ID;
	local last = G.tuna[id];
	G.tuna[id] = keep;
	if keep ~= nil and last ~= nil and keep > last then
		local rate = G.BreathRate(npc);
		G.breathing[id] = rate;
		rec.vit = math.min(max, rec.vit + rate * dt);
		if SRF.Wild ~= nil and (rec.wild or 0) > 0 then
			rec.wild = math.max(0, rec.wild - SRF.Wild.DECAY * (1 + SRF.Func.Get(rec, "sink")) * dt);
		end
	else
		G.breathing[id] = nil;
	end
	local held = rec.reserve or 0;
	if held > 0 and rec.vit < max then
		local take = math.min(held, max - rec.vit, G.RESERVE_FLOW * dt);
		rec.vit = rec.vit + take;
		rec.reserve = held - take;
	end
	if rec.vit < max - 1 then
		pcall(function()
			local F = XW.g_emNeedType.Food;
			local food = npc.Needs:GetNeedValue(F);
			local path = SRF.Reforge.PathOf(npc);
			local way = (path ~= nil) and SRF.Paths.by[path] or nil;
			local hunger = (way ~= nil and way.FOOD) or 1;
			local yield = G.FOOD_YIELD * ((way ~= nil and way.YIELD ~= nil) and way.YIELD(rec) or 1) * (1 + SRF.Func.Get(rec, "food"));
			local take = math.min(G.FOOD_RATE * hunger * dt, food - G.FOOD_FLOOR, (max - rec.vit) / yield);
			if take > 0 then
				npc.Needs:AddNeedValue(F, -take);
				rec.vit = rec.vit + take * yield;
			end
		end);
	end
	-- life essence: the smallest kind held is drawn first; what the pool cannot take goes to the reserve
	if rec.vit < max * 0.5 and (rec.reserve or 0) <= 0 then
		local bp = npc.PropertyMgr.Practice.BodyPracticeData;
		for _, e in ipairs(LIFE_ESSENCE) do
			local have = 0;
			pcall(function() have = bp:GetQuenchingItemCount(e.item); end);
			local over = math.max(0, rec.vit + e.vit - max);
			if have > 0 and over <= G.ReserveMax(rec) and (not e.rare or rec.drawRare == true) then
				local ok = false;
				pcall(function() ok = bp:CostQuenchingItem(e.item, 1); end);
				if ok then
					rec.vit = rec.vit + e.vit - over;
					rec.reserve = (rec.reserve or 0) + over;
					break;
				end
			end
		end
	end
end

-- How fast this character closes a wound of one kind (injury progress a second,
-- awake, without a surge) and what each point of Vitality cost is multiplied by.
function G.Pace(npc, rec, kind)
	local rung = Data.Rung(rec);
	local step = (Data.RUNG_RATE[rung] - Data.RUNG_RATE[0]) * (1 + SRF.Func.Get(rec, "heal"));
	local costK = 1;
	local path = SRF.Reforge.PathOf(npc);
	local P = SRF.Paths;
	if path ~= nil and P ~= nil and P.RegenMult ~= nil then
		step = step * P.RegenMult(npc, rec, path) * P.KindMult(path, kind);
		costK = P.CostMult(npc, rec, path);
	end
	costK = costK * (1 - SRF.Func.Get(rec, "cost"));
	return step + Data.RUNG_RATE[0], costK;
end

local function valueAt(d, p)
	local vmin = (d.ValueMin > 0) and d.ValueMin or d.def.ValueMin;
	local vmax = (d.ValueMax > 0) and d.ValueMax or d.def.ValueMax;
	return vmin + (vmax - vmin) * p;
end

-- One step of healing for one character. dt is game seconds.
function G.Tick(npc, rec, dt)
	if npc.IsDeath then return; end
	G.Income(npc, rec, dt);
	local rung = Data.Rung(rec);
	local extra = Data.RUNG_RATE[rung] - Data.RUNG_RATE[0];
	if extra <= 0 then return; end
	local asleep = false;
	pcall(function() asleep = npc.IsSleeping; end);
	local step = extra * dt * (asleep and 1.4 or 1.0) * (1 + SRF.Func.Get(rec, "heal"));
	-- every path mends at its own pace, and pays its own price for it
	local path = SRF.Reforge.PathOf(npc);
	local P = SRF.Paths;
	local costK = 1;
	if path ~= nil and P ~= nil and P.RegenMult ~= nil then
		step = step * P.RegenMult(npc, rec, path);
		costK = P.CostMult(npc, rec, path);
	end
	costK = costK * (1 - SRF.Func.Get(rec, "cost"));
	-- what one wound alone restores in a second at this pace: the measure of control (core/wild.lua)
	local one = (step / dt) * 0.9;
	if rec.surge ~= nil then
		if SRF.Combat.Now() < rec.surge.t then
			step = step * (rec.surge.mult or 5);
		else
			rec.surge = nil;
		end
	end
	local bd = npc.PropertyMgr.BodyData;
	local scar = XW.g_emDamageLable.OldScar;

	local list = {};
	SRF.Util.EachDict(bd.m_DamageID, function(id, d)
		if d.IsVaild and d.def.Lable ~= scar then list[#list + 1] = d; end
	end);
	local healed, lastPart = 0, nil;
	for _, d in ipairs(list) do
		local p = d:GetProgress();
		local mine = step;
		if path ~= nil and P ~= nil and P.KindMult ~= nil then
			local t = rec.open[tostring(d.ID)];
			mine = step * P.KindMult(path, t and t.kind or nil);
		end
		-- leave the last sliver to the game so its own healing hooks still run
		local np = math.max(0.004, p - mine);
		if np < p then
			local o = rec.open[tostring(d.ID)];
			local sealed = false;
			if o ~= nil then
				local part = rec.parts[o.part];
				sealed = part ~= nil and part.sealed == true;
			end
			local riot = (o ~= nil and o.def == "SRF_Dmg_FleshRiot");
			if riot then
				-- flesh that keeps growing: it only gives way while the part is sealed, and slowly
				if sealed then
					o.hold = math.max(0.004, (o.hold or p) - 0.004 * dt);
				else
					o.hold = math.max(o.hold or p, p);
				end
				if math.abs(p - o.hold) > 0.0005 then bd:UpdateDamageP(d, o.hold); end
			elseif sealed then
				-- a sealed part is held as broken as it was when the seal was set
				o.hold = o.hold or p;
				if p < o.hold then bd:UpdateDamageP(d, o.hold); end
			else
				if o ~= nil then o.hold = nil; end
				local kind = o and o.kind or nil;
				local cost = (valueAt(d, p) - valueAt(d, np)) * (Data.HEAL_COST[kind or "Flesh"] or 10) * costK;
				if rec.vit >= cost then
					rec.vit = rec.vit - cost;
					bd:UpdateDamageP(d, np);
					healed = healed + (valueAt(d, p) - valueAt(d, np));
					lastPart = o and o.part or lastPart;
				elseif rec.burn then
					healed = healed + (valueAt(d, p) - valueAt(d, np)) * 1.5;   -- forced growth is the least controlled
					lastPart = o and o.part or lastPart;
					-- Burn Life: lifespan pays for what Vitality cannot
					rec.vit = 0;
					bd:UpdateDamageP(d, np);
					pcall(function() npc.PropertyMgr:ModifierProperty("MaxAge", -cost * 0.02, 0, 0, 0); end);
				end
			end
		end
	end

	if SRF.Wild ~= nil then SRF.Wild.Feed(npc, rec, healed, dt, lastPart, one); end

	G.Regrow(npc, rec, bd, rung, dt);
end

-- Lost parts grow back from rung 3 (limbs) and rung 4 (organs).
function G.Regrow(npc, rec, bd, rung, dt)
	if bd.RemovedParts.Count == 0 then return; end
	local removed = {};
	SRF.Util.EachList(bd.RemovedParts, function(p) removed[tostring(p.def.Name)] = p; end);
	for name, p in pairs(removed) do
		local parent = p.Parent;
		local parentLost = parent ~= nil and parent.def ~= nil and removed[tostring(parent.def.Name)] ~= nil;
		local kind = Data.KindName(p.def.Kind);
		if not parentLost and kind ~= nil then
			local need = (kind == "Organ") and 4 or 3;
			local part = Data.Part(rec, name);
			if part.lost == nil then
				part.lost = { src = "other", mark = "Blade", grade = 2, prog = 0, u = 0 };
			end
			if rung >= need and not part.sealed then
				local total = Data.REGROW_COST[kind];
				local dp = (Data.RUNG_RATE[rung] / 6) * dt;
				local cost = total * dp;
				if rec.vit >= cost then
					rec.vit = rec.vit - cost;
					part.lost.prog = part.lost.prog + dp;
					if part.lost.prog >= 1 then
						local lost = part.lost;
						part.lost = nil;
						bd:RevivePart(name);
						if SRF.Reforge ~= nil then SRF.Reforge.AwardRegrown(npc, rec, name, lost, kind); end
						if SRF.Core ~= nil and SRF.Core.Feedback ~= nil then SRF.Core.Feedback(npc, "regrown", { part = name, kind = kind }); end
					end
				end
			end
		end
	end
end

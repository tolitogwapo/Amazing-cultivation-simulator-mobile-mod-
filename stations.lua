-- Shatter & Reforge: tempering stations.
-- A station is a building; tempering at one is a technique aimed at it. The
-- cultivator sits by the station and, on a steady beat, the station breaks one
-- part of the body with its element at the intensity the character's plan
-- asks for. The regeneration engine heals what it breaks, and the usual rules
-- score it.
SRF = SRF or {};
local St = SRF.Stations or {};
SRF.Stations = St;

St.DEFS = {
	SRF_Building_Station_Thunder = { key = "Thunder", mark = "Thunder", dmg = "SRF_Dmg_StationThunder", fx = "thunder_strike", title = "Lightning Pool" },
	SRF_Building_Station_Flame = { key = "Flame", mark = "Flame", dmg = "SRF_Dmg_StationFlame", fx = "station_flame", title = "Magma Crucible" },
	SRF_Building_Station_Frost = { key = "Frost", mark = "Frost", dmg = "SRF_Dmg_StationFrost", fx = "station_frost", title = "Frost-Marrow Spring" },
	SRF_Building_Station_Venom = { key = "Venom", mark = "Venom", dmg = "SRF_Dmg_StationVenom", fx = "station_venom", title = "Hundred-Venom Cauldron" },
	SRF_Building_Station_Weight = { key = "Weight", mark = "Weight", dmg = "SRF_Dmg_StationWeight", fx = "station_weight", title = "Mountain-Pressing Dais" },
	SRF_Building_Station_Blade = { key = "Blade", mark = "Blade", dmg = "SRF_Dmg_StationBlade", fx = "station_blade", title = "Iron-Forest Posts" },
	SRF_Building_Station_Spirit = { key = "Spirit", mark = "Spirit", dmg = "SRF_Dmg_StationSpirit", fx = "station_spirit", title = "Spirit-Scouring Vortex" },
	SRF_Building_Station_Furnace = { key = "Furnace", mark = "Furnace", dmg = "SRF_Dmg_StationFurnace", fx = "station_furnace", title = "Glutton's Hearth", kind = "Organ" },
	SRF_Building_Station_Ash = { key = "Ash", mark = "Ash", dmg = "SRF_Dmg_StationAsh", fx = "station_ash", title = "Nirvana Pyre" },
};
St.ORDER = { "SRF_Building_Station_Thunder", "SRF_Building_Station_Flame", "SRF_Building_Station_Frost", "SRF_Building_Station_Venom",
	"SRF_Building_Station_Weight", "SRF_Building_Station_Blade", "SRF_Building_Station_Spirit", "SRF_Building_Station_Furnace", "SRF_Building_Station_Ash" };
St.PULSE = 8;                 -- game seconds between two breaks
St.TARGETS = { "focus", "least", "Bone", "Flesh", "Organ" };
St.TARGET_TITLE = { focus = "Focus parts", least = "Least reforged", Bone = "Bones", Flesh = "Flesh", Organ = "Organs" };
St.DURATIONS = { 60, 120, 300, 600 };
St.built = St.built or {};    -- thing id -> building
-- Fuel: an essence of the station's own mark, burned from the cultivator's stock. One essence feeds ten beats, and
-- while it burns every beat lands at the stage's ceiling plus 1, 2, 3 or 4 by the essence's rarity.
St.FUEL = { "off", "common", "rare" };
St.FUEL_TITLE = { off = "No fuel", common = "Common first", rare = "Rarest first" };
St.FUEL_BEATS = 10;
St.GRADE_MAX = 13;

-- The plan a character tempers by.
function St.Plan(rec)
	rec.plan = rec.plan or { intensity = 1, target = "least", duration = 120 };
	return rec.plan;
end

-- The harshest intensity a character may ask a station for.
function St.MaxIntensity(npc)
	return SRF.Util.Clamp(SRF.Combat.StageOf(npc) * 2 + 1, 3, 9);
end

local function defOf(thing)
	local name = nil;
	pcall(function() name = tostring(thing.def.Name); end);
	return name and St.DEFS[name] or nil, name;
end
St.DefOf = defOf;

function St.IsWorking(thing)
	local ok, yes = pcall(function() return thing.BuildingState == CS.XiaWorld.g_emBuildingState.Working; end);
	return ok and yes;
end

-- Finished stations on the map, by def name.
function St.Built()
	local out = {};
	for id, thing in pairs(St.built) do
		local alive = false;
		pcall(function() alive = thing ~= nil and not thing:Equals(nil) and thing.IsValid; end);
		if alive and St.IsWorking(thing) then
			local _, name = defOf(thing);
			if name ~= nil then
				out[name] = out[name] or {};
				table.insert(out[name], thing);
			end
		else
			if not alive then St.built[id] = nil; end
		end
	end
	return out;
end

-- The essence of the character's stock that would feed a station, by the plan's choice: { item, count, def, rar } or nil.
-- Destiny Life Essence is what a Star Ascension is paid with: it only burns when the player has allowed it to be drawn.
function St.FuelFor(npc, rec, def)
	local plan = St.Plan(rec);
	if plan.fuel == nil or plan.fuel == "off" or SRF.Ess == nil then return nil; end
	local best = nil;
	for _, s in ipairs(SRF.Ess.Stock(npc)) do      -- rarest first
		local d = s.def;
		local mark = d.mark or SRF.Ess.FAM[d.fam].mark;
		local kept = (s.item == "Item_BodyPractice_ShengMingLv3") and rec.drawRare ~= true;
		if mark == def.mark and not d.cosmic and not kept then
			if best == nil or (plan.fuel == "common" and s.rar <= best.rar) then best = s; end
		end
	end
	return best;
end

-- The grade a beat lands at, and the fuel it burns (nil without). `spend` takes the essence and counts the beat.
function St.Grade(npc, rec, def, plan, spend)
	local cap = St.MaxIntensity(npc);
	local i = SRF.Util.Clamp(plan.intensity or 1, 1, cap);
	if plan.fuel == nil or plan.fuel == "off" then return i, nil; end
	rec.fuel = rec.fuel or {};
	local f = rec.fuel[def.key];
	if f == nil or (f.left or 0) <= 0 then
		local s = St.FuelFor(npc, rec, def);
		if s == nil then return i, nil; end
		if not spend then return math.min(St.GRADE_MAX, cap + s.rar), { item = s.item, rar = s.rar, left = St.FUEL_BEATS, held = s.count, fresh = true }; end
		local ok = false;
		pcall(function() ok = npc.PropertyMgr.Practice.BodyPracticeData:CostQuenchingItem(s.item, 1); end);
		if not ok then return i, nil; end
		f = { item = s.item, rar = s.rar, left = St.FUEL_BEATS };
		rec.fuel[def.key] = f;
	end
	if spend then f.left = f.left - 1; end
	return math.min(St.GRADE_MAX, cap + f.rar), f;
end

-- One beat of a station on one cultivator. Returns the part broken or nil.
function St.Pulse(npc, def, plan)
	local rec = SRF.Data.Rec(npc, true);
	local C = SRF.Combat;
	local part = nil;
	if plan.target == "focus" then
		part = C.PickPart(npc, rec, nil, 0.45);
	elseif plan.target == "Bone" or plan.target == "Flesh" or plan.target == "Organ" then
		part = C.PickPart(npc, rec, plan.target, 0.45);
	else
		part = C.PickPart(npc, rec, def.kind, 0.45);
	end
	if part == nil then return nil; end
	local i, fuel = St.Grade(npc, rec, def, plan, true);
	local p = SRF.Util.Clamp(0.22 + 0.07 * i + math.random() * 0.12, 0.2, 0.96);
	local d = SRF.Breaks.Inflict(npc, part.name, def.dmg, p, { src = "station", mark = def.mark, grade = i });
	if d == nil then return nil; end
	if SRF.Settings.fx and SRF.Fx ~= nil and SRF.Fx.ready then
		pcall(function() SRF.Fx.Play(def.fx, npc, { part = part.name }); end);
		if fuel ~= nil then
			-- the essence burning in the station's fire
			local fam = SRF.Ess.FAM[SRF.Ess.DEF[fuel.item].fam];
			pcall(function() SRF.Fx.Play("refine_pulse", npc, { part = part.name, color = fam.c, power = fuel.rar, accent = fam.fx, progress = 1 }); end);
		end
	end
	return part, i, fuel;
end

-- What one beat of a station would do under the character's plan, without doing it.
-- The beat lands somewhere in a range; the middle is shown. Where several parts
-- are equally due, one of them is shown.
-- Returns { intensity, fuel, beats, mark, part, value, band, est, vit, seconds }.
function St.PlanBeat(npc, defName)
	local def = St.DEFS[defName];
	local rec = SRF.Data.Rec(npc, true);
	local plan = St.Plan(rec);
	local C = SRF.Combat;
	local i, fuel = St.Grade(npc, rec, def, plan, false);
	local out = { intensity = i, fuel = fuel, beats = math.floor((plan.duration or 120) / St.PULSE), mark = def.mark, title = def.title };
	local part = nil;
	if plan.target == "focus" then
		part = C.PickPart(npc, rec, nil, 0.45);
	elseif plan.target == "Bone" or plan.target == "Flesh" or plan.target == "Organ" then
		part = C.PickPart(npc, rec, plan.target, 0.45);
	else
		part = C.PickPart(npc, rec, def.kind, 0.45);
	end
	if part == nil then return out; end
	local p = SRF.Util.Clamp(0.22 + 0.07 * i + 0.06, 0.2, 0.96);
	local vmin, vmax = 0.1, 0.99;
	pcall(function()
		local d = CS.XiaWorld.NpcMgr.Instance:GetDamageDef(def.dmg);
		vmin, vmax = d.ValueMin, d.ValueMax;
	end);
	out.part = part;
	out.value = vmin + (vmax - vmin) * p;
	local sev, band = SRF.Breaks.Severity(out.value);
	out.band = band;
	out.est = SRF.Reforge.Estimate(npc, rec, { part = part.name, kind = part.kind, src = "station", mark = def.mark, grade = i }, sev);
	local pace, costK = SRF.Regen.Pace(npc, rec, part.kind);
	out.vit = out.value * (SRF.Data.HEAL_COST[part.kind] or 10) * costK;
	out.seconds = p / pace;
	return out;
end

-- Sends a character to temper at the nearest finished station of a kind.
function St.Go(npc, defName)
	local list = St.Built()[defName];
	if list == nil or #list == 0 then return false, "none built"; end
	local best, bestD = nil, 1e18;
	for _, thing in ipairs(list) do
		local d = 0;
		pcall(function() d = CS.XiaWorld.GridMgr.Inst:sqrDistance(npc.Key, thing.Key); end);
		if d < bestD then best, bestD = thing, d; end
	end
	local ok, why = SRF.Combat.MayBreak(npc, SRF.Data.Rec(npc, true));
	if not ok then return false, why; end
	local keys = CS.System.Collections.Generic.List(CS.System.Int32)();
	keys:Add(best.ID);
	local cmd = npc:AddCommand("MagicNormal", keys, true, "SRF_Magic_Temper");
	cmd.WorkParam3 = "SRF_Magic_Temper";
	return true;
end

--------------------------------------------------------------------------
-- The building: it only needs to be findable.
--------------------------------------------------------------------------
local tbThing = GameMain:GetMod("ThingHelper"):GetThing("SRF_Station");

function tbThing:OnInit()
	if self.it ~= nil then St.built[self.it.ID] = self.it; end
end

function tbThing:OnPutDown()
	if self.it ~= nil then St.built[self.it.ID] = self.it; end
end

function tbThing:OnPickUp()
	if self.it ~= nil then St.built[self.it.ID] = nil; end
end

function tbThing:OnDeath()
	if self.it ~= nil then St.built[self.it.ID] = nil; end
end

function tbThing:OnStep(dt)
	if self.it ~= nil and St.built[self.it.ID] == nil then St.built[self.it.ID] = self.it; end
end

--------------------------------------------------------------------------
-- The technique
--------------------------------------------------------------------------
local tbMagic = GameMain:GetMod("MagicHelper"):GetMagic("SRF_Magic_Temper");

function tbMagic:Init()
	self.acc = 0;
	self.broke = 0;
end

function tbMagic:EnableCheck(npc)
	local ok, why = SRF.Combat.MayBreak(npc, SRF.Data.Rec(npc, true));
	if not ok then
		self:SetCheckMsg("Stopped by this character's breaking limits (" .. tostring(why) .. ").");
		return false;
	end
	return true;
end

function tbMagic:TargetCheck(k, t)
	if t == nil or defOf(t) == nil then
		self:SetCheckMsg("Choose a tempering station.");
		return false;
	end
	if not St.IsWorking(t) then
		self:SetCheckMsg("That station is not finished.");
		return false;
	end
	return true;
end

function tbMagic:MagicEnter(IDs, IsThing)
	self.acc = self.acc or 0;
	self.broke = self.broke or 0;
	self.target = ThingMgr:FindThingByID(IDs[0]);
	self.station = defOf(self.target);
end

function tbMagic:MagicStep(dt, duration)
	local npc = self.bind;
	if self.station == nil then return -1; end
	local rec = SRF.Data.Rec(npc, true);
	local plan = St.Plan(rec);
	local total = plan.duration or 120;
	self:SetProgress(duration / total);
	self.acc = (self.acc or 0) + dt;
	if self.acc >= St.PULSE then
		self.acc = 0;
		if not SRF.Combat.MayBreak(npc, rec) then return 1; end
		local ok = SRF.Util.Try("Station.Pulse", function()
			if St.Pulse(npc, self.station, plan) ~= nil then self.broke = (self.broke or 0) + 1; end
		end);
		if not ok then return -1; end
	end
	if duration >= total then return 1; end
	return 0;
end

function tbMagic:MagicLeave(success)
	local npc = self.bind;
	if npc == nil or self.station == nil then return; end
	pcall(function()
		world:AddMsg(string.format("%s leaves the %s: %d part%s broken there.", npc:GetName(), self.station.title, self.broke or 0, (self.broke == 1) and "" or "s"));
	end);
end

function tbMagic:OnGetSaveData()
	return { acc = self.acc, broke = self.broke };
end

function tbMagic:OnLoadData(tbData, IDs, IsThing)
	tbData = tbData or {};
	self.acc = tbData.acc or 0;
	self.broke = tbData.broke or 0;
	self.target = ThingMgr:FindThingByID(IDs[0]);
	self.station = defOf(self.target);
end

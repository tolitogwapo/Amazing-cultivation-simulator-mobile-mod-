-- Shatter & Reforge: shared namespace and helpers.
-- Script files load in directory order with no dependency handling, so every
-- file only declares into SRF and real work starts from SRF_Main's OnInit.
SRF = SRF or {};
SRF.MOD_NAME = "ShatterReforge";
SRF.VERSION = "1.1.0";

local U = SRF.Util or {};
SRF.Util = U;

function U.Log(fmt, ...)
	local ok, msg = pcall(string.format, fmt, ...);
	print("[SRF] " .. (ok and msg or tostring(fmt)));
end

-- Runs fn and reports failures to the log instead of breaking the caller.
function U.Try(what, fn, ...)
	local res = table.pack(xpcall(fn, debug.traceback, ...));
	if not res[1] then
		U.Log("ERROR in %s: %s", tostring(what), tostring(res[2]));
		return false, res[2];
	end
	return true, table.unpack(res, 2, res.n);
end

-- Absolute path of a file inside this mod's folder, or nil.
function U.ModFile(rel)
	local ok, path = pcall(function()
		return CS.ModsMgr.Instance:GetFilePath(rel, SRF.MOD_NAME);
	end);
	if ok and path ~= nil then
		return (string.gsub(path, "\\", "/"));
	end
	return nil;
end

function U.ModRoot()
	if U._root == nil then
		local p = U.ModFile("info.json");
		if p ~= nil then
			U._root = string.sub(p, 1, #p - #"/info.json");
		end
	end
	return U._root;
end

function U.FileExists(path)
	if path == nil then return false; end
	local f = io.open(path, "rb");
	if f ~= nil then f:close(); return true; end
	return false;
end

function U.ReadText(path)
	local f = io.open(path, "rb");
	if f == nil then return nil; end
	local s = f:read("a");
	f:close();
	return s;
end

function U.AppendText(path, text)
	local f = io.open(path, "ab");
	if f == nil then return false; end
	f:write(text);
	f:close();
	return true;
end

-- C# List<T>: 0-based, Count.
function U.EachList(list, fn)
	if list == nil then return; end
	for i = 0, list.Count - 1 do
		if fn(list[i], i) == false then return; end
	end
end

-- C# Dictionary<K,V> via its enumerator (the pattern the game's own scripts use).
function U.EachDict(dict, fn)
	if dict == nil then return; end
	local e = dict:GetEnumerator();
	while e:MoveNext() do
		local c = e.Current;
		if fn(c.Key, c.Value) == false then return; end
	end
end

function U.PlayerNpcs()
	local out = {};
	local ok, npcs = pcall(function() return CS.XiaWorld.World.Instance.map.Things:GetPlayerActiveNpcs(); end);
	if ok and npcs ~= nil then
		for i = 0, npcs.Count - 1 do
			out[#out + 1] = npcs[i];
		end
	elseif not ok then
		U.lastNpcError = tostring(npcs);
	end
	return out;
end

function U.IsBodyCultivator(npc)
	return npc ~= nil and npc.GongKind == CS.XiaWorld.g_emGongKind.Body
		and npc.PropertyMgr ~= nil and npc.PropertyMgr.Practice ~= nil
		and npc.PropertyMgr.Practice.BodyPracticeData ~= nil;
end

function U.Clamp(v, lo, hi)
	if v < lo then return lo; end
	if v > hi then return hi; end
	return v;
end

function U.Lerp(a, b, t)
	return a + (b - a) * t;
end

--------------------------------------------------------------------------
-- Scheduler. Driven from OnRender with unscaled time so screens, effects
-- and tests keep moving while the game is paused.
--------------------------------------------------------------------------
local S = SRF.Sched or { tasks = {}, now = 0 };
SRF.Sched = S;

function S.After(delay, fn, what)
	S.tasks[#S.tasks + 1] = { at = S.now + delay, fn = fn, what = what or "task" };
end

-- fn(elapsed, dt) is called every frame until it returns true or `life` passes.
function S.Every(fn, life, what)
	S.tasks[#S.tasks + 1] = { at = S.now, fn = fn, loop = true, born = S.now, life = life, what = what or "loop" };
end

function S.Tick(dt)
	S.now = S.now + dt;
	if #S.tasks == 0 then return; end
	local keep = {};
	local due = S.tasks;
	S.tasks = keep;
	for i = 1, #due do
		local t = due[i];
		if t.loop then
			local age = S.now - t.born;
			local ok, done = U.Try(t.what, t.fn, age, dt);
			if ok and not done and (t.life == nil or age < t.life) then
				keep[#keep + 1] = t;
			end
		elseif S.now >= t.at then
			U.Try(t.what, t.fn);
		else
			keep[#keep + 1] = t;
		end
	end
end

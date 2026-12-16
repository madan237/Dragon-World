--!strict
-- Shared deterministic helpers. Used by both server and client so generated
-- content (species, eggs, terrain) matches everywhere.

local Util = {}

function Util.clamp(v: number, lo: number, hi: number): number
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function Util.lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function Util.round(v: number, step: number?): number
	local s = step or 1
	return math.floor(v / s + 0.5) * s
end

-- Small deterministic LCG. Independent of Roblox's Random implementation so
-- saves and content stay stable across platforms.
function Util.hashSeed(text: string): number
	local h = 2166136261
	for i = 1, #text do
		h = bit32.bxor(h, string.byte(text, i))
		h = bit32.band(h * 16777619, 0xFFFFFFFF)
	end
	return h
end

function Util.rng(seed: number | string): () -> number
	local state = type(seed) == "string" and Util.hashSeed(seed) or (seed % 4294967296)
	if state == 0 then state = 0x9E3779B9 end
	return function(): number
		state = (state * 1664525 + 1013904223) % 4294967296
		return state / 4294967296
	end
end

function Util.pick<T>(rand: () -> number, list: { T }): T
	return list[math.max(1, math.min(#list, math.floor(rand() * #list) + 1))]
end

function Util.weighted<T>(rand: () -> number, entries: { { value: T, weight: number } }): T?
	local total = 0
	for _, e in entries do total += e.weight end
	if total <= 0 then return nil end
	local roll = rand() * total
	for _, e in entries do
		roll -= e.weight
		if roll <= 0 then return e.value end
	end
	return entries[#entries] and entries[#entries].value
end

function Util.shuffle<T>(rand: () -> number, list: { T }): { T }
	local out = table.clone(list)
	for i = #out, 2, -1 do
		local j = math.floor(rand() * i) + 1
		out[i], out[j] = out[j], out[i]
	end
	return out
end

function Util.deepCopy<T>(value: T): T
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in value :: any do
		out[k] = Util.deepCopy(v)
	end
	return out :: any
end

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi" }
function Util.formatNumber(n: number): string
	local neg = n < 0
	n = math.abs(n)
	if n < 1000 then
		local s = tostring(math.floor(n * 10) / 10)
		if string.sub(s, -2) == ".0" then s = string.sub(s, 1, -3) end
		return (neg and "-" or "") .. s
	end
	local tier = math.min(#SUFFIXES - 1, math.floor(math.log(n, 1000)))
	local scaled = n / (1000 ^ tier)
	local text
	if scaled >= 100 then
		text = string.format("%d", math.floor(scaled))
	elseif scaled >= 10 then
		text = string.format("%.1f", scaled)
	else
		text = string.format("%.2f", scaled)
	end
	text = string.gsub(text, "%.0+$", "")
	text = string.gsub(text, "%.$", "")
	return (neg and "-" or "") .. text .. SUFFIXES[tier + 1]
end

function Util.formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	if seconds < 60 then return seconds .. "s" end
	local m = math.floor(seconds / 60)
	local s = seconds % 60
	if m < 60 then
		return s > 0 and (m .. "m " .. s .. "s") or (m .. "m")
	end
	local h = math.floor(m / 60)
	m = m % 60
	return m > 0 and (h .. "h " .. m .. "m") or (h .. "h")
end

function Util.roman(n: number): string
	local map = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X" }
	return map[n] or tostring(n)
end

function Util.vecToArray(v: Vector3): { number }
	return { v.X, v.Y, v.Z }
end

function Util.arrayToVec(a: { number }): Vector3
	return Vector3.new(a[1] or 0, a[2] or 0, a[3] or 0)
end

function Util.colorToHex(c: Color3): string
	return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

function Util.hexToColor(hex: string): Color3
	hex = string.gsub(hex, "#", "")
	return Color3.fromRGB(tonumber(hex:sub(1, 2), 16) or 255, tonumber(hex:sub(3, 4), 16) or 255, tonumber(hex:sub(5, 6), 16) or 255)
end

function Util.uid(prefix: string): string
	return (prefix or "id") .. "_" .. string.gsub(game:GetService("HttpService"):GenerateGUID(false), "-", ""):lower():sub(1, 16)
end

return Util

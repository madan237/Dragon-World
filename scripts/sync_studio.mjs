#!/usr/bin/env node
// One-way source sync: local src/ -> live Roblox Studio DataModel.
// Complements `rojo build` (final .rbxlx) so we can hot-reload code into the
// already-open Studio place without clicking the Rojo plugin UI.
//
// Usage: node scripts/sync_studio.mjs [--quiet]
// Requires the StudioMCP proxy (scripts/studio_mcp.mjs starts it on demand).

import fs from "node:fs";
import path from "node:path";
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const BIN = "/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP";
const QUIET = process.argv.includes("--quiet");
const log = (...a) => { if (!QUIET) console.log(...a); };

// ---------- filesystem -> instance tree ----------
function classForFile(name) {
  if (name.endsWith(".server.luau")) return "Script";
  if (name.endsWith(".client.luau")) return "LocalScript";
  if (name.endsWith(".luau")) return "ModuleScript";
  return null;
}

function walk(dir, logicalPath, out) {
  const entries = fs.readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name));
  for (const entry of entries) {
    const abs = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      const childLogical = logicalPath ? `${logicalPath}/${entry.name}` : entry.name;
      out.folders.push(childLogical);
      walk(abs, childLogical, out);
    } else if (entry.isFile() && entry.name.endsWith(".luau")) {
      const initMatch = entry.name.match(/^init(\.server|\.client)?\.luau$/);
      if (initMatch) {
        // Container init files are handled explicitly by collectTree().
        continue;
      } else {
        const cls = classForFile(entry.name);
        if (!cls) continue;
        const base = entry.name.replace(/\.(server|client)?\.?luau$/, "");
        out.files.push({
          logicalPath: logicalPath ? `${logicalPath}/${base}` : base,
          className: cls,
          source: fs.readFileSync(abs, "utf8"),
        });
      }
    }
  }
}

function collectTree() {
  const out = { folders: [], files: [], replaces: [] };
  // Shared
  out.folders.push("Shared");
  walk(path.join(ROOT, "src/shared"), "Shared", out);
  // Server: src/server is the Script itself
  const serverInit = path.join(ROOT, "src/server/init.server.luau");
  out.replaces.push({ logicalPath: "ServerScriptService/Server", className: "Script", source: fs.readFileSync(serverInit, "utf8") });
  walk(path.join(ROOT, "src/server"), "ServerScriptService/Server", out);
  // Client: src/client is the LocalScript itself
  const clientInit = path.join(ROOT, "src/client/init.client.luau");
  out.replaces.push({ logicalPath: "StarterPlayer/StarterPlayerScripts/Client", className: "LocalScript", source: fs.readFileSync(clientInit, "utf8") });
  walk(path.join(ROOT, "src/client"), "StarterPlayer/StarterPlayerScripts/Client", out);
  return out;
}

// ---------- luau literal escaping ----------
function luaString(s) {
  return `"${s
    .replace(/\\/g, "\\\\")
    .replace(/"/g, '\\"')
    .replace(/\r/g, "\\r")
    .replace(/\n/g, "\\n")
    .replace(/\t/g, "\\t")
    .replace(/\u0000/g, "\\0")}"`;
}

function chunkInstances(instances, maxChars = 140000) {
  const chunks = [];
  let cur = [];
  let size = 0;
  for (const inst of instances) {
    const cost = inst.source.length + 200;
    if (cur.length && size + cost > maxChars) {
      chunks.push(cur);
      cur = [];
      size = 0;
    }
    cur.push(inst);
    size += cost;
  }
  if (cur.length) chunks.push(cur);
  return chunks;
}

// ---------- MCP client ----------
function startProxy() {
  const child = spawn(BIN, [], {
    stdio: ["pipe", "pipe", "pipe"],
    env: { ...process.env, MCP_PROXY_HTTP_PORT: process.env.MCP_PROXY_HTTP_PORT || "13469" },
  });
  const rl = createInterface({ input: child.stdout });
  let id = 1;
  const pending = new Map();
  rl.on("line", (line) => {
    try {
      const msg = JSON.parse(line);
      if (msg.id && pending.has(msg.id)) {
        pending.get(msg.id)(msg);
        pending.delete(msg.id);
      }
    } catch {}
  });
  let stderr = "";
  child.stderr.on("data", (d) => { stderr += d.toString(); });
  const req = (method, params = {}, timeoutMs = 120000) =>
    new Promise((resolve, reject) => {
      const reqId = id++;
      const timer = setTimeout(() => { pending.delete(reqId); reject(new Error(`MCP timeout ${method}`)); }, timeoutMs);
      pending.set(reqId, (msg) => { clearTimeout(timer); resolve(msg); });
      child.stdin.write(JSON.stringify({ jsonrpc: "2.0", id: reqId, method, params }) + "\n");
    });
  return { child, req, getStderr: () => stderr };
}

async function findStudio(req) {
  for (let i = 0; i < 40; i++) {
    const res = await req("tools/call", { name: "list_roblox_studios", arguments: {} }, 30000);
    const text = res?.result?.content?.[0]?.text || res?.content?.[0]?.text || "";
    let data;
    try { data = JSON.parse(text); } catch { data = null; }
    const studio = data?.studios?.find((s) => s.mode === "Edit" && s.id);
    if (studio) return studio.id;
    await new Promise((r) => setTimeout(r, 1000));
  }
  throw new Error("No Studio instance in Edit mode connected to the MCP proxy");
}

async function callTool(req, studioId, name, args) {
  const res = await req("tools/call", { name, arguments: { studio_id: studioId, ...args } }, 240000);
  const payload = res?.result ?? res;
  const text = payload?.content?.[0]?.text;
  if (payload?.isError || res?.result?.isError) throw new Error(`${name} failed: ${text}`);
  return text;
}

function buildChunkCode(chunk, { clear }) {
  const lines = [];
  if (clear) {
    lines.push(`
local function wipe(inst)
  if inst then inst:Destroy() end
end
wipe(game:GetService("ReplicatedStorage"):FindFirstChild("Shared"))
wipe(game:GetService("ServerScriptService"):FindFirstChild("Server"))
wipe(game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts"):FindFirstChild("Client"))
`);
  }
  lines.push(`local function ensureFolder(parent, name)
  local f = parent:FindFirstChild(name)
  if not f then
    f = Instance.new("Folder")
    f.Name = name
    f.Parent = parent
  end
  return f
end
local SERVICES = {
  ReplicatedStorage = true, ServerScriptService = true, ServerStorage = true,
  StarterPlayer = true, StarterGui = true, Workspace = true, Lighting = true,
  SoundService = true, ReplicatedFirst = true, Teams = true, Players = true,
}
local function ensureContainer(pathStr, className)
  if pathStr == "" then return game end
  if string.sub(pathStr, 1, 6) == "Shared" then
    pathStr = "ReplicatedStorage/" .. pathStr
  end
  local parts = string.split(pathStr, "/")
  local cur = game
  for i, part in ipairs(parts) do
    local nxt
    if i == 1 and SERVICES[part] then
      nxt = game:GetService(part)
    else
      nxt = cur:FindFirstChild(part)
    end
    if not nxt then
      nxt = Instance.new(i == #parts and className or "Folder")
      nxt.Name = part
      nxt.Parent = cur
    end
    cur = nxt
  end
  return cur
end
`);
  const replacements = (chunk.instances || []).filter((f) => f.isReplace);
  const regular = (chunk.instances || []).filter((f) => !f.isReplace);
  // Container scripts must exist before child folders are created beneath them.
  for (const f of replacements) {
    const parts = f.logicalPath.split("/");
    const parentPath = parts.slice(0, -1).join("/");
    const name = parts[parts.length - 1];
    lines.push(`do
  local parent = ensureContainer(${luaString(parentPath)}, "Folder")
  local old = parent:FindFirstChild(${luaString(name)})
  if old then old:Destroy() end
  local s = Instance.new(${luaString(f.className)})
  s.Name = ${luaString(name)}
  s.Source = ${luaString(f.source)}
  s.Parent = parent
end`);
  }
  for (const folder of chunk.folders || []) {
    const parts = folder.split("/");
    lines.push(`ensureFolder(ensureContainer(${luaString(parts.slice(0, -1).join("/") || "ReplicatedStorage")}, "Folder"), ${luaString(parts[parts.length - 1])})`);
  }
  for (const f of regular) {
    lines.push(`do
  local parent = ensureContainer(${luaString(f.logicalPath.split("/").slice(0, -1).join("/"))}, "Folder")
  local name = ${luaString(f.logicalPath.split("/").pop())}
  local old = parent:FindFirstChild(name)
  if old then old:Destroy() end
  local s = Instance.new(${luaString(f.className)})
  s.Name = name
  s.Source = ${luaString(f.source)}
  s.Parent = parent
end`);
  }
  lines.push(`return "ok"`);
  return lines.join("\n");
}

async function main() {
  const tree = collectTree();
  // Replace entries are expressed as scripts under an existing parent. Ensure
  // their parent chain exists but never recreate the script container itself.
  const replaceInstances = tree.replaces.map((r) => {
    const parts = r.logicalPath.split("/");
    return { logicalPath: r.logicalPath, className: r.className, source: r.source, isReplace: true };
  });
  const instances = [...replaceInstances, ...tree.files];
  const folders = tree.folders;

  const proxy = startProxy();
  try {
    await proxy.req("initialize", { protocolVersion: "2024-11-05", capabilities: {}, clientInfo: { name: "dragon-kingdom-sync", version: "1" } });
    proxy.child.stdin.write(JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }) + "\n");
    const studioId = await findStudio(proxy.req);
    log(`Studio ${studioId} connected; syncing ${instances.length} scripts / ${folders.length} folders`);

    const chunks = chunkInstances(instances);
    // First chunk clears containers and recreates folders + first scripts.
    for (let i = 0; i < chunks.length; i++) {
      const chunk = { folders: i === 0 ? folders : [], instances: chunks[i] };
      const code = buildChunkCode(chunk, { clear: i === 0 });
      if (process.env.DEBUG_SYNC) fs.writeFileSync(`/tmp/sync_chunk_${i}.luau`, code);
      // Replace entries need their exact parent to exist; ensure the container
      // script is created empty first, then source is overwritten by the
      // replacement code below.
      const text = await callTool(proxy.req, studioId, "execute_luau", {
        datamodel_type: "Edit",
        code,
      });
      log(`  chunk ${i + 1}/${chunks.length}: ${text}`);
    }

    // Apply project-level properties that affect runtime behavior.
    const props = `
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local StarterPlayer = game:GetService("StarterPlayer")
Workspace.StreamingEnabled = true
Workspace.StreamingTargetRadius = 1024
Workspace.StreamingMinRadius = 256
Workspace.FallenPartsDestroyHeight = -500
StarterPlayer.CameraMode = Enum.CameraMode.Classic
StarterPlayer.CharacterWalkSpeed = 18
StarterPlayer.EnableMouseLockOption = false
Lighting.Brightness = 2.4
Lighting.ClockTime = 14.5
Lighting.GeographicLatitude = 12
Lighting.GlobalShadows = true
Lighting.EnvironmentDiffuseScale = 0.55
Lighting.EnvironmentSpecularScale = 0.7
Lighting.ExposureCompensation = 0.18
Lighting.ShadowSoftness = 0.35
local smoke = Workspace:FindFirstChild("SmokeMarker")
if smoke then smoke:Destroy() end
return "props ok"
`;
    const propText = await callTool(proxy.req, studioId, "execute_luau", { datamodel_type: "Edit", code: props });
    log(`  properties: ${propText}`);
    log("Sync complete.");
  } finally {
    try { proxy.child.kill(); } catch {}
  }
}

main().catch((err) => {
  console.error("SYNC FAILED:", err.message);
  process.exit(1);
});

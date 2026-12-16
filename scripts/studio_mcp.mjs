#!/usr/bin/env node
// Minimal MCP stdio client for the Roblox Studio bridge.
// Usage:
//   node scripts/studio_mcp.mjs list
//   node scripts/studio_mcp.mjs call <tool> '<json>'
import { spawn } from "node:child_process";
import readline from "node:readline";

const BIN = "/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP";
const args = process.argv.slice(2);
const mode = args[0] || "list";

const child = spawn(BIN, process.env.MCP_VERBOSE ? ["-v"] : [], {
  stdio: ["pipe", "pipe", "pipe"],
  env: { ...process.env, MCP_PROXY_HTTP_PORT: process.env.MCP_PROXY_HTTP_PORT || "13469" },
});
const rl = readline.createInterface({ input: child.stdout });
let nextId = 1;
const pending = new Map();

function send(obj) {
  child.stdin.write(JSON.stringify(obj) + "\n");
}

function request(method, params = {}, timeoutMs = 60000) {
  const id = nextId++;
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      pending.delete(id);
      reject(new Error(`timeout waiting for ${method}`));
    }, timeoutMs);
    pending.set(id, { resolve, reject, timer });
    send({ jsonrpc: "2.0", id, method, params });
  });
}

function notify(method, params = {}) {
  send({ jsonrpc: "2.0", method, params });
}

rl.on("line", (line) => {
  if (!line.trim()) return;
  let msg;
  try { msg = JSON.parse(line); } catch { return; }
  if (msg.id != null && pending.has(msg.id)) {
    const p = pending.get(msg.id);
    pending.delete(msg.id);
    clearTimeout(p.timer);
    if (msg.error) p.reject(new Error(JSON.stringify(msg.error)));
    else p.resolve(msg.result);
  } else if (msg.method === "notifications/message") {
    if (process.env.MCP_VERBOSE) console.error("[server]", JSON.stringify(msg.params));
  }
});

child.stderr.on("data", (d) => {
  if (process.env.MCP_VERBOSE) process.stderr.write("[stderr] " + d);
});

async function main() {
  const init = await request("initialize", {
    protocolVersion: "2024-11-05",
    capabilities: {},
    clientInfo: { name: "dragon-kingdom-client", version: "1.0.0" },
  }, 30000);
  notify("notifications/initialized");
  if (mode === "init") {
    console.log(JSON.stringify(init, null, 2));
    return;
  }
  if (mode === "list") {
    const tools = await request("tools/list", {}, 30000);
    for (const t of tools.tools) {
      console.log(`${t.name}\t${(t.description || "").split("\n")[0].slice(0, 140)}`);
    }
    return;
  }
  if (mode === "call") {
    const name = args[1];
    const params = args[2] ? JSON.parse(args[2]) : {};
    // Wait for Studio to reconnect to this proxy, then verify at least one place is open.
    let ready = false;
    for (let i = 0; i < 30; i++) {
      const probe = await request("tools/call", { name: "list_roblox_studios", arguments: {} }, 30000);
      const text = probe?.content?.[0]?.text || "";
      if (text.includes('"mode":"Edit"') || text.includes('"mode":"Play"') || text.includes('"mode":"Run"')) {
        ready = true;
        break;
      }
      await new Promise((r) => setTimeout(r, 1000));
    }
    if (!ready) throw new Error("Studio did not connect to proxy within 30s");
    const result = await request("tools/call", { name, arguments: params }, 240000);
    if (process.env.CAPTURE_PATH && Array.isArray(result?.content)) {
      const img = result.content.find((c) => c.type === "image" && c.data);
      if (img) {
        const fs = await import("node:fs");
        fs.mkdirSync(new URL(".", `file://${process.env.CAPTURE_PATH}`).pathname, { recursive: true });
        fs.writeFileSync(process.env.CAPTURE_PATH, Buffer.from(img.data, "base64"));
        const text = result.content.filter((c) => c.type === "text").map((c) => c.text).join("\n");
        console.log(`saved ${process.env.CAPTURE_PATH} (${img.mimeType})\n${text}`);
        return;
      }
    }
    console.log(JSON.stringify(result, null, 2));
    return;
  }
  console.error("unknown mode", mode);
  process.exitCode = 2;
}

main()
  .catch((e) => {
    console.error("MCP ERROR:", e.message);
    process.exitCode = 1;
  })
  .finally(() => {
    setTimeout(() => { child.kill(); process.exit(process.exitCode || 0); }, 200);
  });

#!/usr/bin/env node
// Save a Studio viewport capture through the Studio MCP bridge.
// Usage: node scripts/capture.mjs <out.jpg> [datamodel] [cx,cy,cz lx,ly,lz]
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const out = process.argv[2] || "evidence/capture.jpg";
const datamodel = process.argv[3] || "Client";
const camArg = process.argv[4];
const lookArg = process.argv[5];
const studio = process.env.STUDIO_ID || "568313a6-7bd8-4d45-a725-e7ecf7ea8d9e";
const args = { studio_id: studio, datamodel_type: datamodel, capture_id: "dk_" + Date.now() };
if (camArg) args.camera_position = camArg.split(",").map(Number);
if (lookArg) args.look_at_position = lookArg.split(",").map(Number);
const raw = execFileSync("node", [path.join(ROOT, "scripts/studio_mcp.mjs"), "call", "screen_capture", JSON.stringify(args)], {
	maxBuffer: 64 * 1024 * 1024,
	cwd: ROOT,
}).toString();
let parsed;
try {
	parsed = JSON.parse(raw);
} catch {
	console.error("capture: could not parse bridge output:", raw.slice(0, 400));
	process.exit(1);
}
const img = (parsed.content || []).find((c) => c.type === "image" && c.data);
if (!img) {
	console.error("capture: no image in response:", raw.slice(0, 400));
	process.exit(1);
}
const file = path.resolve(ROOT, out);
fs.mkdirSync(path.dirname(file), { recursive: true });
fs.writeFileSync(file, Buffer.from(img.data, "base64"));
const text = (parsed.content || []).find((c) => c.type === "text");
console.log("saved", out, text ? "- " + text.text : "");

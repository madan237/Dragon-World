# Third-party skills installed in `.opencode/skills/`

Installed 18 December 2026 from GitHub (shallow clones of the default branch).
These are agent instruction files only — nothing here is imported into the game
runtime, and their scripts are not executed by the project.

| Source repo | Commit | Licence | Skills installed |
|---|---|---|---|
| [nonlooped/roblox-suite](https://github.com/nonlooped/roblox-suite) | `dd9a1daa24519385a028c28784d264f1e92bd10a` | MIT (see `roblox-suite.LICENSE`) | 17: `roblox`, `roblox-animation`, `roblox-audio`, `roblox-audit`, `roblox-core`, `roblox-datastores`, `roblox-gamepasses`, `roblox-mcp`, `roblox-networking`, `roblox-npcs`, `roblox-open-cloud`, `roblox-physics`, `roblox-rojo`, `roblox-teleport`, `roblox-testing`, `roblox-user-interfaces`, `roblox-vfx` |
| [ivar-anon/roblox-dev](https://github.com/ivar-anon/roblox-dev) | `f598f4cd62cc7ead1599d24301e90b6a8ea4b807` | MIT (see `roblox-dev.LICENSE`) | 8: `luau-strict-typing`, `new-system`, `review`, `roblox-architecture`, `roblox-performance`, `roblox-security`, `roblox-ui`, `setup`. (`roblox-datastores` and `roblox-testing` skipped: IDs already provided by roblox-suite.) |
| [SyphoDev-yt/roblox-ai-skills](https://github.com/SyphoDev-yt/roblox-ai-skills) | `cf6891a952c9dff7c6d102fc4fcedac8947bb90c` | SyphoDev free licence (see `roblox-ai-skills.LICENSE.txt`; use in own projects allowed, no resale) | 18, with three collision-renamed IDs: `sypho-roblox-animation`, `sypho-roblox-ui`, `sypho-roblox-vfx`; the rest unchanged (`create-roblox-game`, `game-feasibility`, `obsidian-brain`, `roblox-3d-model`, `roblox-build-orchestrator`, `roblox-code`, `roblox-cutscene`, `roblox-game-health`, `roblox-game-ideas`, `roblox-liveops`, `roblox-map`, `roblox-market-research`, `roblox-sfx`, `roblox-skills-setup`, `roblox-texture-gen`) |

Notes:
- OpenCode discovers skills in `.opencode/skills/<id>/SKILL.md`; the skill ID is
  the directory name, which is why the three SyphoDev collisions were prefixed.
- `review` carries `disable-model-invocation: true` in its own frontmatter and
  refers to the upstream `roblox-reviewer` agent, which was not installed.
- Skills are third-party guidance. Project rules (zero spend, nothing published,
  no copying prior projects, original assets) always take precedence.
- Committed into this repo so the project is self-contained; delete
  `.opencode/skills/` to remove them.

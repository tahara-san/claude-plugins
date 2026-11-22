# tahara-claude-plugins

Personal Claude Code plugin marketplace. Three plugins:

| Plugin | What it does |
|--------|--------------|
| [`planner`](plugins/planner) | Plan-driven workflow: `/plan-doc`, `/plan-code`, `/plan-clean`, `/plan-issues`, `/plan-commit`, plus the `review-policy` reference contract. Review gates fail only on blocking findings; non-blocking ones are dispositioned and parked as out-of-scope issues. Includes a Stop hook that enforces logging those issues to `tasks/out-of-scope-issues/`. |
| [`env-blocker`](plugins/env-blocker) | PreToolUse hook that blocks Read/Edit/Write/Glob/Bash access to `.env` and `.env.*` files (allows `.env.example` / `.env.sample`). |
| [`codex-chunk`](plugins/codex-chunk) | `/codex-chunk` skill — chunks large review prompts and feeds them to Codex CLI sequentially, aggregating a `PASS`/`CHANGES_REQUIRED`/`BLOCKED` verdict with blocking and advisory findings split. Avoids the ~150s `codex exec` timeout on big diffs/plans. |

## Install

```bash
# Add this marketplace once
/plugin marketplace add tahara-san/claude-plugins

# Install the plugins you want
/plugin install planner@tahara-claude-plugins
/plugin install env-blocker@tahara-claude-plugins
/plugin install codex-chunk@tahara-claude-plugins
```

## Recommended companions (install separately)

These are **not** in this marketplace, but the planner workflow assumes them:

- **`/simplify`** — built into Claude Code itself (>= 2.x). No install step;
  appears automatically in your available-skills list.
- **`@playwright/cli`** — Microsoft's CLI + skill bundle for browser
  automation. Install via npm, then let it install its skill into Claude:

  ```bash
  npm install -g @playwright/cli@latest
  playwright-cli install --skills
  ```

- **`codex@openai-codex`** — OpenAI's Codex CLI integration. Required by the
  `codex-chunk` skill (which shells out to `codex exec`). Install with:

  ```bash
  /plugin marketplace add openai/codex-plugin-cc
  /plugin install codex@openai-codex
  ```

## Plugin composition

```
planner          ─┬──► /plan-doc       ─► /codex-chunk + review-policy
                  ├──► /plan-code      ─► /codex-chunk + /simplify (Claude Code built-in) + review-policy
                  ├──► /plan-clean     (standalone)
                  ├──► /plan-issues    ─► /plan-doc
                  ├──► /plan-commit    (standalone, git)
                  ├──► review-policy   (internal reference — never invoked directly)
                  └──► Stop hook: out-of-scope-issues reminder

env-blocker     ──── PreToolUse hook on Read|Edit|Write|MultiEdit|NotebookEdit|Glob|Bash

codex-chunk     ─── /codex-chunk skill (depends on `codex` CLI from the codex@openai-codex plugin)
```

The planner skills (`plan-doc`, `plan-code`, `plan-issues`) have a
**Preflight** check at the top of their `SKILL.md` that fails fast if a
required dependency isn't loaded — preventing Claude from silently
substituting other skills.

## Windows

Each hook ships as a pair: a PowerShell script for Windows and a bash
script (with its logic in a `.jq` file) for macOS/Linux. Claude Code has no
per-OS hook selection, so `hooks.json` registers both everywhere:

- The Windows entry runs `powershell.exe -File <script>.ps1` directly (exec
  form, no shell). It needs only the built-in Windows PowerShell 5.1: no
  Python, no Git Bash.
- The bash entry exits at once on Windows. On macOS/Linux it needs `jq`
  (`brew install jq` / `apt install jq`; macOS 15+ already has it).
- On macOS/Linux the PowerShell entry cannot start, which Claude Code treats
  as a non-blocking hook error.

`/codex-chunk` still runs under Git Bash. Install Codex CLI
(`npm install -g @openai/codex`) and run `codex login`.

Tests: `tests/run-tests.ps1` (Windows) and `tests/run-tests.sh` (macOS/Linux)
run the same cases in `tests/*.cases.json` against each half.

## Updating

```bash
# Pull the latest version of all plugins from this marketplace
/plugin marketplace update tahara-claude-plugins
```

## License

MIT

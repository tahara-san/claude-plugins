# env-blocker

PreToolUse hook that blocks Claude from reading, editing, writing, globbing,
or shelling out to `.env` and `.env.*` files.

## What it blocks

- `Read`, `Edit`, `Write`, `MultiEdit` on any path whose basename matches
  `.env`, `.env.*` (e.g. `.env.local`, `.env.production`), or `.env_*`
  (e.g. `.env_local`).
- `NotebookEdit` on the same set of basenames.
- `Glob` patterns whose basename starts with `.env`.
- `Bash` commands that reference `.env`-style filenames as tokens
  (e.g. `cat .env`, `cp .env.local /tmp/`). Source files like `env.ts`,
  `app.env`, `.envrc`, and `.environment` are NOT matched.

## What it allows

These exact basenames pass through unblocked:

- `.env.example`
- `.env.sample`
- `.env_example`
- `.env_sample`

## How it works

`hooks.json` registers a `PreToolUse` matcher for
`Read|Edit|Write|MultiEdit|NotebookEdit|Glob|Bash|PowerShell` with two hook
scripts, one per platform. When Claude is about to call one of those tools,
the script returns a JSON `permissionDecision: "deny"` for matches. Names are
matched case-insensitively (`.ENV` is the same file on Windows and macOS).

- **Windows:** `block-env-files.ps1`, run directly by `powershell.exe`
  (built in). No Python or Git Bash needed.
- **macOS/Linux:** `block-env-files.sh`, with its logic in
  `block-env-files.jq`. **Requires `jq`.** If `jq` is missing the hook
  denies every matched tool call with a message telling you to install it,
  so `.env` files are never silently unprotected.

The two halves are checked against the same cases in
`tests/env-blocker.cases.json` (see the root README).

## Install

```bash
/plugin install env-blocker@tahara-claude-plugins
```

## Disable temporarily

```bash
/plugin disable env-blocker@tahara-claude-plugins
```

(re-enable with `/plugin enable env-blocker@tahara-claude-plugins`)

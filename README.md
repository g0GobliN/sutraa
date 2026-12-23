<p align="center">
  <img src="public/logo/sutra-logo-v2.png" alt="SUTRA logo — the white SUTRA block mark, a notched block with a detached square at the top right, on a black tile." width="200">
</p>

<h1 align="center">SUTRAa</h1>

<p align="center"><strong>The original SUTRA tool-output compressor — frozen at v0.6.3.</strong></p>

> **Frozen — no longer maintained.** SUTRAa is the original SUTRA project, kept
> as-is for existing users and reference. Active development moved to
> **[g0GobliN/sutra](https://github.com/g0GobliN/sutra)**, which is a broader
> redesign. This repository is tool-output compression only: it has no PyPI
> package and no website, and it is installed from source with the one-liner
> below. No new features or fixes will be added here.

SUTRAa cuts oversized tool output — logs, tracebacks, test runs, build output
and JSON envelopes — before a coding agent's model reads it. It is
deterministic, runs locally with no second model and no API key, and keeps the
original bytes recoverable through `sutra_restore`. Patches and diffs are never
rewritten, JSON stays valid JSON, and unexpected failures fall open to the
original result.

<p><strong>This is not the active SUTRA.</strong> For the newer request-wide
project (history, instructions and tool-catalog shrinking, HTTP proxy and
current integrations), use <a href="https://github.com/g0GobliN/sutra">g0GobliN/sutra</a>.</p>

## Install

Requires Python 3.11 or newer. Nothing is published to PyPI.

**Linux / macOS** — source install into an isolated venv, with automatic host
wiring:

```bash
curl -fsSL https://raw.githubusercontent.com/g0GobliN/sutraa/main/install.sh | bash
```

**Windows PowerShell** — the same flow:

```powershell
irm https://raw.githubusercontent.com/g0GobliN/sutraa/main/install.ps1 | iex
```

The installer downloads the source archive from this repository and:

- creates `~/.sutraa-venv` (reused on re-runs);
- adds `sutraa`, `sutraa-tui`, `sutraa-mcp` and `sutraa-hook` shims in
  `~/.local/bin`;
- verifies the CLI and wires every detected supported agent host with
  `sutra install`, unless `--no-integrations` is passed;
- leaves an already-detected agent alone when a host or adapter check fails,
  while keeping the package installed.

Make sure `~/.local/bin` is on your `PATH`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

The shims forward to the frozen `sutra` CLI inside `~/.sutraa-venv`;
the installed plugin and MCP identifiers keep their original `sutra` names.

Useful installer options and overrides:

```bash
./install.sh --dry-run          # print actions, write nothing
./install.sh --no-integrations  # install the CLI only
./install.sh --uninstall        # remove wiring, shims and ~/.sutraa-venv
SUTRAA_VENV=~/.venvs/sutraa ./install.sh
SUTRAA_SOURCE=~/src/sutraa ./install.sh   # install from a local checkout
```

From a checkout without the installer:

```bash
git clone https://github.com/g0GobliN/sutraa.git
cd sutraa
python3 -m venv .venv
.venv/bin/pip install .
.venv/bin/sutra --version
```

Restart the relevant agent after installation. Codex CLI also requires a
one-time review and trust action in `/hooks`. The installer backs up files it
changes; `sutraa uninstall` removes SUTRA-owned entries.

## Quick start

```bash
sutraa --version

sutraa mode                 # show the current optimization effort
sutraa mode balanced        # default: formatting and wording plans, safe reuse

sutraa detect               # read-only: supported hosts found on this machine
sutraa install --dry-run    # preview SUTRA-owned config changes
sutraa install              # wire detected hosts

sutraa doctor               # prove the installed integrations
sutraa-tui --plain          # print the terminal dashboard without TUI keys
```

Compress a tool result and retrieve an omitted slice through the CLI:

```bash
sutraa compress --tool bash < output.txt
sutraa restore --id su_... --unscoped --mode full
```

Remove SUTRAa-owned wiring when needed:

```bash
sutraa uninstall            # remove only SUTRA-owned entries and plugins
./install.sh --uninstall    # also remove the shims and virtual environment
```

## What it does

1. **The host runs its tool normally.** SUTRAa does not re-run or change the
   command.
2. **An adapter passes the result to the shared core.** Size, payload shape,
   tool type and protection rules are checked.
3. **Deterministic transformations are evaluated.** Oversized text can be
   reduced; modes can try bounded formatting and wording plans.
4. **Candidates are validated.** Protected spans must survive, and a candidate
   must be smaller before it can replace the input.
5. **The original is retained locally when storage is enabled.** Retention has
   size, count and lifetime limits.
6. **The model receives the smaller result and a recovery marker.** The marker
   identifies the omitted content and how to request it with `sutra_restore`.
7. **Exact repeats can become references.** Reuse is allowed only when the
   earlier stored result is verified fresh and byte-identical.

Unexpected payloads, parsing errors or internal failures return the original
result unchanged.

| Lever | What it does |
|---|---|
| **Shrink the read** | Oversized logs, tracebacks, test/build output and JSON envelopes shrink by head/tail elision, repeat collapse, ANSI cleanup, traceback tail retention and JSON field trimming. |
| **Keep the evidence** | The marker quotes a recovery id; `sutra_restore` serves bytes, lines, search or full content for retained originals. Plaintext, structured JSON and code payloads keep their protected spans. |
| **Protect exactness** | Patches and diffs are byte-identical; JSON stays valid and keeps its shape; JSON arrays are not elided; failures fall open. |
| **Kill repeats** | Exact repeated output becomes a reference only when the stored copy is verified fresh and byte-identical. |
| **Pick your effort** | `off`, `balanced` (default), `aggressive` or `beast`; no prompt guesswork. |
| **Shared core** | One engine serves Hermes, Claude Code, OpenCode, OpenClaw, Codex CLI, DeepSeek Harness, the CLI and MCP clients. |

No compression API calls. No extra model. No API key. Local rules and a local
recovery store.

### Modes

| Mode | Behaviour |
|---|---|
| `off` | Disables optimization plans, request trimming, enhanced parsers and agent guidance; base compression and recovery remain active |
| `balanced` | Default. Essential formatting and wording plans with safe exact reuse, agent guidance, request trimming with a 25% savings floor, and enhanced parsers |
| `aggressive` | Explores more passes and combinations, allows reuse that requires revalidation, and deepens request trimming (10% floor, 2048 B adaptive cap) |
| `beast` | Largest bounded search effort, including triple combinations, and the deepest request trimming (0% floor, 1024 B adaptive cap) |

The full mode reference is in [docs/modes.md](docs/modes.md).

## Integrations

Automatic replacement is available only where the host exposes a supported
result-replacement hook.

| Client | Integration |
|---|---|
| Hermes Agent | Native `tool_execution` and `llm_request` middleware; enable the `sutra` toolset for recovery |
| Claude Code | `PostToolUse` hook replaces `updatedToolOutput`; MCP server provides `sutra_restore` |
| OpenCode | Generated `tool.execute.after` plugin plus MCP recovery |
| OpenClaw | Generated plugin plus MCP recovery |
| Codex CLI | Trusted `PostToolUse` feedback hook plus MCP recovery; needs one-time `/hooks` trust |
| DeepSeek Harness | Host bundle on `tools/post-execute` plus MCP recovery; restart the harness after wiring |
| Other MCP clients | MCP server: explicit `sutra_compress` and `sutra_restore` calls; registration alone does not intercept other tools |
| Cursor / Windsurf | Manual MCP configuration only |

The exact mechanisms, tested versions and host limits are in
[docs/integrations.md](docs/integrations.md).

## Measured results

Offline deterministic benchmark over eight fixtures from
[docs/benchmark.md](docs/benchmark.md):

| Fixture | Rule | Before | After | Saved |
|---|---|---:|---:|---:|
| 3,000-frame traceback | `traceback` | 359.4 kB | 10.3 kB | 97.1% |
| 8,000-line build log | `head-tail` | 334.9 kB | 18.6 kB | 94.5% |
| test run, 2,000 cases | `head-tail` | 99.8 kB | 18.6 kB | 81.4% |
| JSON tool envelope | `json-fields` | 85.9 kB | 19.2 kB | 77.7% |
| 12,000-line command output | `head-tail` | 60.9 kB | 18.6 kB | 69.5% |
| 900-row SQL result | `head-tail` | 46.6 kB | 18.5 kB | 60.2% |
| 432 kB patch | `diff-kept` | 432.1 kB | 432.1 kB | 0.0% |
| 8,000-item JSON array | `json-kept` | 206.9 kB | 206.9 kB | 0.0% |
| **Total** | | **1,626,501 B** | **742,727 B** | **54.3%** |

- `o200k_base` tokenizer count: **585,977 → 262,517 (−55.2%)**
- Planted clues visible or recovered: **8/8**

The patch and JSON-array zeros are intentional protection results, not failed
compression. These are offline deterministic measurements, not provider-billing
or live-model claims. The method and reproduction steps are in
[docs/benchmark.md](docs/benchmark.md); the summary is in
[docs/benchmarks.md](docs/benchmarks.md).

## Configuration

Most users only need `sutraa mode`. The full reference is in
[docs/configuration.md](docs/configuration.md).

| Setting | Default | Purpose |
|---|---|---|
| `SUTRA_MODE` | `balanced` | Selects `off`, `balanced`, `aggressive` or `beast` |
| `SUTRA_ENABLED` | `1` | Disables compression and retention when set to `0` |
| `SUTRA_MAX_BYTES` | `24576` | Results at or below this size are left untouched |
| `SUTRA_STORE` | `1` | Set to `0` to stop retaining originals |
| `SUTRA_STORE_TTL_HOURS` | `168` | Original retention lifetime |

## What SUTRAa protects

- **Patches and diffs:** never rewritten.
- **Structured JSON:** never byte-sliced; rewrites remain valid JSON and keep
  the document's shape. Formatting may be normalised when a document is
  re-encoded; the stored original keeps the exact bytes.
- **Protected spans:** paths, URLs, commands, identifiers, numbers, negations,
  error terms, security terms and code fences are checked before an
  optimization is accepted.
- **Recovery:** an id is emitted only when the original was actually retained.
  If storage is disabled or retention fails, the original is returned unchanged.
- **Failure behaviour:** unexpected adapter or core errors leave the host's
  original result untouched.

The local store is **not encrypted**. It is permission-protected and bounded,
but processes running as the same user can read it. Tool output may contain
secrets; set `SUTRA_STORE=0` if you do not want originals retained.

See [docs/contract.md](docs/contract.md), [docs/recovery.md](docs/recovery.md)
and [SECURITY.md](SECURITY.md).

## Documentation

| Start here | What it covers |
|---|---|
| [docs/README.md](docs/README.md) | Full documentation index |
| [docs/integrations.md](docs/integrations.md) | Supported clients, mechanisms, evidence and limits |
| [docs/automatic-install.md](docs/automatic-install.md) | What `sutra install` and the installer change, with backups and rollback |
| [docs/modes.md](docs/modes.md) | Mode selection, effort bounds and migration |
| [docs/configuration.md](docs/configuration.md) | Environment variables, defaults and storage bounds |
| [docs/tui.md](docs/tui.md) | The terminal dashboard and plain/JSON fallbacks |
| [docs/recovery.md](docs/recovery.md) | Markers, restore modes, statuses and paging |
| [docs/benchmark.md](docs/benchmark.md) | Fixtures, method, limitations and reproduction |
| [docs/troubleshooting.md](docs/troubleshooting.md) | Integration and recovery problems |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Development and verification commands |
| [SECURITY.md](SECURITY.md) | Threat model and private reporting |

## Development and tests

```bash
git clone https://github.com/g0GobliN/sutraa.git
cd sutraa
python3 -m venv .venv
.venv/bin/pip install pytest ruff
.venv/bin/python -m pytest tests -q
.venv/bin/ruff check .
```

## Limitations

- **Frozen snapshot.** The code is unchanged since v0.6.3; there are no planned
  fixes or new host integrations here. Use
  [g0GobliN/sutra](https://github.com/g0GobliN/sutra) for active work.
- **Host capabilities differ.** Automatic replacement depends on each host's
  documented hooks. MCP registration by itself is an explicit tool interface,
  not interception.
- **Recovery is bounded.** The store has entry, total-size, count and TTL
  limits; each restore response is capped.
- **The store is not encrypted.** Use filesystem permissions appropriately or
  disable retention.
- **JSON formatting can change.** An over-budget document may be re-encoded
  compactly; every element, key and value is unchanged, but the layout is not
  restored. A document that needs a recovery id for a rewritten field stores
  the original bytes.
- **Larger modes are not guaranteed to save more.** They explore more bounded
  candidates; only validated, smaller candidates are accepted.
- **Not published on PyPI and no website.** Installation is from this
  repository with the curl installer above.

## License

SUTRAa is released under the [MIT License](LICENSE).

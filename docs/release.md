# Release status

SUTRAa is frozen at version **0.6.3**. This repository is an archive of the
original SUTRA tool-output compressor: there are no new releases, no package
registry publication, and no website. Active development moved to
[g0GobliN/sutra](https://github.com/g0GobliN/sutra).

## Version

The version is pinned in `__init__.py`, `plugin.yaml` and the dynamic
`pyproject.toml` field. `scripts/check_version.py` checks that they agree, and
CI enforces the same invariant. There is no release bump process for this
frozen repository.

## Installing the frozen snapshot

Use the source installer documented in [README.md](../README.md#install):

```bash
curl -fsSL https://raw.githubusercontent.com/g0GobliN/sutraa/main/install.sh | bash
```

It installs the repository's source archive into `~/.sutraa-venv` and adds
`sutraa`, `sutraa-tui`, `sutraa-mcp` and `sutraa-hook` shims in
`~/.local/bin`. It does not resolve or publish a package from a registry.

From a checkout:

```bash
git clone https://github.com/g0GobliN/sutraa.git
cd sutraa
python3 -m venv .venv
.venv/bin/pip install .
.venv/bin/sutra --version
```

## Historical release workflow

`.github/workflows/release.yml` remains in the archived tree, is
`workflow_dispatch` only, and is not part of the supported install path. Its
publishing environments are not configured for this frozen repository; do not
dispatch it. The workflow's invariant tests remain in
`tests/test_release_workflow.py` as a record of the original delivery checks.

## Changelog

[CHANGELOG.md](../CHANGELOG.md) is the historical changelog for this snapshot.

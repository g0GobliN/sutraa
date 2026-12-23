"""Behavior of the source-install bootstrappers around automatic agent wiring.

The scripts are exercised against a stubbed virtual environment so the tests
prove invocation order, source installation, shim creation, opt-out flags and
failure tolerance without touching a real interpreter, package index or agent
configuration.
"""

from __future__ import annotations

import os
import pathlib
import shutil
import stat
import subprocess
import sys

import pytest

pytestmark = pytest.mark.skipif(
    sys.platform == "win32" or shutil.which("bash") is None,
    reason="bootstrapper behavior tests use POSIX stub executables",
)

ROOT = pathlib.Path(__file__).resolve().parent.parent
INSTALL_SH = ROOT / "install.sh"
INSTALL_PS1 = ROOT / "install.ps1"
DEFAULT_SOURCE = "https://github.com/g0GobliN/sutraa/archive/main.tar.gz"

PYTHON_STUB = """#!/usr/bin/env bash
if [ "$1" = "--version" ]; then
    echo "Python 3.13.0"
    exit 0
fi
if [ "$1" = "-c" ]; then
    echo "3.13"
    exit 0
fi
exit 0
"""

VENV_PYTHON_STUB = """#!/usr/bin/env bash
printf '%s\\n' "python $*" >> "$FAKE_LOG"
exit 0
"""

SUTRA_STUB = """#!/usr/bin/env bash
printf '%s\\n' "sutra $*" >> "$FAKE_LOG"
if [ "$1" = "--version" ]; then
    echo "sutra 0.0.0"
    exit 0
fi
if [ "$1" = "install" ]; then
    if [ -n "${FAKE_INSTALL_OUTPUT:-}" ]; then
        printf '%s\\n' "$FAKE_INSTALL_OUTPUT"
    fi
    exit "${FAKE_INSTALL_EXIT:-0}"
fi
exit 0
"""


def _write_executable(path: pathlib.Path, text: str) -> None:
    path.write_text(text, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


@pytest.fixture
def stub_env(tmp_path):
    home = tmp_path / "home"
    home.mkdir()
    scripts = tmp_path / "bin"
    scripts.mkdir()
    python = scripts / "fake-python"
    _write_executable(python, PYTHON_STUB)

    venv = tmp_path / "venv"
    venv_bin = venv / "bin"
    venv_bin.mkdir(parents=True)
    _write_executable(venv_bin / "python", VENV_PYTHON_STUB)
    _write_executable(venv_bin / "sutra", SUTRA_STUB)

    shim_dir = tmp_path / "shims"
    log = tmp_path / "calls.log"
    env = {
        "HOME": str(home),
        "PATH": "/usr/bin:/bin",
        "SUTRAA_VENV": str(venv),
        "SUTRAA_BIN_DIR": str(shim_dir),
        "SUTRAA_PYTHON": str(python),
        "FAKE_LOG": str(log),
    }
    return env, venv, log, shim_dir


def _run_sh(args, env):
    return subprocess.run(
        ["bash", str(INSTALL_SH), *args],
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )


def _calls(log: pathlib.Path) -> list[str]:
    if not log.exists():
        return []
    return log.read_text(encoding="utf-8").splitlines()


def test_install_sh_installs_source_and_wires_detected_hosts(stub_env):
    env, venv, log, shim_dir = stub_env
    result = _run_sh([], env)
    assert result.returncode == 0, result.stderr
    calls = _calls(log)
    assert calls[0] == "python -m pip install --quiet --upgrade pip"
    assert (f"python -m pip install --quiet --force-reinstall --no-deps "
            f"{DEFAULT_SOURCE}") in calls
    assert "sutra --version" in calls
    assert calls[-1] == "sutra install"
    assert calls.index("sutra --version") < calls.index("sutra install")
    assert "wiring detected agent hosts" in result.stdout
    assert "wired automatically" in result.stdout
    assert "sutraa doctor" in result.stdout
    assert shim_dir.joinpath("sutraa").is_symlink()
    assert os.readlink(shim_dir / "sutraa") == str(venv / "bin" / "sutra")
    assert os.readlink(shim_dir / "sutraa-tui") == str(venv / "bin" / "sutra-tui")


def test_install_sh_accepts_a_local_source_override(stub_env):
    env, _venv, log, _shim_dir = stub_env
    result = _run_sh(["--source", str(ROOT)], env)
    assert result.returncode == 0, result.stderr
    calls = _calls(log)
    assert f"python -m pip install --quiet --force-reinstall --no-deps {ROOT}" in calls


def test_install_sh_no_integrations_flag_skips_wiring(stub_env):
    env, _venv, log, _shim_dir = stub_env
    result = _run_sh(["--no-integrations"], env)
    assert result.returncode == 0, result.stderr
    calls = _calls(log)
    assert "sutra --version" in calls
    assert "sutra install" not in calls
    assert "Agent wiring was skipped" in result.stdout


def test_install_sh_no_integrations_env_skips_wiring(stub_env):
    env, _venv, log, _shim_dir = stub_env
    env["SUTRAA_NO_INTEGRATIONS"] = "1"
    result = _run_sh([], env)
    assert result.returncode == 0, result.stderr
    assert "sutra install" not in _calls(log)
    assert "Agent wiring was skipped" in result.stdout


def test_install_sh_dry_run_reports_wiring_without_invoking_it(stub_env):
    env, _venv, log, shim_dir = stub_env
    result = _run_sh(["--dry-run"], env)
    assert result.returncode == 0, result.stderr
    assert not log.exists()
    assert not shim_dir.exists()
    assert "would install the source archive" in result.stdout
    assert "would link" in result.stdout
    assert "would wire detected agent hosts" in result.stdout
    assert "dry run; nothing was written" in result.stdout

    opt_out = _run_sh(["--dry-run", "--no-integrations"], env)
    assert opt_out.returncode == 0, opt_out.stderr
    assert "would skip agent wiring" in opt_out.stdout


def test_install_sh_no_clients_exit_does_not_abort(stub_env):
    env, _venv, log, _shim_dir = stub_env
    env["FAKE_INSTALL_EXIT"] = "1"
    env["FAKE_INSTALL_OUTPUT"] = "no supported client detected; name one with --client"
    result = _run_sh([], env)
    assert result.returncode == 0, result.stderr
    assert "sutra install" in _calls(log)
    assert "no supported agent host was detected" in result.stderr
    assert "sutraa: installed." in result.stdout
    assert "/sutraa install" in result.stderr


def test_install_sh_adapter_failure_does_not_abort(stub_env):
    env, _venv, log, _shim_dir = stub_env
    env["FAKE_INSTALL_EXIT"] = "1"
    env["FAKE_INSTALL_OUTPUT"] = "claude install failed: broken adapter"
    result = _run_sh([], env)
    assert result.returncode == 0, result.stderr
    assert "sutra install" in _calls(log)
    assert "exited with status 1" in result.stderr
    assert "some integrations may not be configured" in result.stderr
    assert "sutraa: installed." in result.stdout


def test_install_sh_uninstall_removes_shims_and_venv(stub_env):
    env, venv, log, shim_dir = stub_env
    shim_dir.mkdir()
    os.symlink(venv / "bin" / "sutra", shim_dir / "sutraa")
    result = _run_sh(["--uninstall"], env)
    assert result.returncode == 0, result.stderr
    assert "sutra uninstall" in _calls(log)
    assert not (shim_dir / "sutraa").exists()
    assert not venv.exists()
    assert "sutraa: uninstalled." in result.stdout


@pytest.fixture
def stub_ps_env(tmp_path):
    if shutil.which("pwsh") is None:
        pytest.skip("pwsh not available")
    home = tmp_path / "home"
    home.mkdir()
    scripts = tmp_path / "bin"
    scripts.mkdir()
    python = scripts / "fake-python"
    _write_executable(python, PYTHON_STUB)

    venv = tmp_path / "venv"
    venv_scripts = venv / "Scripts"
    venv_scripts.mkdir(parents=True)
    _write_executable(venv_scripts / "python.exe", VENV_PYTHON_STUB)
    _write_executable(venv_scripts / "sutra.exe", SUTRA_STUB)

    shim_dir = tmp_path / "shims"
    log = tmp_path / "calls.log"
    env = {
        "HOME": str(home),
        "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
        "SUTRAA_VENV": str(venv),
        "SUTRAA_BIN_DIR": str(shim_dir),
        "SUTRAA_PYTHON": str(python),
        "FAKE_LOG": str(log),
    }
    return env, venv, log, shim_dir


def _run_ps(args, env):
    return subprocess.run(
        ["pwsh", "-NoProfile", "-File", str(INSTALL_PS1), *args],
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )


def test_install_ps1_installs_source_and_wires_hosts(stub_ps_env):
    env, _venv, log, shim_dir = stub_ps_env
    result = _run_ps(["-Venv", env["SUTRAA_VENV"]], env)
    assert result.returncode == 0, result.stderr
    calls = _calls(log)
    assert (f"python -m pip install --quiet --force-reinstall --no-deps "
            f"{DEFAULT_SOURCE}") in calls
    assert "sutra --version" in calls
    assert calls[-1] == "sutra install"
    assert "wired automatically" in result.stdout
    assert shim_dir.joinpath("sutraa.cmd").is_file()
    assert env["SUTRAA_VENV"] in shim_dir.joinpath("sutraa.cmd").read_text(encoding="utf-8")


def test_install_ps1_tolerates_wiring_failure(stub_ps_env):
    env, _venv, log, _shim_dir = stub_ps_env
    env["FAKE_INSTALL_EXIT"] = "1"
    env["FAKE_INSTALL_OUTPUT"] = "no supported client detected; name one with --client"
    result = _run_ps(["-Venv", env["SUTRAA_VENV"]], env)
    assert result.returncode == 0, result.stderr
    assert "sutra install" in _calls(log)
    assert "no supported agent host was detected" in result.stdout + result.stderr
    assert "sutraa: installed." in result.stdout


def test_install_ps1_opt_out_and_dry_run(stub_ps_env):
    env, _venv, log, _shim_dir = stub_ps_env
    result = _run_ps(["-Venv", env["SUTRAA_VENV"], "-NoIntegrations"], env)
    assert result.returncode == 0, result.stderr
    assert "sutra install" not in _calls(log)
    assert "Agent wiring was skipped" in result.stdout

    log.unlink()
    env["SUTRAA_NO_INTEGRATIONS"] = "1"
    result = _run_ps(["-Venv", env["SUTRAA_VENV"]], env)
    assert result.returncode == 0, result.stderr
    assert "sutra install" not in _calls(log)

    log.unlink()
    env.pop("SUTRAA_NO_INTEGRATIONS")
    dry = _run_ps(["-Venv", env["SUTRAA_VENV"], "-DryRun"], env)
    assert dry.returncode == 0, dry.stderr
    assert not log.exists()
    assert "would wire detected agent hosts" in dry.stdout
    dry_opt_out = _run_ps(
        ["-Venv", env["SUTRAA_VENV"], "-DryRun", "-NoIntegrations"], env)
    assert dry_opt_out.returncode == 0, dry_opt_out.stderr
    assert "would skip agent wiring" in dry_opt_out.stdout

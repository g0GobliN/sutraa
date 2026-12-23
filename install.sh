#!/usr/bin/env bash
# SUTRAa installer for Linux and macOS.
#
# Installs the frozen original SUTRA tool-output compressor from this repository
# into an isolated virtual environment, adds `sutraa` shims in ~/.local/bin,
# verifies the CLI, and wires every detected supported agent host. No package
# registry is used. Safe to re-run: the source is reinstalled into the existing
# environment and the shims are refreshed.
#
#   curl -fsSL https://raw.githubusercontent.com/g0GobliN/sutraa/main/install.sh | bash
#   ./install.sh --dry-run
#   ./install.sh --no-integrations
#   ./install.sh --uninstall
#
# Environment overrides:
#   SUTRAA_VENV              virtual environment (default: ~/.sutraa-venv)
#   SUTRAA_BIN_DIR           shim directory (default: ~/.local/bin)
#   SUTRAA_SOURCE            source archive URL or local checkout (default: main archive)
#   SUTRAA_REF               branch or tag for the default source URL (default: main)
#   SUTRAA_PYTHON            interpreter to use (default: newest python >= 3.11)
#   SUTRAA_NO_INTEGRATIONS   set to 1 to install the package only
set -euo pipefail

REPO="g0GobliN/sutraa"
REF="${SUTRAA_REF:-main}"
SOURCE="${SUTRAA_SOURCE:-https://github.com/${REPO}/archive/${REF}.tar.gz}"
VENV="${SUTRAA_VENV:-$HOME/.sutraa-venv}"
BIN_DIR="${SUTRAA_BIN_DIR:-$HOME/.local/bin}"
DRY_RUN=0
UNINSTALL=0
NO_INTEGRATIONS=0
if [ -n "${SUTRAA_NO_INTEGRATIONS:-}" ] && [ "${SUTRAA_NO_INTEGRATIONS}" != "0" ]; then
    NO_INTEGRATIONS=1
fi

usage() {
    cat <<EOF
SUTRAa installer

usage: install.sh [--dry-run] [--no-integrations] [--venv PATH] [--bin-dir PATH]
                  [--source PATH_OR_URL] [--ref REF] [--uninstall] [--help]

  --dry-run           print the actions without writing anything
  --no-integrations   install the package only; do not run sutra install
  --venv PATH         install into PATH (default: \$SUTRAA_VENV or ~/.sutraa-venv)
  --bin-dir PATH      write the sutraa shims in PATH (default: ~/.local/bin)
  --source PATH_OR_URL  install from a local checkout/archive or another archive URL
  --ref REF           branch or tag for the default GitHub archive (default: main)
  --uninstall         remove the sutraa shims, agent wiring and virtual environment
  --help              show this message

The installer fetches this repository's source archive; it does not install
from PyPI. Detected supported agent hosts are wired automatically after the
package verifies. Set SUTRAA_NO_INTEGRATIONS=1 for the same opt-out as
--no-integrations.
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --dry-run|-n) DRY_RUN=1; shift ;;
        --no-integrations) NO_INTEGRATIONS=1; shift ;;
        --uninstall) UNINSTALL=1; shift ;;
        --venv)
            if [ "$#" -lt 2 ]; then
                echo "sutraa: --venv needs a path" >&2
                exit 2
            fi
            VENV="$2"; shift 2 ;;
        --bin-dir)
            if [ "$#" -lt 2 ]; then
                echo "sutraa: --bin-dir needs a path" >&2
                exit 2
            fi
            BIN_DIR="$2"; shift 2 ;;
        --source)
            if [ "$#" -lt 2 ]; then
                echo "sutraa: --source needs a path or URL" >&2
                exit 2
            fi
            SOURCE="$2"; shift 2 ;;
        --ref)
            if [ "$#" -lt 2 ]; then
                echo "sutraa: --ref needs a branch or tag" >&2
                exit 2
            fi
            REF="$2"
            if [ -z "${SUTRAA_SOURCE:-}" ]; then
                SOURCE="https://github.com/${REPO}/archive/${REF}.tar.gz"
            fi
            shift 2 ;;
        --help|-h) usage; exit 0 ;;
        *)
            echo "sutraa: unknown option $1" >&2
            usage >&2
            exit 2 ;;
    esac
done

shim_names() {
    printf '%s\n' sutraa sutraa-tui sutraa-mcp sutraa-hook
}

shim_target() {
    case "$1" in
        sutraa) printf '%s\n' "$VENV/bin/sutra" ;;
        sutraa-tui) printf '%s\n' "$VENV/bin/sutra-tui" ;;
        sutraa-mcp) printf '%s\n' "$VENV/bin/sutra-mcp" ;;
        sutraa-hook) printf '%s\n' "$VENV/bin/sutra-hook" ;;
    esac
}

if [ "$UNINSTALL" -eq 1 ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "sutraa: would run $VENV/bin/sutra uninstall (agent wiring)"
        for name in $(shim_names); do
            echo "sutraa: would remove $BIN_DIR/$name if owned by this install"
        done
        echo "sutraa: would remove $VENV"
        echo "sutraa: dry run; nothing was written"
        exit 0
    fi
    if [ -x "$VENV/bin/sutra" ]; then
        echo "sutraa: removing SUTRAa-owned agent integrations"
        if ! "$VENV/bin/sutra" uninstall; then
            echo "sutraa: warning: sutra uninstall reported a problem; continuing" >&2
        fi
    fi
    for name in $(shim_names); do
        path="$BIN_DIR/$name"
        if [ -L "$path" ]; then
            target="$(readlink "$path" 2>/dev/null || true)"
            case "$target" in
                "$VENV"/*)
                    rm -f "$path"
                    echo "sutraa: removed $path" ;;
                *)
                    echo "sutraa: leaving $path (its target is not in $VENV)" >&2 ;;
            esac
        elif [ -e "$path" ]; then
            echo "sutraa: leaving $path (not a symlink owned by this install)" >&2
        fi
    done
    case "$VENV" in
        ""|"/"|"$HOME")
            echo "sutraa: refusing to remove unsafe virtual environment path '$VENV'" >&2
            exit 2 ;;
    esac
    if [ -e "$VENV" ]; then
        rm -rf "$VENV"
        echo "sutraa: removed $VENV"
    fi
    echo "sutraa: uninstalled."
    exit 0
fi

supports_python() {
    "$1" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' \
        >/dev/null 2>&1
}

find_python() {
    if [ -n "${SUTRAA_PYTHON:-}" ]; then
        if supports_python "$SUTRAA_PYTHON"; then
            printf '%s\n' "$SUTRAA_PYTHON"
            return 0
        fi
        echo "sutraa: SUTRAA_PYTHON=$SUTRAA_PYTHON is not Python 3.11 or newer" >&2
        return 1
    fi
    for candidate in python3.14 python3.13 python3.12 python3.11 python3 python; do
        if command -v "$candidate" >/dev/null 2>&1 && supports_python "$candidate"; then
            command -v "$candidate"
            return 0
        fi
    done
    return 1
}

if ! PYTHON="$(find_python)"; then
    cat >&2 <<'EOF'
sutraa: Python 3.11 or newer is required and none was found.

Install Python first, then re-run this script:
  - Debian/Ubuntu:  sudo apt install python3 python3-venv
  - Fedora:         sudo dnf install python3
  - macOS:          brew install python
EOF
    exit 1
fi

echo "sutraa: using $("$PYTHON" --version 2>&1) at $PYTHON"
echo "sutraa: virtual environment: $VENV"
echo "sutraa: source: $SOURCE"
echo "sutraa: shims: $BIN_DIR/sutraa"

if [ "$DRY_RUN" -eq 1 ]; then
    if [ -d "$VENV" ]; then
        echo "sutraa: would reuse the existing environment"
    else
        echo "sutraa: would create the environment"
    fi
    echo "sutraa: would install the source archive $SOURCE"
    echo "sutraa: would verify $VENV/bin/sutra --version"
    echo "sutraa: would link $(shim_names | tr '\n' ' ' )in $BIN_DIR"
    if [ "$NO_INTEGRATIONS" -eq 1 ]; then
        echo "sutraa: would skip agent wiring (--no-integrations)"
    else
        echo "sutraa: would wire detected agent hosts with $VENV/bin/sutra install"
    fi
    echo "sutraa: dry run; nothing was written"
    exit 0
fi

if [ -d "$VENV" ]; then
    echo "sutraa: reusing the existing environment"
else
    "$PYTHON" -m venv "$VENV"
fi

"$VENV/bin/python" -m pip install --quiet --upgrade pip
"$VENV/bin/python" -m pip install --quiet --force-reinstall --no-deps "$SOURCE"
"$VENV/bin/sutra" --version

mkdir -p "$BIN_DIR"
SHIMS_OK=1
for name in $(shim_names); do
    path="$BIN_DIR/$name"
    target="$(shim_target "$name")"
    if [ -e "$path" ] && [ ! -L "$path" ]; then
        echo "sutraa: not overwriting existing file $path" >&2
        SHIMS_OK=0
        continue
    fi
    ln -sfn "$target" "$path"
done

WIRING_OK=1
if [ "$NO_INTEGRATIONS" -eq 0 ]; then
    echo "sutraa: wiring detected agent hosts"
    if INSTALL_OUTPUT="$("$VENV/bin/sutra" install 2>&1)"; then
        printf '%s\n' "$INSTALL_OUTPUT"
    else
        INSTALL_STATUS=$?
        WIRING_OK=0
        printf '%s\n' "$INSTALL_OUTPUT"
        case "$INSTALL_OUTPUT" in
            *"no supported client detected"*)
                echo "sutraa: warning: no supported agent host was detected; no integrations were configured." >&2
                ;;
            *)
                echo "sutraa: warning: sutra install exited with status $INSTALL_STATUS; some integrations may not be configured." >&2
                ;;
        esac
        echo "sutraa: the package is installed. Once a supported host is installed, run:" >&2
        echo "  $BIN_DIR/sutraa install" >&2
    fi
fi

cat <<EOF

sutraa: installed.

Add the shims to this shell:
  export PATH="$BIN_DIR:\$PATH"

Run the frozen tool-output compressor:
  sutraa --version
  sutraa detect
  sutraa-tui --plain
EOF

if [ "$SHIMS_OK" -eq 0 ]; then
    echo
    echo "sutraa: warning: one or more shims were not created; use $VENV/bin/sutra directly." >&2
fi

if [ "$NO_INTEGRATIONS" -eq 0 ]; then
    if [ "$WIRING_OK" -eq 1 ]; then
        cat <<EOF

Detected agent hosts were wired automatically.
Verify the integrations with:
  sutraa doctor

To configure a host installed later, run:
  sutraa install
EOF
    else
        cat <<EOF

Agent wiring reported a problem; see the warning above.
Verify the integrations with:
  sutraa doctor

Once a supported host is available or the issue is fixed, run:
  sutraa install
EOF
    fi
else
    cat <<EOF

Agent wiring was skipped (--no-integrations).
Once a supported host is installed, wire it with:
  sutraa install

Verify the integrations with:
  sutraa doctor
EOF
fi

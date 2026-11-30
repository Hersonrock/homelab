#!/usr/bin/env bash
#
# claude_code.sh - install or uninstall Claude Code (terminal CLI)
#
# Usage:
#   ./claude_code.sh install            install with the official native installer
#   ./claude_code.sh uninstall          remove the binary, keep settings/history
#   ./claude_code.sh uninstall --purge  also remove ~/.claude and ~/.claude.json
#
# Run as your normal user, NOT with sudo: it installs into ~/.local.
# Source: https://code.claude.com/docs/en/setup

set -euo pipefail

BIN="$HOME/.local/bin/claude"
DATA="$HOME/.local/share/claude"

if [ "$(id -u)" -eq 0 ]; then
    echo "Don't run this as root/sudo - it installs into your own home folder."
    exit 1
fi

do_install() {
    if command -v claude >/dev/null 2>&1; then
        echo "Claude Code already installed: $(claude --version)"
        exit 0
    fi

    if ! command -v curl >/dev/null 2>&1; then
        echo "curl is required: sudo apt-get install -y curl"
        exit 1
    fi

    echo "Installing Claude Code (no progress output while it downloads)..."
    curl -fsSL https://claude.ai/install.sh | bash

    if [ -x "$BIN" ]; then
        echo "Installed: $("$BIN" --version)"
    else
        echo "Install failed: $BIN not found"
        exit 1
    fi

    # The installer puts claude in ~/.local/bin; make sure it's on PATH
    case ":$PATH:" in
        *":$HOME/.local/bin:"*) ;;
        *)
            echo
            echo "~/.local/bin is not on your PATH. Add this to ~/.bashrc:"
            echo '  export PATH="$HOME/.local/bin:$PATH"'
            ;;
    esac

    echo
    echo "Open a new terminal, cd into a project and run: claude"
    echo "It will ask you to log in the first time."
}

do_uninstall() {
    local purge="${1:-}"

    if [ ! -e "$BIN" ] && [ ! -d "$DATA" ]; then
        echo "No native install found in ~/.local."
    else
        rm -f "$BIN"
        rm -rf "$DATA"
        echo "Removed Claude Code binary and versions."
    fi

    if [ "$purge" = "--purge" ]; then
        echo
        echo "This deletes ALL Claude Code settings, MCP config and session history:"
        echo "  ~/.claude  ~/.claude.json"
        read -r -p "Type 'yes' to continue: " answer
        if [ "$answer" = "yes" ]; then
            rm -rf "$HOME/.claude"
            rm -f "$HOME/.claude.json"
            echo "Settings removed."
        else
            echo "Kept settings."
        fi
    else
        echo "Settings kept in ~/.claude (use --purge to remove them)."
    fi

    if command -v claude >/dev/null 2>&1; then
        echo
        echo "Warning: 'claude' still resolves to $(command -v claude)"
        echo "You probably have a second install (npm or apt) - remove that too."
    fi
}

case "${1:-}" in
    install)   do_install ;;
    uninstall) do_uninstall "${2:-}" ;;
    *)
        echo "Usage: $0 {install|uninstall [--purge]}"
        exit 1
        ;;
esac

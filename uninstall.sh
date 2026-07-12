#!/usr/bin/env bash
# Remove the cc-openai-proxy setup. Does NOT uninstall Claude Code or your
# ChatGPT/Codex OAuth tokens unless you pass --purge.
set -euo pipefail

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }

say "Stopping cliproxyapi service…"
brew services stop cliproxyapi >/dev/null 2>&1 || true

say "Removing shell module + ~/.zshrc source line…"
rm -f "${HOME}/.config/claudex/claudex.zsh"
rmdir "${HOME}/.config/claudex" 2>/dev/null || true
if [[ -f "${HOME}/.zshrc" ]]; then
  grep -vF 'cc-openai-proxy' "${HOME}/.zshrc" > "${HOME}/.zshrc.tmp" && mv "${HOME}/.zshrc.tmp" "${HOME}/.zshrc"
fi

if [[ "${1:-}" == "--purge" ]]; then
  say "Purging: uninstalling cliproxyapi + OAuth tokens…"
  brew uninstall cliproxyapi >/dev/null 2>&1 || true
  rm -rf "${HOME}/.cli-proxy-api"
  rm -f "$(brew --prefix)/etc/cliproxyapi.conf" "$(brew --prefix)"/etc/cliproxyapi.conf.bak.* 2>/dev/null || true
fi

say "Done. Restart your terminal. 'claude' is unaffected."

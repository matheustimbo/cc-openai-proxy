#!/usr/bin/env bash
# cc-openai-proxy installer.
# Wires the Claude Code CLI to run non-Claude (OpenAI) models through a local
# CLIProxyAPI that reuses your ChatGPT/Codex OAuth login.
#
#   ./install.sh              # full setup (installs, configures, logs in, starts)
#   ./install.sh --no-login   # skip the interactive Codex OAuth step
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DO_LOGIN=1
[[ "${1:-}" == "--no-login" ]] && DO_LOGIN=0

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m warn:\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m error:\033[0m %s\n' "$*" >&2; exit 1; }

# --- prerequisites ------------------------------------------------------------
command -v brew >/dev/null 2>&1 || die "Homebrew is required: https://brew.sh"
command -v claude >/dev/null 2>&1 || warn "'claude' (Claude Code) not found on PATH — install it so 'claudex' works."

BREW_PREFIX="$(brew --prefix)"
CONF="${BREW_PREFIX}/etc/cliproxyapi.conf"

# --- 1. install the proxy -----------------------------------------------------
if brew list cliproxyapi >/dev/null 2>&1; then
  say "cliproxyapi already installed ($(cliproxyapi --version 2>&1 | head -1))"
else
  say "Installing cliproxyapi…"
  brew install cliproxyapi
fi

# --- 2. token (reuse existing, else generate) ---------------------------------
TOKEN=""
if [[ -f "$CONF" ]]; then
  TOKEN="$(sed -nE 's/^[[:space:]]*-[[:space:]]*"(cliproxy-[^"]+)".*/\1/p' "$CONF" | head -1 || true)"
fi
if [[ -z "$TOKEN" ]]; then
  TOKEN="cliproxy-$(openssl rand -hex 16)"
  say "Generated new proxy token."
else
  say "Reusing existing proxy token from $CONF"
fi

# --- 3. write proxy config ----------------------------------------------------
if [[ -f "$CONF" ]]; then
  cp "$CONF" "${CONF}.bak.$(date +%s)"
  say "Backed up existing config."
fi
sed "s|__CLAUDEX_TOKEN__|${TOKEN}|g" "${SCRIPT_DIR}/config.template.yaml" > "$CONF"
say "Wrote config → $CONF"

# --- 4. install the zsh module ------------------------------------------------
DEST_DIR="${HOME}/.config/claudex"
DEST="${DEST_DIR}/claudex.zsh"
mkdir -p "$DEST_DIR"
sed "s|__CLAUDEX_TOKEN__|${TOKEN}|g" "${SCRIPT_DIR}/shell/claudex.zsh" > "$DEST"
say "Installed shell module → $DEST"

ZSHRC="${HOME}/.zshrc"
SOURCE_LINE="[ -f \"\$HOME/.config/claudex/claudex.zsh\" ] && source \"\$HOME/.config/claudex/claudex.zsh\"  # cc-openai-proxy"
if [[ -f "$ZSHRC" ]] && grep -qF 'cc-openai-proxy' "$ZSHRC"; then
  say "~/.zshrc already sources the module."
else
  printf '\n%s\n' "$SOURCE_LINE" >> "$ZSHRC"
  say "Added source line to ~/.zshrc"
fi

# --- 5. Codex OAuth login -----------------------------------------------------
if [[ "$DO_LOGIN" == "1" ]]; then
  if ls "${HOME}/.cli-proxy-api/"codex-*.json >/dev/null 2>&1; then
    say "Codex login already present — skipping."
  else
    say "Opening Codex OAuth login (browser)…"
    cliproxyapi -codex-login || warn "Login did not complete. Re-run: cliproxyapi -codex-login"
  fi
else
  warn "Skipped login (--no-login). Run later: cliproxyapi -codex-login"
fi

# --- 6. start the service -----------------------------------------------------
say "Starting cliproxyapi service…"
brew services restart cliproxyapi >/dev/null 2>&1 || brew services start cliproxyapi

# --- 7. verify ----------------------------------------------------------------
say "Verifying proxy on :8317…"
ok=0
for _ in 1 2 3 4 5 6; do
  if curl -fsS -m 3 "http://127.0.0.1:8317/v1/models" -H "Authorization: Bearer ${TOKEN}" >/dev/null 2>&1; then
    ok=1; break
  fi
  sleep 1
done
if [[ "$ok" == "1" ]]; then
  say "Proxy is up. Models available:"
  curl -fsS -m 5 "http://127.0.0.1:8317/v1/models" -H "Authorization: Bearer ${TOKEN}" \
    | grep -oE '"id"[[:space:]]*:[[:space:]]*"[^"]+"' | sed -E 's/.*"([^"]+)"$/  - \1/' | sort -u || true
else
  warn "Proxy not responding yet. Check: brew services info cliproxyapi"
fi

cat <<'DONE'

✓ Done. Open a new terminal (or: source ~/.zshrc), then:

    claude       # Claude, Anthropic direct (unchanged)
    claudex      # Claude Code harness on gpt-5.6-sol via the proxy
    claudexp     # pick any proxy model, then launch

Switch model for one run:   CLAUDEX_MODEL=gpt-5.6-terra claudex
DONE

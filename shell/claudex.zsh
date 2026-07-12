# ── claudex: run the Claude Code harness on non-Claude (OpenAI) models ─────────
# Installed by cc-openai-proxy. Routes Claude Code through a local CLIProxyAPI
# (:8317) that reuses your ChatGPT/Codex OAuth login.
#
#   claude                               # untouched — Claude, Anthropic direct
#   claudex                              # start on $CLAUDEX_OPUS (default gpt-5.6-sol)
#   CLAUDEX_MODEL=gpt-5.6-terra claudex  # any model, this run only
#   claudexp                             # interactive picker over ALL proxy models
#
# The built-in /model picker only shows Claude's 3 tier slots; they map to:
#   Opus → $CLAUDEX_OPUS   Sonnet → $CLAUDEX_SONNET   Haiku → $CLAUDEX_HAIKU
# so inside a session /model switches between those three. Override via env.

: "${CLAUDEX_PORT:=8317}"
: "${CLAUDEX_OPUS:=gpt-5.6-sol}"
: "${CLAUDEX_SONNET:=gpt-5.6-terra}"
: "${CLAUDEX_HAIKU:=gpt-5.4-mini}"
export CLAUDEX_PROXY_TOKEN="__CLAUDEX_TOKEN__"

claudex() {
  local model="${CLAUDEX_MODEL:-$CLAUDEX_OPUS}"
  ANTHROPIC_BASE_URL="http://127.0.0.1:${CLAUDEX_PORT}" \
  ANTHROPIC_AUTH_TOKEN="$CLAUDEX_PROXY_TOKEN" \
  ANTHROPIC_DEFAULT_OPUS_MODEL="$CLAUDEX_OPUS" \
  ANTHROPIC_DEFAULT_SONNET_MODEL="$CLAUDEX_SONNET" \
  ANTHROPIC_DEFAULT_HAIKU_MODEL="$CLAUDEX_HAIKU" \
  CLAUDE_CODE_SUBAGENT_MODEL="$model" \
  CLAUDE_CODE_ALWAYS_ENABLE_EFFORT=1 \
  CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY=3 \
  ENABLE_TOOL_SEARCH=false \
  claude --model "$model" "$@"
}

# List every model the proxy exposes, pick one, launch claudex on it.
claudexp() {
  local models pick
  models=$(curl -fsS -m 5 "http://127.0.0.1:${CLAUDEX_PORT}/v1/models" \
             -H "Authorization: Bearer $CLAUDEX_PROXY_TOKEN" 2>/dev/null \
           | grep -oE '"id"[[:space:]]*:[[:space:]]*"[^"]+"' \
           | sed -E 's/.*"([^"]+)"$/\1/' | sort -u)
  if [[ -z "$models" ]]; then
    echo "claudexp: proxy not reachable on :${CLAUDEX_PORT} — run 'brew services start cliproxyapi'"
    return 1
  fi
  if command -v fzf >/dev/null 2>&1; then
    pick=$(printf '%s\n' "$models" | fzf --prompt='model> ' --height=40%)
  else
    printf '%s\n' "$models" | nl -w2 -s') '
    printf 'pick #: '; local n; read -r n
    pick=$(printf '%s\n' "$models" | sed -n "${n}p")
  fi
  [[ -z "$pick" ]] && { echo "cancelled"; return 1; }
  echo "→ launching claudex on $pick"
  CLAUDEX_MODEL="$pick" claudex "$@"
}

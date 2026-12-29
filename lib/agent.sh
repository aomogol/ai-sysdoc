# Ajan başlatıcı
SKILL_HINT="sysdoc-diagnose skill'ini kullan."

build_prompt() {
  local ctx=$1 rule="Hiçbir değişikliği uygulamadan önce kullanıcıdan onay al."
  [[ $MODE == readonly ]] && rule="SALT OKUNUR MOD: hiçbir dosyayı değiştirme, sadece teşhis ve öneri sun."
  printf '%s\nAşağıdaki Linux hata bağlamını incele, kök nedeni bul, çözüm öner ve gerekiyorsa upstream bug raporu taslağı hazırla. %s\n\n%s\n' "$SKILL_HINT" "$rule" "$ctx"
}

detect_terminal() {
  [[ $TERMINAL != auto ]] && { echo "$TERMINAL"; return; }
  for t in kitty alacritty foot wezterm konsole gnome-terminal xterm; do
    command -v "$t" >/dev/null && { echo "$t"; return; }
  done
}

run_agent() {
  local f; f=$(mktemp --suffix=.md /tmp/ai-sysdoc.XXXXXX)
  build_prompt "$1" >"$f"
  local cmd
  case "$AGENT" in
    claude)   cmd="claude \"\$(cat '$f')\"" ;;
    codex)    cmd="codex \"\$(cat '$f')\"" ;;
    opencode) cmd="opencode run \"\$(cat '$f')\"" ;;
    ollama)   cmd="ollama run ${OLLAMA_MODEL:-qwen2.5-coder} < '$f'; read -rp 'Enter...'" ;;
    *) echo "Bilinmeyen ajan: $AGENT" >&2; return 1 ;;
  esac
  if [[ -t 1 ]]; then bash -c "$cmd"
  else local term; term=$(detect_terminal); "$term" -e bash -c "$cmd"; fi
}

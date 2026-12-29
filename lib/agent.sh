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
  local run
  case "$AGENT" in
    claude)   run='claude "$p"' ;;
    codex)    run='codex "$p"' ;;
    opencode) run='opencode run "$p"' ;;
    ollama)   run="ollama run ${OLLAMA_MODEL:-qwen2.5-coder} \"\$p\"; read -rp 'Enter...'" ;;
    *) echo "Bilinmeyen ajan: $AGENT" >&2; return 1 ;;
  esac
  local f; f=$(mktemp --suffix=.md /tmp/ai-sysdoc.XXXXXX)
  build_prompt "$1" >"$f"
  # Prompt okunur okunmaz dosya silinir; ajan ne kadar açık kalırsa kalsın /tmp'de iz kalmaz.
  local cmd="p=\$(cat '$f'); rm -f '$f'; $run"
  if [[ -t 1 ]]; then bash -c "$cmd"
  else
    local term; term=$(detect_terminal)
    if [[ -z $term ]]; then echo "Terminal bulunamadı" >&2; rm -f "$f"; return 1; fi
    "$term" -e bash -c "$cmd" || { rm -f "$f"; return 1; }
  fi
}

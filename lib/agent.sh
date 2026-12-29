# Ajan başlatıcı
SKILL_HINT="sysdoc-diagnose skill'ini kullan."

build_prompt() {
  local ctx=$1 rule="Hiçbir değişikliği uygulamadan önce kullanıcıdan onay al."
  [[ $MODE == readonly ]] && rule="SALT OKUNUR MOD: hiçbir dosyayı değiştirme, sadece teşhis ve öneri sun."
  printf '%s\nÇalışma klasörün: %s. Geçici dosyaları yalnızca bu klasöre yaz, $HOME altına dosya oluşturma.\nAşağıdaki Linux hata bağlamını incele, kök nedeni bul, çözüm öner ve gerekiyorsa upstream bug raporu taslağı hazırla. %s\n\n%s\n' "$SKILL_HINT" "${SCRATCH:-$WORK_DIR}" "$rule" "$ctx"
}

# Varsayılan terminali masaüstü ayarlarından bul. Çıktı: komut + "çalıştır" ayırıcısı.
detect_terminal() {
  local t=""
  if [[ $TERMINAL != auto ]]; then t=$TERMINAL
  elif command -v xdg-terminal-exec >/dev/null; then echo "xdg-terminal-exec"; return
  elif [[ ${XDG_CURRENT_DESKTOP:-} == *KDE* ]]; then
    t=$(kreadconfig6 --file kdeglobals --group General --key TerminalApplication 2>/dev/null \
        || kreadconfig5 --file kdeglobals --group General --key TerminalApplication 2>/dev/null)
    t=${t:-konsole}
  elif [[ ${XDG_CURRENT_DESKTOP:-} == *GNOME* ]] && command -v gsettings >/dev/null; then
    t=$(gsettings get org.gnome.desktop.default-applications.terminal exec 2>/dev/null | tr -d "'")
  fi
  [[ -z $t || ! $(command -v "${t%% *}") ]] && t=""
  if [[ -z $t ]]; then
    for c in konsole gnome-terminal kitty alacritty foot wezterm xterm; do
      command -v "$c" >/dev/null && { t=$c; break; }
    done
  fi
  [[ -z $t ]] && return
  case "${t##*/}" in
    gnome-terminal|kgx|ptyxis) echo "$t --" ;;
    wezterm) echo "$t start --" ;;
    *) echo "$t -e" ;;
  esac
}

# Ajan çalışma alanı: $HOME'u kirletmemek için sabit, tek bir klasör (XDG state).
WORK_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/ai-sysdoc/work"
prepare_workdir() {
  local base="${WORK_DIR%/work}"
  # Eski sürümün (systemd StateDirectory) bıraktığı ~/.config yönlendirmesini kaldır
  [[ -L $base ]] && rm -f "$base"
  mkdir -p -m 700 "$WORK_DIR/scratch"
  # 7 günden eski geçici çalışma dosyalarını temizle
  find "$WORK_DIR/scratch" -mindepth 1 -maxdepth 1 -mtime +7 -exec rm -rf {} + 2>/dev/null || true
  local id; id="$(date +%Y%m%d-%H%M%S)-$$"
  mkdir -p "$WORK_DIR/scratch/$id"; echo "$WORK_DIR/scratch/$id"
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
  SCRATCH=$(prepare_workdir); cd "$WORK_DIR" || return 1
  local f; f=$(mktemp --suffix=.md /tmp/ai-sysdoc.XXXXXX)
  build_prompt "$1" >"$f"
  # Prompt okunur okunmaz dosya silinir; ajan ne kadar açık kalırsa kalsın /tmp'de iz kalmaz.
  local cmd="p=\$(cat '$f'); rm -f '$f'; $run"
  if [[ -t 1 ]]; then bash -c "$cmd"
  else
    local term; term=$(detect_terminal)
    if [[ -z $term ]]; then echo "Terminal bulunamadı" >&2; rm -f "$f"; return 1; fi
    # shellcheck disable=SC2086
    $term bash -c "$cmd" || { rm -f "$f"; return 1; }
  fi
}

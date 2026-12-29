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

# Salt okunur modda ajan, kendi izin sistemiyle kısıtlanır; prompt kuralına güvenilmez.
# Yalnızca okuyan teşhis komutları onaysız çalışır, geri kalan her kabuk komutu onay ister.
CLAUDE_RO_ALLOW=(Read Grep Glob WebSearch WebFetch
  "Bash(coredumpctl info:*)" "Bash(coredumpctl list:*)" "Bash(journalctl:*)" "Bash(systemctl status:*)"
  "Bash(systemctl --user status:*)" "Bash(pacman -Q:*)" "Bash(dpkg -S:*)" "Bash(dpkg -l:*)"
  "Bash(rpm -q:*)" "Bash(uname:*)" "Bash(ldd:*)" "Bash(file:*)" "Bash(readelf:*)" "Bash(objdump:*)")
CLAUDE_RO_DENY=(Edit Write NotebookEdit "Bash(sudo:*)" "Bash(rm:*)" "Bash(pacman -S:*)" "Bash(pacman -R:*)"
  "Bash(pacman -U:*)" "Bash(apt:*)" "Bash(apt-get:*)" "Bash(dnf:*)" "Bash(systemctl start:*)" "Bash(systemctl stop:*)"
  "Bash(systemctl restart:*)" "Bash(systemctl enable:*)" "Bash(systemctl disable:*)")

# Ajan komutunu üretir. $p prompt, $scratch olay klasörü (alt kabukta tanımlı).
agent_command() {
  local ro=0; [[ $MODE == readonly ]] && ro=1
  case "$AGENT" in
    claude)
      if ((ro)); then
        # manual: listede olmayan her araç onay ister; auto/bypass ayarı ezilir
        printf '%s' 'claude --permission-mode manual --add-dir "$scratch"'
        printf ' --allowedTools'; printf ' %q' "${CLAUDE_RO_ALLOW[@]}"
        printf ' --disallowedTools'; printf ' %q' "${CLAUDE_RO_DENY[@]}"
        printf '%s' ' -- "$p"'
      else
        printf '%s' 'claude --permission-mode manual --add-dir "$scratch" -- "$p"'
      fi ;;
    codex)
      if ((ro)); then printf '%s' 'codex --sandbox read-only --ask-for-approval on-request -C "$scratch" "$p"'
      else printf '%s' 'codex --sandbox workspace-write --ask-for-approval on-request -C "$scratch" "$p"'; fi ;;
    opencode)
      # opencode izinleri yapılandırma ile verilir: düzenleme ve kabuk her zaman onay ister
      if ((ro)); then printf '%s' 'OPENCODE_CONFIG_CONTENT='\''{"permission":{"edit":"deny","bash":"ask","webfetch":"allow"}}'\'' opencode run "$p"'
      else printf '%s' 'opencode run "$p"'; fi ;;
    ollama)
      # ollama araç çalıştırmaz, yapısı gereği salt okunur
      printf '%s' "ollama run ${OLLAMA_MODEL:-qwen2.5-coder} \"\$p\"; read -rp 'Enter...'" ;;
    *) return 1 ;;
  esac
}

run_agent() {
  local run
  run=$(agent_command) || { echo "Bilinmeyen ajan: $AGENT" >&2; return 1; }
  SCRATCH=$(prepare_workdir); cd "$WORK_DIR" || return 1
  local f; f=$(mktemp --suffix=.md /tmp/ai-sysdoc.XXXXXX)
  build_prompt "$1" >"$f"
  # Prompt okunur okunmaz dosya silinir; ajan ne kadar açık kalırsa kalsın /tmp'de iz kalmaz.
  local cmd="p=\$(cat '$f'); rm -f '$f'; scratch=$(printf %q "$SCRATCH"); $run"
  if [[ -t 1 ]]; then bash -c "$cmd"
  else
    local term; term=$(detect_terminal)
    if [[ -z $term ]]; then echo "Terminal bulunamadı" >&2; rm -f "$f"; return 1; fi
    # shellcheck disable=SC2086
    $term bash -c "$cmd" || { rm -f "$f"; return 1; }
  fi
}

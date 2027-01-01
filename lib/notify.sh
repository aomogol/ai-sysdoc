# Bildirim ve izleme
MUTE_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/ai-sysdoc/mute"

# Eylemli bildirim gösterir. Çıktı: 1. satır seçilen eylem, 2. satır Wayland/X11 etkinleştirme token'ı.
# Token, açılacak pencerenin öne gelip odak alması için gerekir (yoksa KWin pencereyi arkada açar).
ask_action() {
  local tokf act tok=""
  if [[ -n ${AI_SYSDOC_TEST_ACTION:-} ]]; then printf '%s\n\n' "$AI_SYSDOC_TEST_ACTION"; return; fi
  tokf=$(mktemp); act=$(notify-send -a ai-sysdoc -u critical -A diag="Ajanla incele" \
    --activation-token-fd 3 "$@" 3>"$tokf" 2>/dev/null || true)
  tok=$(head -c 512 "$tokf" 2>/dev/null | tr -d '\n'); rm -f "$tokf"
  printf '%s\n%s\n' "$act" "$tok"
}

# Ajanı izleyici/işleyici servisinin dışında, ayrı bir birimde başlatır (servis yeniden başlasa da kapanmaz).
launch_detached() {
  local name=$1 tok=$2; shift 2
  local env=()
  # Qt/GTK Wayland: XDG_ACTIVATION_TOKEN; X11: DESKTOP_STARTUP_ID
  [[ -n $tok ]] && env=(--setenv=XDG_ACTIVATION_TOKEN="$tok" --setenv=DESKTOP_STARTUP_ID="$tok")
  systemd-run --user --quiet --collect --unit="$name-$(date +%s)-$RANDOM" "${env[@]}" "$@" \
    || logger -t ai-sysdoc "ajan başlatılamadı: systemd-run hata verdi ($*)"
}

notify_crash() {
  local pid=$1 name=$2 r act tok
  r=$(ask_action "Process crashed: $name" "PID $pid core dump bıraktı."); act=${r%%$'\n'*}; tok=${r#*$'\n'}; tok=${tok%$'\n'}
  [[ $act == diag ]] && launch_detached ai-sysdoc-crash "$tok" "${INVOKE:-$SELF}" crash "$pid"
}

watch_coredumps() {
  # Aynı alanda iki eşleşme journalctl'de VEYA olarak birleşir
  journalctl -f -n0 -o cat SYSLOG_IDENTIFIER=systemd-coredump SYSLOG_IDENTIFIER=ai-sysdoc-unit | while read -r line; do
    # Sistem servisi başarısız oldu (root işleyici günlüğe yazdı)
    if [[ $line =~ ^AI_SYSDOC_UNIT_FAILED\ system\ (.+)$ ]]; then
      local u=${BASH_REMATCH[1]}
      unit_ignored "$u" || { unit_cooldown_ok "system:$u" && notify_unit "$u" system & }
      continue
    fi
    # Her çökme için yalnızca "dumped core" satırına tepki ver (çift bildirimi önler).
    [[ $line =~ ^Process\ ([0-9]+)\ \((.+)\)\ of\ user\ [0-9]+\ dumped\ core ]] || continue
    local pid=${BASH_REMATCH[1]} name=${BASH_REMATCH[2]}
    [[ -f $MUTE_FILE ]] && grep -qxF "$name" "$MUTE_FILE" && continue
    is_manual_signal "$(coredumpctl info "$pid" --no-pager 2>/dev/null | head -n 20)" \
      && name+=" (elle gönderilmiş sinyal)"
    notify_crash "$pid" "$name" &
  done
}

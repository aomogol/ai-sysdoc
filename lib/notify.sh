# Bildirim ve izleme
MUTE_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/ai-sysdoc/mute"

notify_crash() {
  local pid=$1 name=$2 act
  act=$(notify-send -a ai-sysdoc -u critical -A diag="Ajanla incele" \
        "Process crashed: $name" "PID $pid core dump bıraktı." 2>/dev/null || true)
  # Ajanı servisin cgroup'u dışında başlat: servis yeniden başlasa da pencere kapanmaz.
  if [[ $act == diag ]]; then
    if command -v systemd-run >/dev/null; then
      systemd-run --user --quiet --collect --unit="ai-sysdoc-crash-$pid-$RANDOM" "$SELF" crash "$pid"
    else
      setsid "$SELF" crash "$pid" &
    fi
  fi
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

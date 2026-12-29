# Bildirim ve izleme
MUTE_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/ai-sysdoc/mute"

notify_crash() {
  local pid=$1 name=$2 act
  act=$(notify-send -a ai-sysdoc -u critical -A diag="Ajanla incele" \
        "Process crashed: $name" "PID $pid core dump bıraktı." 2>/dev/null || true)
  [[ $act == diag ]] && "$SELF" crash "$pid" &
}

watch_coredumps() {
  journalctl -f -n0 -o cat SYSLOG_IDENTIFIER=systemd-coredump | while read -r line; do
    [[ $line =~ Process\ ([0-9]+)\ \(([^\)]+)\) ]] || continue
    local pid=${BASH_REMATCH[1]} name=${BASH_REMATCH[2]}
    [[ -f $MUTE_FILE ]] && grep -qxF "$name" "$MUTE_FILE" && continue
    notify_crash "$pid" "$name"
  done
}

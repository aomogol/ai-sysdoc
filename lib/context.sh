# Bağlam toplama ve maskeleme
collect_crash() {
  local pid=$1
  echo "## Crash context (PID $pid)"
  echo "### System"; uname -a; [[ -f /etc/os-release ]] && grep PRETTY_NAME /etc/os-release
  echo "### coredumpctl info"; coredumpctl info "$pid" --no-pager 2>&1 | head -n 200
  if command -v gdb >/dev/null; then
    echo "### Backtrace"
    coredumpctl debug "$pid" --debugger-arguments="-batch -ex 'thread apply all bt'" 2>&1 | tail -n 150
  fi
  local exe; exe=$(coredumpctl info "$pid" --no-pager 2>/dev/null | awk '/Executable:/{print $2; exit}')
  if [[ -n $exe ]]; then
    echo "### Package"
    if command -v pacman >/dev/null; then pacman -Qo "$exe" 2>&1
    elif command -v dpkg >/dev/null; then dpkg -S "$exe" 2>&1
    elif command -v rpm >/dev/null; then rpm -qf "$exe" 2>&1; fi
  fi
  echo "### Recent updates"
  if [[ -f /var/log/pacman.log ]]; then grep -E 'upgraded|installed' /var/log/pacman.log | tail -n 30
  elif [[ -f /var/log/dpkg.log ]]; then grep -E ' (upgrade|install) ' /var/log/dpkg.log | tail -n 30; fi
}

collect_unit() {
  local unit=$1
  echo "## Failed unit: $unit"
  systemctl status "$unit" --no-pager 2>&1 | head -n 50 || true
  systemctl --user status "$unit" --no-pager 2>&1 | head -n 50 || true
  echo "### Journal"; journalctl -u "$unit" -n 150 --no-pager 2>&1 || true
}

redact() {
  sed -E \
    -e "s#$HOME#~#g" \
    -e 's/([Tt]oken|[Pp]assword|[Ss]ecret|[Aa]pi[_-]?[Kk]ey)[=: ]+[^ ]+/\1=<REDACTED>/g' \
    -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/<EMAIL>/g'
}

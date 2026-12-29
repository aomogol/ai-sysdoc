# Bağlam toplama ve maskeleme

# SEGV/BUS/ILL/FPE + SI_USER: elle (kill) gönderilmiş sinyal. ABRT hariç: abort() ve watchdog da kill kullanır.
is_manual_signal() {
  grep -qE 'Signal: .*\((SEGV|BUS|ILL|FPE)\).*si_code: SI_USER' <<<"$1"
}
collect_crash() {
  local pid=$1
  echo "## Crash context (PID $pid)"
  echo "### System"; uname -a; [[ -f /etc/os-release ]] && grep PRETTY_NAME /etc/os-release
  local info; info=$(coredumpctl info "$pid" --no-pager 2>&1 | head -n 200)
  if is_manual_signal "$info"; then
    echo "### Not"
    echo "Sinyal SI_USER koduyla kill() üzerinden gönderilmiş; büyük olasılıkla gerçek bellek hatası değil. Gönderen süreci araştır."
  fi
  echo "### coredumpctl info"; printf '%s\n' "$info"
  if command -v gdb >/dev/null; then
    echo "### Backtrace"
    # coredumpctl debug önce info başlığını tekrar basar; gdb çıktısından öncesini at
    coredumpctl debug "$pid" --debugger-arguments="-batch -ex 'set debuginfod enabled off' -ex 'thread apply all bt'" 2>&1 \
      | awk '/^(Core was generated|Program terminated|\[New LWP|Thread [0-9]+ |#[0-9]+ )/{f=1} f' | head -n 150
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

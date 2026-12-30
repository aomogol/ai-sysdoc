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

# Ajana gitmeden önce kişisel ve ağ bilgilerini maskeler.
# Teşhisi bozmamak için:
#  - Aynı değer hep aynı etiketi alır (<IP-1>, <IP-1> ...), ajan ilişkiyi yine kurabilir.
#  - Adresin biçimi korunur: "203.0.113.7:" -> "<IP-1>:"; port, sondaki ":" gibi ipuçları kalır.
#  - Adres türü korunur: loopback/0.0.0.0 maskelenmez, özel ağlar <LAN-IP-n>, diğerleri <IP-n>.
#  - Sürüm numaraları (1.4.44, 9.2.1611) ve bellek adresleri (0x7f..) IP sayılmaz.
#  - Boot ID maskelenmez: her açılışta değişir, coredump dosya yolunda geçer.
# REDACT_NET=0 ile ağ maskelemesi kapatılabilir.
redact() {
  local host; host=$(hostname 2>/dev/null || cat /etc/hostname 2>/dev/null)
  local mid; mid=$(cat /etc/machine-id 2>/dev/null)
  RD_HOME=$HOME RD_HOST=$host RD_MID=$mid RD_NET=${REDACT_NET:-1} perl -CSD -pe '
    BEGIN { our (%ip, $n4, $n6, %mac, $nm) }
    my $h = $ENV{RD_HOME};
    s/\Q$h\E/~/g if length $h;
    s/\b(Bearer|Basic)\s+[A-Za-z0-9._~+\/=-]{8,}/$1 <REDACTED>/g;
    # yalnızca anahtar=değer / anahtar: değer; "secret exchange" gibi düz metin bozulmaz
    s/\b([Tt]oken|[Pp]assword|[Pp]asswd|[Ss]ecret|[Aa]pi[_-]?[Kk]ey|[Aa]uthorization)(=|:\s*)(?!\s|(?:Bearer|Basic)\s)\S+/$1=<REDACTED>/g;
    # e-posta; systemd birimleri (user@1000.service) hariç
    s/\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.(?!(?:service|scope|slice|socket|target|mount|timer|path|device)\b)[A-Za-z]{2,}\b/<EMAIL>/g;
    my $mid = $ENV{RD_MID};
    s/\Q$mid\E/<MACHINE-ID>/gi if length $mid == 32;
    my $host = $ENV{RD_HOST};
    # kısa/genel adlar (ör. "arch", "pc") yollarda ve paket adlarında geçebilir, yanlış eşleşmesin
    s/(?<![\w.\/-])\Q$host\E(?![\w\/-])/<HOST>/g if length $host >= 4 && $host !~ /^(localhost|archlinux|debian|ubuntu|fedora)$/;
    if ($ENV{RD_NET}) {
      # Paket günlüğü satırları ([ALPM], dpkg) ve "-> 1.2.3.4", "(1.2.3.4", "v1.2.3.4", "version 1.2.3.4"
      # gibi sürüm bağlamları IP sayılmaz.
      my $pkgline = /\[ALPM\]|\s(?:upgrade|install|remove|status)\s.*:\w+\s/;
      s{(?<![\w.:])((?:\d{1,3}\.){3}\d{1,3})(?![\w.]|\.\d)}{
        my $a = $1; my @o = split /\./, $a;
        my $pre = substr($_, 0, $-[1]);
        if ($pkgline || $pre =~ /(?:->\s*|\(|\bv|[Vv]ersion[:=\s]\s*|-)$/) { $a }
        elsif (grep { $_ > 255 } @o) { $a }                       # IP değil
        elsif ($a =~ /^(127\.|0\.0\.0\.0$|255\.255\.255\.255$)/) { $a }
        else {
          my $lan = $a =~ /^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.|100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.)/;
          $ip{$a} //= ($lan ? "<LAN-IP-" : "<IP-") . (++$n4) . ">"; $ip{$a}
        }
      }ge;
      # IPv6: geniş eşleşme, sonra doğrulama. "::1" korunur; saat (19:08:59) ve C++ (std::x) elenir.
      s{(?<![\w:.])([0-9A-Fa-f]{0,4}(?::[0-9A-Fa-f]{0,4}){2,7})(?![\w:])}{
        my $a = $1; my @g = split /:/, $a, -1; my $dc = () = $a =~ /::/g;
        my $valid = $dc <= 1 && !grep({ length > 4 } @g) && ($dc == 1 || @g == 8) && $a !~ /:::/;
        (!$valid || $a eq "::1" || $a eq "::" || $a =~ /^\d{1,2}:\d{2}(:\d{2})?$/ || $a !~ /[0-9A-Fa-f]{2,}/) ? $a
          : ($ip{lc $a} //= "<IP6-" . (++$n6) . ">")
      }ge;
      s{\b((?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2})\b}{ $mac{lc $1} //= "<MAC-" . (++$nm) . ">" }ge;
    }'
}

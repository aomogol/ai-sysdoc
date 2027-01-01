#!/usr/bin/env bash
# Olay geçmişi: aynı program ya da servis yeniden sorun çıkarınca önceki
# teşhisler ajana bağlam olarak verilir. Ajandan bağımsızdır; ajanın kendi
# hafızasına güvenilmez.
#
# Biçim (sekmeyle ayrılmış, bir satır bir olay):
#   tarih  tür(crash|unit)  anahtar(program yolu|birim)  ayrıntı(sinyal|sonuç)  özet
# Özet ajan kapanınca kullanıcıya sorulur; boş geçilebilir. HISTORY=0 kapatır.

HISTORY_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/ai-sysdoc/history.tsv"
HISTORY_MAX=${HISTORY_MAX:-300}
HISTORY_PROMPT_N=${HISTORY_PROMPT_N:-3}

history_enabled() { [[ ${HISTORY:-1} != 0 ]]; }

# HIST_KEY/HIST_DETAIL ana betikte ve run_agent'ta okunur
# shellcheck disable=SC2034
# Çökme anahtarı: program yolu ve sinyal (systemd-coredump günlüğünden)
crash_key() { # $1 = pid
  local e; e=$(journalctl -q SYSLOG_IDENTIFIER=systemd-coredump COREDUMP_PID="$1" -o export -n1 2>/dev/null | tr -d '\000')
  HIST_KEY=$(sed -n 's/^COREDUMP_EXE=//p' <<<"$e" | head -1)
  HIST_DETAIL=$(sed -n 's/^COREDUMP_SIGNAL_NAME=//p' <<<"$e" | head -1)
  [[ -n $HIST_KEY ]] || HIST_KEY="pid:$1"
}

# Tek satır, sekmesiz, maskelenmiş alan
_hist_field() { tr '\t\n\r' '   ' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | cut -c1-400 | redact; }

history_add() { # $1 tür, $2 anahtar, $3 ayrıntı; özet stdin'den
  history_enabled || return 0
  local s; s=$(head -n1 | _hist_field); s=${s#ÖZET:}; s=${s# }
  mkdir -p "${HISTORY_FILE%/*}" && (umask 077; touch "$HISTORY_FILE")
  printf '%s\t%s\t%s\t%s\t%s\n' "$(date '+%F %R')" "$1" "$(printf '%s' "$2" | _hist_field)" \
    "$(printf '%s' "$3" | _hist_field)" "$s" >>"$HISTORY_FILE"
  # Dosya sınırsız büyümesin
  if (( $(wc -l <"$HISTORY_FILE") > HISTORY_MAX )); then
    local t; t=$(mktemp "$HISTORY_FILE.XXXX") && tail -n "$HISTORY_MAX" "$HISTORY_FILE" >"$t" && mv -f "$t" "$HISTORY_FILE"
  fi
}

# Aynı anahtar için son olaylar (prompt'a eklenir)
history_context() { # $1 anahtar
  history_enabled && [[ -s $HISTORY_FILE ]] || return 0
  local k; k=$(printf '%s' "$1" | _hist_field)
  local rows; rows=$(awk -F'\t' -v k="$k" '$3==k' "$HISTORY_FILE" | tail -n "$HISTORY_PROMPT_N")
  [[ -n $rows ]] || return 0
  echo "### Önceki olaylar (aynı program/servis, ai-sysdoc geçmişi)"
  awk -F'\t' '{ printf "- %s %s %s: %s\n", $1, $2, $4, ($5 == "" ? "(özet yok)" : $5) }' <<<"$rows"
  echo "Önceki teşhisleri dikkate al; aynı neden tekrar ediyorsa bunu belirt."
}

# ai-sysdoc history [--clear]
show_history() {
  if [[ ${1:-} == --clear ]]; then rm -f -- "$HISTORY_FILE"; echo "Geçmiş silindi: $HISTORY_FILE"; return; fi
  [[ -s $HISTORY_FILE ]] || { echo "Geçmiş boş ($HISTORY_FILE)"; return; }
  awk -F'\t' '{ printf "%s  %-5s %-40s %-8s %s\n", $1, $2, $3, $4, $5 }' "$HISTORY_FILE" | tail -n 50
}

# Ajan kapandıktan sonra terminalde çalışan özet sorusu (metin olarak üretilir).
# $1 tür, $2 anahtar, $3 ayrıntı; ai-sysdoc çözülmemiş yolla çağrılır.
history_ask_snippet() {
  history_enabled || return 0
  printf '; echo; read -r -p %q hs </dev/tty 2>/dev/null; printf "%%s\\n" "$hs" | %q history add %q %q %q' \
    "Teşhis özeti (ajanın ÖZET satırını yapıştırın, Enter = atla): " \
    "${INVOKE:-ai-sysdoc}" "$1" "$2" "$3"
}

# ai-sysdoc doctor: kurulumu ve salt okunur modun dayandığı ajan bayraklarını kontrol eder.

# Bu sürümlerle elle test edildi (gerçek yazma denemesi engellendi). Daha yeni sürümde bayraklar
# yerindeyse yalnızca bilgi verilir; bayrak eksikse salt okunur mod güvenli sayılmaz.
TESTED_CLAUDE="2.1.358"
TESTED_CODEX="0.179.0"

_c() { [[ -t 1 ]] && printf '\e[%sm%s\e[0m' "$1" "$2" || printf '%s' "$2"; }
_ok()   { printf '  %s %s\n' "$(_c 32 OK)"   "$*"; }
_warn() { printf '  %s %s\n' "$(_c 33 UYARI)" "$*"; DOC_WARN=$((DOC_WARN+1)); }
_fail() { printf '  %s %s\n' "$(_c 31 HATA)" "$*"; DOC_FAIL=$((DOC_FAIL+1)); }

# sürüm karşılaştırma: $1 < $2 ise 0
ver_lt() { [[ $1 != "$2" && $(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1) == "$1" ]]; }

# Ajan, izleme servisinden başlatıldığı için systemd kullanıcı yöneticisinin PATH'i esas alınır.
service_path() { systemctl --user show-environment 2>/dev/null | sed -n 's/^PATH=//p'; }
agent_bin() { local sp; sp=$(service_path); PATH=${sp:-$PATH} command -v "$1"; }

agent_version() {
  case "$1" in
    claude) "$(agent_bin claude)" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 ;;
    codex)  "$(agent_bin codex)" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 ;;
    opencode) opencode --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 ;;
    ollama) ollama --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 ;;
  esac
}

# Salt okunur mod için gereken bayraklar. Çıktı: eksik bayrakların listesi (boşsa hepsi var).
agent_missing_flags() {
  local h
  case "$1" in
    claude)
      h=$("$(agent_bin claude)" --help 2>&1) || true
      grep -q -- '--permission-mode' <<<"$h" || echo "--permission-mode"
      grep -q '"manual"' <<<"$h" || echo "--permission-mode manual"
      grep -q -- '--allowedTools' <<<"$h" || echo "--allowedTools"
      grep -q -- '--settings' <<<"$h" || echo "--settings"
      if [[ ${MODE:-} == readonly ]]; then
        command -v bwrap >/dev/null || echo "bwrap (bubblewrap paketi, Claude sandbox)"
        command -v socat >/dev/null || echo "socat (Claude sandbox)"
      fi
      grep -q -- '--disallowedTools' <<<"$h" || echo "--disallowedTools"
      grep -q -- '--add-dir' <<<"$h" || echo "--add-dir" ;;
    codex)
      h=$("$(agent_bin codex)" --help 2>&1) || true
      command -v bwrap >/dev/null || echo "bwrap (bubblewrap paketi)"
      grep -q -- '--no-daemon' <<<"$h" || echo "--no-daemon"
      grep -q -- '--sandbox' <<<"$h" || echo "--sandbox"
      grep -q 'workspace-write' <<<"$h" || echo "--sandbox workspace-write"
      grep -q -- '--ask-for-approval' <<<"$h" || echo "--ask-for-approval"
      grep -q 'on-request' <<<"$h" || echo "--ask-for-approval on-request"
      grep -qE -- '-C, --cd' <<<"$h" || echo "-C/--cd" ;;
  esac
}

# run_agent tarafından kullanılır: bayraklar eksikse salt okunur modda ajan başlatılmaz.
# Sonuç ajan+sürüm başına önbelleğe alınır, her çökmede --help çalıştırılmaz.
readonly_flags_ok() {
  # Profil: bwrap gerekiyorsa her seferinde bakılır
  if declare -F profile_file >/dev/null && [[ -n $(profile_file "$AGENT") ]]; then
    load_profile "$AGENT" || return 1
    [[ $PF_READONLY == bwrap ]] && ! command -v bwrap >/dev/null && return 1
    return 0
  fi
  [[ $AGENT == claude || $AGENT == codex ]] || return 0
  # bwrap sonradan kaldırılabilir: önbellekten önce her seferinde bakılır
  [[ $AGENT == codex ]] && ! command -v bwrap >/dev/null && return 1
  # Claude salt okunur sandbox'ı bwrap ve socat ister (yoksa failIfUnavailable başlatmaz)
  [[ $AGENT == claude && $MODE == readonly ]] && { command -v bwrap >/dev/null && command -v socat >/dev/null || return 1; }
  local v; v=$(agent_version "$AGENT"); [[ -n $v ]] || return 1
  local c="${XDG_CACHE_HOME:-$HOME/.cache}/ai-sysdoc/flags3-$AGENT-$v.ok"
  [[ -f $c ]] && return 0
  [[ -z $(agent_missing_flags "$AGENT") ]] || return 1
  mkdir -p "${c%/*}" && : >"$c"
  # eski biçim ve eski sürüm önbellekleri birikmesin
  find "${c%/*}" -maxdepth 1 -name "flags*-$AGENT-*.ok" ! -name "${c##*/}" -delete 2>/dev/null || true
}

doctor_agent() {
  local a=$1 tested=$2 v path missing
  path=$(agent_bin "$a") || { [[ $AGENT == "$a" ]] && _fail "$a kurulu değil (yapılandırmada AGENT=$a)" || echo "  - $a kurulu değil"; return; }
  v=$(agent_version "$a")
  if [[ -z $v ]]; then _fail "$a sürümü okunamadı ($path)"; return; fi
  local note=""; [[ $AGENT == "$a" ]] && note=" [varsayılan ajan]"
  if [[ $v == "$tested" ]]; then _ok "$a $v (test edilen sürüm)$note — $path"
  elif ver_lt "$v" "$tested"; then _warn "$a $v, test edilen $tested sürümünden eski; güncelleyin$note — $path"
  else _ok "$a $v (test edilen: $tested, daha yeni)$note — $path"; fi
  local shellpath; shellpath=$(command -v "$a" 2>/dev/null)
  [[ -n $shellpath && $shellpath != "$path" ]] && echo "  - not: bu kabukta $a = $shellpath; servis $path kullanır"
  missing=$(agent_missing_flags "$a")
  if [[ -z $missing ]]; then _ok "$a salt okunur bayrakları mevcut"
  else _fail "$a salt okunur bayrakları eksik: $(tr '\n' ' ' <<<"$missing")— MODE=readonly bu ajanla çalışmaz"; fi
}

run_doctor() {
  # Kontroller bilerek başarısız olabilir; ana betiğin set -e/pipefail kuralı burada geçerli değil
  set +e +o pipefail
  DOC_WARN=0; DOC_FAIL=0
  echo "ai-sysdoc $VERSION doctor"
  echo; echo "Yapılandırma"
  echo "  AGENT=$AGENT MODE=$MODE TERMINAL=$TERMINAL REDACT_NET=${REDACT_NET:-1}"
  [[ -f $CONFIG ]] && _ok "$CONFIG" || _warn "$CONFIG yok, varsayılanlar kullanılıyor"
  case "$MODE" in readonly|assist) ;; *) _fail "MODE=$MODE geçersiz (readonly|assist)";; esac
  if [[ -n $(profile_file "$AGENT" 2>/dev/null) ]]; then
    load_profile "$AGENT"; local pe; pe=$(profile_errors "$AGENT")
    [[ -z $pe ]] && _ok "AGENT=$AGENT profili: $(profile_file "$AGENT")" || while read -r l; do _fail "profil $AGENT: $l"; done <<<"$pe"
    [[ $MODE == readonly && $PF_READONLY == none ]] && _fail "profil $AGENT READONLY=none: MODE=readonly ile açılmaz"
  else
    case "$AGENT" in claude|codex|opencode|ollama) ;; *) _fail "AGENT=$AGENT geçersiz: yerleşik değil ve $PROFILE_DIR/$AGENT.conf yok";; esac
  fi

  echo; echo "Bağımlılıklar"
  local d
  for d in bash coredumpctl journalctl notify-send perl flock; do
    command -v "$d" >/dev/null && _ok "$d" || _fail "$d bulunamadı"
  done
  command -v gdb >/dev/null && _ok "gdb (backtrace)" || _warn "gdb yok: backtrace toplanamaz"
  if coredumpctl list --no-pager -q >/dev/null 2>&1 || [[ $? -eq 1 ]]; then _ok "systemd-coredump erişilebilir"
  else _warn "coredumpctl listesi okunamadı"; fi
  local storage; storage=$(systemd-analyze cat-config systemd/coredump.conf 2>/dev/null | grep -E '^\s*Storage=' | tail -1)
  [[ $storage == *none* ]] && _fail "coredump.conf: $storage — core dump kaydedilmiyor" || _ok "core dump depolama: ${storage:-varsayılan (external)}"

  echo; echo "Ajanlar"
  doctor_agent claude "$TESTED_CLAUDE"
  doctor_agent codex "$TESTED_CODEX"
  for d in opencode ollama; do
    if command -v "$d" >/dev/null; then
      _ok "$d $(agent_version "$d")"; [[ $d == opencode ]] && _warn "opencode izin yapılandırması gerçek kurulumla doğrulanmadı"
    else [[ $AGENT == "$d" ]] && _fail "$d kurulu değil (AGENT=$d)" || echo "  - $d kurulu değil"; fi
  done

  echo; echo "Masaüstü"
  local term; term=$(detect_terminal)
  [[ -n $term ]] && _ok "terminal: $term" || _fail "terminal bulunamadı"
  [[ -n ${DBUS_SESSION_BUS_ADDRESS:-} ]] && _ok "D-Bus oturumu" || _warn "D-Bus oturumu yok: bildirim gösterilemeyebilir"

  echo; echo "Servis ve dosyalar"
  if systemctl --user is-active -q ai-sysdoc-watch.service 2>/dev/null; then _ok "ai-sysdoc-watch.service çalışıyor"
  elif systemctl --user is-enabled -q ai-sysdoc-watch.service 2>/dev/null; then _warn "ai-sysdoc-watch.service etkin ama çalışmıyor"
  else _warn "ai-sysdoc-watch.service etkin değil: systemctl --user enable --now ai-sysdoc-watch.service"; fi
  local s; for s in ~/.claude/skills ~/.codex/skills ~/.agents/skills; do
    [[ -e $s/sysdoc-diagnose/SKILL.md ]] && _ok "skill: $s/sysdoc-diagnose" || _warn "skill bağlantısı yok: $s/sysdoc-diagnose"
  done
  [[ -L ${WORK_DIR%/work} ]] && _fail "${WORK_DIR%/work} sembolik link (eski StateDirectory hatası)" || _ok "çalışma klasörü: $WORK_DIR"
  local of; of=$(onfailure_status 2>/dev/null)
  [[ $of == *"user:   etkin"* ]] && _ok "OnFailure (kullanıcı servisleri) etkin" || echo "  - OnFailure kapalı: ai-sysdoc onfailure enable"
  [[ $of == *"system: etkin"* ]] && _ok "OnFailure (sistem servisleri) etkin"
  local cores; cores=$(find "$WORK_DIR/scratch" -type f -name 'core*' 2>/dev/null | wc -l)
  [[ $cores -eq 0 ]] && _ok "scratch içinde çökme dosyası kopyası yok" || _warn "scratch içinde $cores çökme dosyası kopyası var"
  local leak; leak=$(find /tmp -maxdepth 1 -name 'ai-sysdoc.*.md' 2>/dev/null | wc -l)
  [[ $leak -eq 0 ]] && _ok "/tmp içinde prompt dosyası yok" || _warn "/tmp içinde $leak prompt dosyası kalmış"

  echo; echo "Maskeleme"
  local r; r=$(printf 'ip 203.0.113.7: (1.4.44.1 Unit: user@1000.service\n' | redact)
  [[ $r == "ip <IP-1>: (1.4.44.1 Unit: user@1000.service" ]] && _ok "redact öz testi" || _fail "redact öz testi: $r"

  echo
  if ((DOC_FAIL)); then echo "Sonuç: $DOC_FAIL hata, $DOC_WARN uyarı"; return 1
  else echo "Sonuç: hata yok, $DOC_WARN uyarı"; fi
}

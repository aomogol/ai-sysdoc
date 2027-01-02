#!/usr/bin/env bash
# Ajan profilleri: listede olmayan bir aracı ai-sysdoc'a tanıtmak için.
#
#   ~/.config/ai-sysdoc/agents/<ad>.conf   (AGENT=<ad> ile seçilir)
#
# Aynı adla yerleşik bir ajan varsa (claude, codex, opencode, ollama) profil
# onu geçersiz kılar. Dosya çalıştırılmaz, yalnızca ANAHTAR=değer satırları okunur.
#
#   CMD=aider --no-auto-commits --message-file {prompt_file}
#   ASSIST_CMD=...            # MODE=assist için ayrı komut (yoksa CMD)
#   READONLY=bwrap            # bwrap | none
#   WORKDIR=scratch           # scratch | work
#   RW_PATHS=~/.aider:~/.cache/aider   # bwrap içinde yazılabilir kalacak yollar
#   MASK_INTERPRETERS=no      # yes: git/python/node… bwrap içinde örtülür
#
# Yer tutucular: {prompt} prompt metni, {prompt_file} prompt dosyası,
# {scratch} olay klasörü.

PROFILE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/ai-sysdoc/agents"
BUILTIN_AGENTS=(claude codex opencode ollama)

# Profil dosyası yolu; yoksa boş.
profile_file() {
  [[ $1 =~ ^[A-Za-z0-9_-]+$ ]] || return 1
  local f="$PROFILE_DIR/$1.conf"
  [[ -f $f ]] && echo "$f"
}

# Profili PF_* değişkenlerine okur. Kod çalıştırmaz.
load_profile() {
  local f; f=$(profile_file "$1") || return 1
  PF_CMD='' PF_ASSIST_CMD='' PF_READONLY=bwrap PF_WORKDIR=scratch PF_RW_PATHS='' PF_MASK=no
  local k v
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line%$'\r'}
    [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
    [[ $line =~ ^[[:space:]]*([A-Z_]+)=(.*)$ ]] || continue
    k=${BASH_REMATCH[1]} v=${BASH_REMATCH[2]}
    # çevreleyen tek/çift tırnak
    [[ $v =~ ^\"(.*)\"$ || $v =~ ^\'(.*)\'$ ]] && v=${BASH_REMATCH[1]}
    case $k in
      CMD) PF_CMD=$v ;; ASSIST_CMD) PF_ASSIST_CMD=$v ;;
      READONLY) PF_READONLY=$v ;; WORKDIR) PF_WORKDIR=$v ;;
      RW_PATHS) PF_RW_PATHS=$v ;; MASK_INTERPRETERS) PF_MASK=$v ;;
    esac
  done <"$f"
  [[ -n $PF_CMD ]]
}

# Profil doğrulama. Çıktı: hata satırları (boşsa geçerli).
profile_errors() {
  load_profile "$1" || { echo "CMD tanımlı değil"; return; }
  case $PF_READONLY in bwrap|none) ;; *) echo "READONLY=$PF_READONLY geçersiz (bwrap|none)";; esac
  case $PF_WORKDIR in scratch|work) ;; *) echo "WORKDIR=$PF_WORKDIR geçersiz (scratch|work)";; esac
  case $PF_MASK in yes|no) ;; *) echo "MASK_INTERPRETERS=$PF_MASK geçersiz (yes|no)";; esac
  local b; b=$(profile_bin)
  command -v -- "$b" >/dev/null 2>&1 || echo "komut bulunamadı: $b"
  [[ $PF_READONLY == bwrap ]] && ! command -v bwrap >/dev/null && echo "bwrap yok (bubblewrap paketi)"
  return 0
}

# CMD'nin ilk kelimesi (ortam atamaları atlanır).
profile_bin() {
  local w; for w in $PF_CMD; do [[ $w == *=* ]] && continue; echo "$w"; return; done
}

# Yer tutucuları kabuk değişkenlerine çevirir ($p, $scratch alt kabukta tanımlı).
profile_expand() {
  local c=$1
  c=${c//\{prompt_file\}/\"\$scratch/prompt.md\"}
  c=${c//\{prompt\}/\"\$p\"}
  c=${c//\{scratch\}/\"\$scratch\"}
  printf '%s' "$c"
}

# Profil ajanının komutu. Salt okunur garanti veremeyen profil readonly modda açılmaz.
profile_command() {
  load_profile "$AGENT" || return 1
  local ro=0 cmd; [[ $MODE == readonly ]] && ro=1
  if ((ro)) && [[ $PF_READONLY == none ]]; then return 2; fi
  cmd=$PF_CMD; ((ro)) || cmd=${PF_ASSIST_CMD:-$PF_CMD}
  [[ $cmd == *'{prompt_file}'* ]] && printf '%s' 'printf "%s\n" "$p" >"$scratch/prompt.md" && '
  [[ $PF_WORKDIR == scratch ]] && printf '%s' 'cd "$scratch" && '
  if ((ro)); then
    local rw=() d
    IFS=: read -ra rw <<<"$PF_RW_PATHS"
    for d in "${!rw[@]}"; do rw[d]=${rw[d]/#\~/$HOME}; done
    bwrap_ro_prefix "$PF_MASK" "${rw[@]}"
  fi
  profile_expand "$cmd"
}

# ai-sysdoc agents: tanımlı ajanlar ve salt okunur desteği
list_agents() {
  local a f b mark
  printf '%-10s %-9s %-12s %s\n' AJAN KAYNAK READONLY DURUM
  for a in "${BUILTIN_AGENTS[@]}"; do
    [[ -n $(profile_file "$a") ]] && continue
    case $a in claude|codex) mark=native ;; opencode) mark=yapılandırma ;; ollama) mark="araç yok" ;; esac
    command -v "$a" >/dev/null && b=kurulu || b="kurulu değil"
    printf '%-10s %-9s %-12s %s\n' "$a" yerleşik "$mark" "$b"
  done
  shopt -s nullglob
  for f in "$PROFILE_DIR"/*.conf; do
    a=${f##*/}; a=${a%.conf}
    load_profile "$a" >/dev/null 2>&1
    local e; e=$(profile_errors "$a" | paste -sd ';' -)
    printf '%-10s %-9s %-12s %s\n' "$a" profil "$PF_READONLY" "${e:-hazır}"
  done
  shopt -u nullglob
  echo; echo "Seçili: AGENT=$AGENT  (profil klasörü: $PROFILE_DIR)"
}

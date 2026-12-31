#!/usr/bin/env bash
# Kişisel veri sızıntısı denetimi.
#   tools/check-personal-data.sh            # staged değişiklikler (pre-commit)
#   tools/check-personal-data.sh --all      # izlenen tüm dosyalar (CI)
#
# Genel kalıplar her yerde çalışır. Yerel kalıplar (hostname, machine-id,
# boot-id, $HOME, kullanıcı adı, git e-postası) çalışma anında bu makineden
# okunur; depoya hiçbir kişisel değer yazılmaz.
# Bilinçli istisna için satıra "pii-ok" yaz.
set -euo pipefail

mode=staged
[[ ${1:-} == --all ]] && mode=all

cd "$(git rev-parse --show-toplevel)"

# Genel kalıplar (ERE). Kendi kendini eşlememesi için karakter sınıfıyla yazıldı.
generic=(
  '/home/[a-z_][a-z0-9_-]*/'
  '/mnt/dat[a]/'
  '/[U]sers/[A-Za-z][A-Za-z0-9._-]*/'
  '[A-Za-z0-9._%+-]+@(gmail|googlemail|outlook|hotmail|yahoo|icloud|proton|protonmail|yandex)\.[a-z.]+'
  '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.edu(\.[a-z]{2})?'
  '-----BEGIN [A-Z ]*PRIVATE KEY-----'
  'gh[pousr]_[A-Za-z0-9]{30,}'
  'sk-[A-Za-z0-9_-]{30,}'
)

# Yerel kalıplar (sabit metin).
local_lits=()
add_lit() { local v=$1; [[ ${#v} -ge 4 ]] && local_lits+=("$v"); return 0; }
if [[ -z ${CI:-} ]]; then
  [[ -r /etc/machine-id ]] && add_lit "$(tr -d '\n' </etc/machine-id)"
  [[ -r /proc/sys/kernel/random/boot_id ]] && add_lit "$(tr -d -- '-\n' </proc/sys/kernel/random/boot_id)"
  h=$(hostname 2>/dev/null || cat /etc/hostname 2>/dev/null || true)
  [[ -n $h && $h != localhost ]] && add_lit "$h"
  [[ -n ${HOME:-} && $HOME != / ]] && add_lit "$HOME/"
  u=$(id -un 2>/dev/null || true)
  [[ -n $u && $u != root ]] && add_lit "/$u/"
  for scope in --global --local; do
    e=$(git config "$scope" user.email 2>/dev/null || true)
    [[ -n $e && $e != *noreply* ]] && add_lit "$e"
  done
fi

files=()
if [[ $mode == staged ]]; then
  mapfile -t files < <(git diff --cached --name-only --diff-filter=ACMR)
else
  mapfile -t files < <(git ls-files)
fi
[[ ${#files[@]} -eq 0 ]] && exit 0

content() { # içerik: staged modda index'teki hâli
  if [[ $mode == staged ]]; then git show ":$1"; else cat -- "$1"; fi
}

fail=0
for f in "${files[@]}"; do
  [[ $f == tools/check-personal-data.sh ]] && continue
  data=$(content "$f" 2>/dev/null | LC_ALL=C grep -Iv 'pii-ok' || true)
  [[ -z $data ]] && continue
  for p in "${generic[@]}"; do
    if hits=$(printf '%s\n' "$data" | grep -nE -- "$p"); then
      printf '%s\n' "$hits" | sed "s|^|$f:|" | sed 's/^/  [genel] /'
      fail=1
    fi
  done
  for l in "${local_lits[@]}"; do
    if hits=$(printf '%s\n' "$data" | grep -nF -- "$l"); then
      # Değeri ekrana basma; yalnızca satır numarası.
      printf '%s\n' "$hits" | cut -d: -f1 | sed "s|^|  [yerel] $f:|; s|$|: makineye özgü değer|"
      fail=1
    fi
  done
done

if [[ $fail -ne 0 ]]; then
  echo "Kişisel veri olabilecek içerik bulundu. Temizle ya da satıra 'pii-ok' ekle." >&2
  exit 1
fi
echo "kişisel veri denetimi: temiz (${#files[@]} dosya)"

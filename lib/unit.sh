# Başarısız systemd servislerini yakalama (OnFailure=).
#
# Kullanıcı yöneticisi: ~/.config/systemd/user/service.d/50-ai-sysdoc.conf tüm kullanıcı servislerine
#   OnFailure=ai-sysdoc-unit@%n.service ekler. Servis başarısız olunca ai-sysdoc-unit@<servis> çalışır,
#   bildirim gösterir; "Ajanla incele" ile `ai-sysdoc unit <servis>` açılır.
# Sistem yöneticisi (isteğe bağlı, root): /etc/systemd/system/service.d/50-ai-sysdoc.conf aynı işi yapar;
#   root oturumunda masaüstü olmadığı için işleyici olayı günlüğe yazar (SYSLOG_IDENTIFIER=ai-sysdoc-unit),
#   kullanıcının izleme servisi bunu görüp bildirimi gösterir.

UNIT_DROPIN_NAME="50-ai-sysdoc.conf"
UNIT_COOLDOWN=${UNIT_COOLDOWN:-600}   # aynı servis için en sık bildirim aralığı (sn)

user_dropin_dir()   { echo "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/service.d"; }
user_noloop_dir()   { echo "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/ai-sysdoc-unit@.service.d"; }
SYSTEM_DROPIN_DIR=/etc/systemd/system/service.d
SYSTEM_NOLOOP_DIR=/etc/systemd/system/ai-sysdoc-unit@.service.d

dropin_content() { printf '# ai-sysdoc tarafından oluşturuldu: ai-sysdoc onfailure disable ile kaldırın\n[Unit]\nOnFailure=ai-sysdoc-unit@%%n.service\n'; }
# İşleyicinin kendisi başarısız olursa yeniden işleyici çağrılmasın: boş OnFailure= listeyi sıfırlar
noloop_content() { printf '# ai-sysdoc: işleyicinin kendine OnFailure eklemesini engeller\n[Unit]\nOnFailure=\n'; }

# Mute ve bekleme süresi için sabit ad. D-Bus ile başlatılan birimlerin adındaki bağlantı no ve sayaç atılır:
#   dbus-:1.2-org.kde.KSplash@6.service -> dbus-org.kde.KSplash.service
unit_key() {
  if [[ $1 =~ ^(system:)?dbus-:[0-9.]+-(.+)@[0-9]+\.service$ ]]; then
    echo "${BASH_REMATCH[1]}dbus-${BASH_REMATCH[2]}.service"
  else
    echo "$1"
  fi
}

# Yakalanmayacak servisler: ai-sysdoc'un kendisi ve kullanıcının susturduğu servisler
unit_ignored() {
  local u; u=$(unit_key "$1")
  [[ $u == ai-sysdoc-* ]] && return 0
  [[ -f $MUTE_FILE ]] && grep -qxF "$u" "$MUTE_FILE" && return 0
  return 1
}

# Aynı servis için UNIT_COOLDOWN içinde ikinci bildirimi bastır (yeniden başlama döngüleri)
unit_cooldown_ok() {
  local u d="${XDG_RUNTIME_DIR:-/tmp}/ai-sysdoc/unit-stamps" now f
  u=$(unit_key "$1")
  mkdir -p "$d" 2>/dev/null || return 0
  f="$d/${u//\//_}"; now=$(date +%s)
  if [[ -f $f ]] && (( now - $(cat "$f" 2>/dev/null || echo 0) < UNIT_COOLDOWN )); then return 1; fi
  echo "$now" >"$f"
}

# ai-sysdoc-unit@<servis>.service tarafından çağrılır
unit_failed() {
  local u=$1 scope=${2:-user}
  unit_ignored "$u" && return 0
  if [[ $(id -u) -eq 0 ]]; then
    # Sistem yöneticisi: masaüstü yok, olayı kullanıcının izleyicisine günlük üzerinden ilet
    logger -t ai-sysdoc-unit "AI_SYSDOC_UNIT_FAILED system $u"
    return 0
  fi
  unit_cooldown_ok "$u" || return 0
  notify_unit "$u" "$scope"
}

notify_unit() {
  local u=$1 scope=$2 result
  result=$(unit_systemctl "$scope" show -p Result --value "$u" 2>/dev/null)
  local r act tok
  r=$(ask_action "Servis başarısız: $u" "Kapsam: $scope, sonuç: ${result:-bilinmiyor}")
  act=${r%%$'\n'*}; tok=${r#*$'\n'}; tok=${tok%$'\n'}
  # Arka plana (&) atılmamalı: bu fonksiyon ai-sysdoc-unit@ servisinin ana sürecinde çalışır; ana süreç
  # çıkınca systemd servisin cgroup'undaki her şeyi öldürür. systemd-run hemen döner.
  [[ $act == diag ]] && launch_detached ai-sysdoc-unitdiag "$tok" "${INVOKE:-$SELF}" unit "$u" "--$scope"
  return 0
}

unit_systemctl() { local scope=$1; shift; if [[ $scope == user ]]; then systemctl --user "$@"; else systemctl "$@"; fi; }
unit_journalctl() { local scope=$1; shift; if [[ $scope == user ]]; then journalctl --user "$@"; else journalctl "$@"; fi; }

# Servisin hangi yöneticide olduğunu bul (kullanıcı öncelikli)
unit_scope() {
  local u=$1
  [[ $(systemctl --user show -p LoadState --value "$u" 2>/dev/null) == loaded ]] && { echo user; return; }
  [[ $(systemctl show -p LoadState --value "$u" 2>/dev/null) == loaded ]] && { echo system; return; }
  echo user
}

# Alt kabukta çalışır: başarısız servis için systemctl status 3 döner; ana betiğin set -e kuralı
# toplamayı yarıda kesmesin.
collect_unit() (
  set +e +o pipefail
  local u=$1 scope=${2:-}
  [[ -n $scope ]] || scope=$(unit_scope "$u")
  echo "## Failed unit: $u (scope: $scope)"
  echo "### System"; uname -a; [[ -f /etc/os-release ]] && grep PRETTY_NAME /etc/os-release
  echo "### State"
  unit_systemctl "$scope" show "$u" --no-pager \
    -p Id -p Description -p LoadState -p ActiveState -p SubState -p Result -p ExecMainStatus -p ExecMainCode \
    -p NRestarts -p Restart -p InvocationID -p FragmentPath -p DropInPaths -p ActiveEnterTimestamp \
    -p InactiveEnterTimestamp -p StateChangeTimestamp 2>&1
  echo "### systemctl status"; unit_systemctl "$scope" status "$u" --no-pager -n 0 2>&1 | head -n 30
  echo "### Unit file"; unit_systemctl "$scope" cat "$u" --no-pager 2>&1 | head -n 80
  local inv; inv=$(unit_systemctl "$scope" show -p InvocationID --value "$u" 2>/dev/null)
  echo "### Journal (last invocation)"
  if [[ -n $inv ]]; then unit_journalctl "$scope" _SYSTEMD_INVOCATION_ID="$inv" -n 150 --no-pager -o short-iso 2>&1
  else unit_journalctl "$scope" -u "$u" -n 150 --no-pager -o short-iso 2>&1; fi
  # systemd'nin kendi mesajları ("Failed with result", yeniden başlatma) birim adıyla kaydedilir
  echo "### Journal (unit, last 30)"
  unit_journalctl "$scope" -u "$u" -n 30 --no-pager -o short-iso 2>&1
  local exe; exe=$(unit_systemctl "$scope" show -p ExecStart --value "$u" 2>/dev/null | grep -oE 'path=[^ ;]+' | head -1 | cut -d= -f2)
  if [[ -n $exe && -e $exe ]]; then
    echo "### Package"
    if command -v pacman >/dev/null; then pacman -Qo "$exe" 2>&1
    elif command -v dpkg >/dev/null; then dpkg -S "$exe" 2>&1
    elif command -v rpm >/dev/null; then rpm -qf "$exe" 2>&1; fi
  fi
)

onfailure_status() {
  local f; f="$(user_dropin_dir)/$UNIT_DROPIN_NAME"
  [[ -f $f ]] && echo "user:   etkin ($f)" || echo "user:   kapalı"
  [[ -f $SYSTEM_DROPIN_DIR/$UNIT_DROPIN_NAME ]] && echo "system: etkin ($SYSTEM_DROPIN_DIR/$UNIT_DROPIN_NAME)" || echo "system: kapalı"
}

onfailure_enable_user() {
  local d n; d=$(user_dropin_dir); n=$(user_noloop_dir)
  mkdir -p "$d" "$n"
  dropin_content >"$d/$UNIT_DROPIN_NAME"; noloop_content >"$n/$UNIT_DROPIN_NAME"
  systemctl --user daemon-reload
  echo "Kullanıcı servisleri için OnFailure etkin: $d/$UNIT_DROPIN_NAME"
}
onfailure_disable_user() {
  rm -f "$(user_dropin_dir)/$UNIT_DROPIN_NAME" "$(user_noloop_dir)/$UNIT_DROPIN_NAME"
  rmdir "$(user_dropin_dir)" "$(user_noloop_dir)" 2>/dev/null || true
  systemctl --user daemon-reload; echo "Kullanıcı servisleri için OnFailure kapatıldı"
}

# Sistem kapsamı root ister; komutlar sudo ile çalıştırılır (ai-sysdoc kendiliğinden sudo kullanmaz)
# Sistem kapsamı root ister; komutlar sudo ile çalıştırılır (ai-sysdoc kendiliğinden sudo kullanmaz)
# Root işleyicisi yalnızca root'a ait ve başkasının yazamadığı bir kurulumu çalıştırabilir;
# aksi halde kullanıcı hesabını ele geçiren biri root yetkisi kazanırdı.
system_bin_safe() {
  local f
  for f in /usr/bin/ai-sysdoc /usr/lib/ai-sysdoc/*.sh; do
    [[ -e $f ]] || return 1
    [[ $(stat -c %U "$f") == root ]] || return 1
    [[ $(( 8#$(stat -c %a "$f") & 8#022 )) -eq 0 ]] || return 1
  done
}

onfailure_system_script() {
  local act=$1 bin=/usr/bin/ai-sysdoc
  if [[ $act == enable ]]; then cat <<S
install -d $SYSTEM_DROPIN_DIR $SYSTEM_NOLOOP_DIR
cat > /etc/systemd/system/ai-sysdoc-unit@.service <<'U'
[Unit]
Description=ai-sysdoc: %i failed
CollectMode=inactive-or-failed
[Service]
Type=exec
ExecStart=$bin unit-failed %i
U
printf '%s\n' '# ai-sysdoc: ai-sysdoc onfailure disable --system ile kaldırın' '[Unit]' 'OnFailure=ai-sysdoc-unit@%n.service' > $SYSTEM_DROPIN_DIR/$UNIT_DROPIN_NAME
printf '%s\n' '# ai-sysdoc: işleyicinin kendine OnFailure eklemesini engeller' '[Unit]' 'OnFailure=' > $SYSTEM_NOLOOP_DIR/$UNIT_DROPIN_NAME
systemctl daemon-reload
S
  else cat <<S
rm -f $SYSTEM_DROPIN_DIR/$UNIT_DROPIN_NAME $SYSTEM_NOLOOP_DIR/$UNIT_DROPIN_NAME /etc/systemd/system/ai-sysdoc-unit@.service
rmdir $SYSTEM_DROPIN_DIR $SYSTEM_NOLOOP_DIR 2>/dev/null || true
systemctl daemon-reload
S
  fi
}

run_onfailure() {
  local act=${1:-status} scope=user
  [[ ${2:-} == --system ]] && scope=system
  case "$act:$scope" in
    status:*)       onfailure_status ;;
    enable:user)    onfailure_enable_user ;;
    disable:user)   onfailure_disable_user ;;
    enable:system)
      if ! system_bin_safe; then
        echo "Sistem kapsamı için ai-sysdoc paketle kurulmuş olmalı (/usr/bin/ai-sysdoc, root'a ait)." >&2
        echo "Kullanıcı dizinindeki betiği root olarak çalıştırmak güvenli değil. Arch: yay -S ai-sysdoc-git" >&2
        return 1
      fi ;;&
    enable:system|disable:system)
      echo "Sistem servisleri root yetkisi ister. Aşağıdaki komutlar çalıştırılacak:"; echo
      onfailure_system_script "$act" | sed 's/^/  /'; echo
      if [[ ${3:-} == --yes ]]; then onfailure_system_script "$act" | sudo bash -e
      else echo "Uygulamak için: ai-sysdoc onfailure $act --system --yes"; fi ;;
    *) echo "Kullanım: ai-sysdoc onfailure [status|enable|disable] [--system [--yes]]" >&2; return 1 ;;
  esac
}

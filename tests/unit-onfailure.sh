#!/usr/bin/env bash
# OnFailure yakalamasının saf mantığını test eder: drop-in içeriği, yok sayma, bekleme süresi,
# shellcheck disable=SC2034,SC2329  # rc/out/s eval ile okunuyor; sahte fonksiyonlar dolaylı çağrılıyor
# sistem kapsamı güvenlik kontrolü. systemd'ye dokunmaz, bildirim göstermez.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd); X=$(mktemp -d); trap 'rm -rf "$X"' EXIT; fail=0
ok() { if eval "$2"; then echo "OK   $1"; else echo "FAIL $1"; fail=1; fi; }
export XDG_RUNTIME_DIR=$X/run XDG_CONFIG_HOME=$X/cfg; mkdir -p "$XDG_RUNTIME_DIR" "$XDG_CONFIG_HOME/ai-sysdoc"
MUTE_FILE=$XDG_CONFIG_HOME/ai-sysdoc/mute; SELF=$ROOT/bin/ai-sysdoc
# shellcheck source=lib/unit.sh
source "$ROOT/lib/unit.sh"
notified=""; notify_unit() { notified+="$1|$2;"; }   # bildirim yerine kayıt
# CI konteynerleri root çalışır; root yolu (günlüğe yazma) ayrı test edilir, burada kullanıcı yolu sınanır
id() { if [[ ${1:-} == -u ]]; then echo 1000; else command id "$@"; fi; }

d=$(dropin_content); n=$(noloop_content)
ok "drop-in tüm servislere OnFailure ekliyor" '[[ $d == *"OnFailure=ai-sysdoc-unit@%n.service"* ]]'
ok "işleyici drop-in OnFailure listesini sıfırlıyor" '[[ $n == *$'"'"'\nOnFailure=\n'"'"'* || $n == *"OnFailure=" ]]'
ok "işleyici birimi kaçışsız %i kullanıyor (%I '-' işaretini '/' yapar)" 'grep -q "unit-failed %i$" "$ROOT/systemd/ai-sysdoc-unit@.service"'
ok "işleyici Type=exec (oneshot 90 sn zaman aşımına uğrar)" 'grep -q "^Type=exec$" "$ROOT/systemd/ai-sysdoc-unit@.service"'

unit_failed "ai-sysdoc-watch.service"
ok "ai-sysdoc'un kendi birimleri yok sayılıyor" '[[ -z $notified ]]'
echo "gürültülü.service" >"$MUTE_FILE"; unit_failed "gürültülü.service"
ok "susturulan servis bildirim üretmiyor" '[[ -z $notified ]]'
unit_failed "foo.service"
ok "ilk başarısızlık bildiriliyor" '[[ $notified == "foo.service|user;" ]]'
unit_failed "foo.service"
ok "bekleme süresi içinde ikinci bildirim yok" '[[ $notified == "foo.service|user;" ]]'
unit_failed "bar.service"
ok "başka servis bekleme süresinden etkilenmiyor" '[[ $notified == "foo.service|user;bar.service|user;" ]]'
echo $(( $(date +%s) - 601 )) >"$XDG_RUNTIME_DIR/ai-sysdoc/unit-stamps/foo.service"; unit_failed "foo.service"
ok "bekleme süresi dolunca yeniden bildiriliyor" '[[ $notified == *"bar.service|user;foo.service|user;" ]]'
unit_failed 'app-geoclue\x2ddemo\x2dagent@autostart.service'
ok "kaçışlı ad (\\x2d) ve @ içeren servis adı işleniyor" '[[ $notified == *"geoclue"* ]]'

# D-Bus ile başlatılan birimlerin adında her seferinde artan sayaç var: dbus-:1.2-<ad>@<N>.service
notified=""; unit_failed "dbus-:1.2-org.kde.KSplash@6.service"; unit_failed "dbus-:1.2-org.kde.KSplash@7.service"
ok "D-Bus birimi: sayaç değişse de bekleme süresi geçerli, bildirim gerçek adla" '[[ $notified == "dbus-:1.2-org.kde.KSplash@6.service|user;" ]]'
unit_cooldown_ok "system:dbus-:1.2-org.foo@1.service"
ok "D-Bus birimi: sistem kapsamında da bekleme süresi geçerli" '! unit_cooldown_ok "system:dbus-:1.2-org.foo@2.service"'
echo "dbus-org.kde.KSplash.service" >"$MUTE_FILE"
ok "D-Bus birimi: sayaçsız adla susturuluyor" 'unit_ignored "dbus-:1.2-org.kde.KSplash@8.service"'
ok "başka D-Bus birimi susturulmuyor" '! unit_ignored "dbus-:1.2-org.kde.Other@8.service"'
ok "sıradan @ örnekleri birleştirilmiyor" '[[ $(unit_key "getty@1.service") == "getty@1.service" ]]'

# Root yolu: bildirim yerine günlüğe yazar
logged=""; logger() { logged="$*"; }; id() { if [[ ${1:-} == -u ]]; then echo 0; else command id "$@"; fi; }
notified=""; unit_failed "nginx.service"
ok "root işleyicisi bildirim göstermiyor, günlüğe yazıyor" '[[ -z $notified && $logged == "-t ai-sysdoc-unit AI_SYSDOC_UNIT_FAILED system nginx.service" ]]'

# Sistem kapsamı: kullanıcıya ait betik root olarak çalıştırılmamalı
system_bin_safe() { return 1; }
out=$(run_onfailure enable --system 2>&1); rc=$?
ok "paketsiz kurulumda sistem kapsamı reddediliyor" '[[ $rc -ne 0 && $out == *"paketle kurulmuş olmalı"* ]]'
out=$(run_onfailure enable --system 2>&1 --yes); ok "--yes ile bile reddediliyor" '[[ $out == *"paketle kurulmuş olmalı"* ]]'
s=$(onfailure_system_script enable)
ok "sistem işleyicisi /usr/bin/ai-sysdoc çalıştırıyor" '[[ $s == *"ExecStart=/usr/bin/ai-sysdoc unit-failed %i"* ]]'
ok "sistem betiği kendisi sudo çağırmıyor" '[[ $s != *sudo* ]]'
exit $fail

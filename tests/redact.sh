#!/usr/bin/env bash
# Maskeleme kurallarını test eder: gizlenmesi gerekenler gizleniyor mu, teşhis bilgisi bozuluyor mu?
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd); source "$ROOT/lib/context.sh"; fail=0
HOST=$(hostname 2>/dev/null || cat /etc/hostname 2>/dev/null); MID=$(cat /etc/machine-id 2>/dev/null)
skip() { echo "SKIP $1"; }
t() { local got; got=$(printf '%s\n' "$1" | redact)
  if [[ $got == "$2" ]]; then echo "OK   $3"; else echo "FAIL $3"; echo "     girdi:    $1"; echo "     beklenen: $2"; echo "     çıktı:    $got"; fail=1; fi; }

echo "## Gizlenmesi gerekenler"
t "ssh 203.0.113.7:" "ssh <IP-1>:" "genel IPv4, sondaki ':' korunur (remmina vakası)"
t "a 192.168.1.10 b 10.0.0.5:3389" "a <LAN-IP-1> b <LAN-IP-2>:3389" "özel ağ IP'leri ayrı etiket, port korunur"
t "x 203.0.113.7 y 203.0.113.7" "x <IP-1> y <IP-1>" "aynı IP aynı etiketi alır"
t "peer 2001:db8:85a3::8a2e:370:7334" "peer <IP6-1>" "IPv6"
t "ether 3c:7c:3f:aa:bb:cc" "ether <MAC-1>" "MAC adresi"
if [[ ${#MID} -eq 32 ]]; then t "Machine ID: $MID" "Machine ID: <MACHINE-ID>" "machine-id"; else skip "machine-id (/etc/machine-id yok)"; fi
if [[ ${#HOST} -ge 4 ]]; then
  t "Hostname: $HOST" "Hostname: <HOST>" "makine adı"
  t "Linux $HOST 7.4.0-6-cachyos" "Linux <HOST> 7.4.0-6-cachyos" "uname satırında makine adı"
else skip "makine adı (4 karakterden kısa: $HOST)"; fi
t "mail aomogol@example.com" "mail <EMAIL>" "e-posta"
t "password=hunter2 token: abc" "password=<REDACTED> token=<REDACTED>" "parola ve token"
# shellcheck disable=SC2088  # beklenen çıktı gerçekten "~" karakteri
t "$HOME/.config/x" "~/.config/x" "ev dizini"

echo "## Korunması gerekenler (teşhis bilgisi)"
t "Unit: user@1000.service" "Unit: user@1000.service" "systemd birimi e-posta sanılmıyor"
t "upgraded remmina (1.4.43 -> 1.4.44.1)" "upgraded remmina (1.4.43 -> 1.4.44.1)" "sürüm numaraları"
t "vim (9.2.1571-1.1 -> 9.2.1611-1.1)" "vim (9.2.1571-1.1 -> 9.2.1611-1.1)" "paket sürümleri"
t "openssl 3.0.15.1.2" "openssl 3.0.15.1.2" "beş parçalı sürüm"
t "#0  0x00007f362ca57f00 __isoc23_strtol (libc.so.6 + 0x57f00)" "#0  0x00007f362ca57f00 __isoc23_strtol (libc.so.6 + 0x57f00)" "backtrace karesi"
t "Timestamp: Tue 2026-12-29 19:08:59 +03" "Timestamp: Tue 2026-12-29 19:08:59 +03" "saat"
t "in std::vector::at" "in std::vector::at" "C++ isim alanı"
t "listen 127.0.0.1:631 and 0.0.0.0 and ::1" "listen 127.0.0.1:631 and 0.0.0.0 and ::1" "loopback ve 0.0.0.0"
t "Boot ID: 0123456789abcdef0123456789abcdef" "Boot ID: 0123456789abcdef0123456789abcdef" "boot id (coredump yolunda gerekli)"
t "Signal: 11 (SEGV) si_code: SI_USER" "Signal: 11 (SEGV) si_code: SI_USER" "sinyal satırı"
t "ID: be91dd94daf643b4878785b8a0c09aa9" "ID: be91dd94daf643b4878785b8a0c09aa9" "coredump ID"
t "Module libnxegl.so without build-id" "Module libnxegl.so without build-id" "modül adı"
t "/usr/lib/archlinux-keyring/x" "/usr/lib/archlinux-keyring/x" "yollardaki kelimeler"
t "[2026-12-29T18:32:01+0300] [ALPM] upgraded foo (10.0.0.1-1 -> 10.0.0.2-1)" "[2026-12-29T18:32:01+0300] [ALPM] upgraded foo (10.0.0.1-1 -> 10.0.0.2-1)" "pacman günlüğünde IP'ye benzeyen sürüm"
t "glib version 2.84.1.0" "glib version 2.84.1.0" "'version' sonrası sürüm"
t "peer fe80::1ff:fe23:4567:890a%eth0" "peer <IP6-1>%eth0" "link-local IPv6"
t "addr 2001:db8::1 port" "addr <IP6-1> port" "kısa IPv6"
t "Gcr: beginning the secret exchange" "Gcr: beginning the secret exchange" "düz metindeki 'secret' kelimesi"
t "Authorization: Bearer eyJhbGciOi.abc123" "Authorization: Bearer <REDACTED>" "Authorization Bearer token"
t "ip 999.1.1.1" "ip 999.1.1.1" "geçersiz IP dokunulmaz"
exit $fail

#!/usr/bin/env bash
# Ajan profilleri: okuma, doğrulama, komut üretimi, readonly reddi.
# shellcheck disable=SC2034  # değişkenler ok() içindeki eval ile okunuyor
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd); X=$(mktemp -d); trap 'rm -rf "$X"' EXIT; fail=0
ok() { if eval "$2"; then echo "OK   $1"; else echo "FAIL $1"; fail=1; fi; }
D=$X/cfg/ai-sysdoc/agents; mkdir -p "$D"
cat >"$D/demo.conf" <<'P'
# yorum
CMD="demo-agent --ask {prompt} --dir {scratch}"
ASSIST_CMD=demo-agent --edit {prompt_file}
READONLY=bwrap
WORKDIR=scratch
RW_PATHS=~/.demo
MASK_INTERPRETERS=no
ZARARLI=$(touch /tmp/olmamali)
P
printf 'CMD=echo {prompt}\nREADONLY=none\n' >"$D/noro.conf"
printf 'READONLY=bwrap\n' >"$D/bos.conf"
printf 'CMD=x\nREADONLY=belki\nWORKDIR=nerede\n' >"$D/hatali.conf"
printf 'CMD=echo yerine\nREADONLY=bwrap\n' >"$D/claude.conf"
run() { XDG_CONFIG_HOME=$X/cfg HOME=$X AGENT=$1 MODE=$2 bash -c "cd '$ROOT'; source lib/profiles.sh; source lib/agent.sh; agent_command"; }

c=$(run demo readonly); rc=$?
ok "profil komutu üretiliyor" '[[ $rc -eq 0 && $c == *"demo-agent --ask \"\$p\" --dir \"\$scratch\""* ]]'
ok "readonly: bwrap öneki var" '[[ $c == *"bwrap --ro-bind / / "* ]]'
ok "RW_PATHS ~ genişletiliyor (yoksa atlanıyor)" '[[ $c != *"~/.demo"* ]]'
mkdir -p "$X/.demo"; c=$(run demo readonly)
ok "RW_PATHS yazılabilir bağlanıyor" '[[ $c == *"--bind $X/.demo $X/.demo"* ]]'
ok "MASK_INTERPRETERS=no: örtme yok" '[[ $c != *"/dev/null"* ]]'
ok "WORKDIR=scratch: olay klasörüne geçiyor" '[[ $c == "cd \"\$scratch\" && "* ]]'
c=$(run demo assist)
ok "assist: ASSIST_CMD ve prompt dosyası" '[[ $c == *"demo-agent --edit \"\$scratch/prompt.md\""* && $c == *"prompt.md\" && "* && $c != *bwrap* ]]'
ok "profil dosyası çalıştırılmıyor" '[[ ! -e /tmp/olmamali ]]'
run noro readonly >/dev/null; rc=$?
ok "READONLY=none readonly modda reddediliyor (rc=2)" '[[ $rc -eq 2 ]]'
c=$(run noro assist); ok "READONLY=none assist modda çalışıyor" '[[ $c == "cd \"\$scratch\" && echo \"\$p\"" ]]'
run bos readonly >/dev/null; rc=$?; ok "CMD'siz profil hata veriyor" '[[ $rc -ne 0 && $rc -ne 2 ]]'
e=$(XDG_CONFIG_HOME=$X/cfg bash -c "cd '$ROOT'; source lib/profiles.sh; profile_errors hatali")
ok "geçersiz değerler bildiriliyor" '[[ $e == *"READONLY=belki"* && $e == *"WORKDIR=nerede"* ]]'
c=$(run claude readonly); ok "profil yerleşik ajanı geçersiz kılıyor" '[[ $c == *"echo yerine"* ]]'
run "../etc" readonly >/dev/null 2>&1; rc=$?; ok "geçersiz ad reddediliyor" '[[ $rc -ne 0 ]]'
l=$(XDG_CONFIG_HOME=$X/cfg AGENT=demo bash -c "cd '$ROOT'; source lib/profiles.sh; list_agents")
ok "agents listesi profilleri gösteriyor" '[[ $l == *"demo"*"profil"*"bwrap"* && $l == *"noro"*"none"* ]]'
exit $fail

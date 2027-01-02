#!/usr/bin/env bash
# Salt okunur bayrakları eksik bir ajan sürümünde run_agent'ın ajanı başlatmadığını test eder.
# shellcheck disable=SC2034  # rc, ok() içindeki eval ile okunuyor
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd); X=$(mktemp -d); trap 'rm -rf "$X"' EXIT; fail=0
ok() { if eval "$2"; then echo "OK   $1"; else echo "FAIL $1"; fail=1; fi; }
mkdir "$X/old" "$X/new"
# Claude readonly sandbox'ı bwrap ve socat ister; CI'da yoklar, sahteleri konur
for b in bwrap socat; do printf '#!/bin/sh\nexit 0\n' >"$X/new/$b"; chmod +x "$X/new/$b"; done
# Eski/bozuk claude: --permission-mode yok
printf '#!/bin/sh\ncase "$1" in --version) echo "1.0.0 (Claude Code)";; --help) echo "  --add-dir";; *) touch "%s/LAUNCHED";; esac\n' "$X" >"$X/old/claude"
# Uygun claude: tüm bayraklar var
printf '#!/bin/sh\ncase "$1" in --version) echo "9.9.9 (Claude Code)";; --help) printf -- "--permission-mode (choices: \\"manual\\")\\n--allowedTools\\n--disallowedTools\\n--settings\\n--add-dir\\n";; *) touch "%s/LAUNCHED";; esac\n' "$X" >"$X/new/claude"
printf '#!/usr/bin/env bash\nshift; exec "$@"\n' >"$X/old/faketerm"; cp "$X/old/faketerm" "$X/new/"; chmod +x "$X"/*/*
# Sahte claude bash fonksiyonu olarak tanımlanır: fonksiyonlar PATH'ten önce gelir,
# böylece ortamda gerçek bir claude olsa bile asla çalıştırılmaz.
run() { XDG_CACHE_HOME=$X/cache XDG_STATE_HOME=$X/state PATH="$PATH:$1" bash -c "
  claude() { '$1/claude' \"\$@\"; }; export -f claude
  source '$ROOT/lib/context.sh'; source '$ROOT/lib/agent.sh'; source '$ROOT/lib/doctor.sh'
  service_path() { echo '$1'; }; notify-send() { :; }
  AGENT=claude MODE=$2 TERMINAL=faketerm; run_agent 'bağlam' </dev/null >/dev/null 2>&1"; }
run "$X/old" readonly; rc=$?
ok "bayrakları eksik claude ile salt okunur modda ajan başlatılmıyor" '[[ $rc -ne 0 && ! -e $X/LAUNCHED ]]'
run "$X/new" readonly; rc=$?
ok "bayrakları tam claude ile ajan başlatılıyor" '[[ $rc -eq 0 && -e $X/LAUNCHED ]]'
ok "uygun sürüm önbelleğe alınıyor" '[[ -f $X/cache/ai-sysdoc/flags3-claude-9.9.9.ok ]]'
rm -f "$X/LAUNCHED"; run "$X/old" assist
ok "assist modunda bayrak kontrolü engel değil" '[[ -e $X/LAUNCHED ]]'
# Codex salt okunur komutu bwrap ile sarılı olmalı
cmd=$(cd "$ROOT" && MODE=readonly AGENT=codex bash -c 'source lib/agent.sh; agent_command')
ok "codex salt okunur komutu bwrap ile başlıyor" '[[ $cmd == *"bwrap --ro-bind / / "* && $cmd == *"codex --no-daemon --sandbox workspace-write"* ]]'
acmd=$(cd "$ROOT" && MODE=assist AGENT=codex bash -c 'source lib/agent.sh; agent_command')
ok "codex assist komutu salt okunur bwrap kullanmıyor" '[[ $acmd != *"--ro-bind / /"* ]]'
want='--ro-bind "$scratch/.codex-rules" "$HOME/.codex/rules"'
ok "codex salt okunur kural dosyası bağlanıyor" '[[ $cmd == *"$want"* ]]'
ok "codex kural dosyası depoda var" '[[ -f $ROOT/lib/codex-readonly.rules ]]'
ccmd=$(cd "$ROOT" && MODE=readonly AGENT=claude bash -c 'source lib/agent.sh; agent_command')
ok "claude salt okunur: git commit, pkexec, kalıcı servis ve sistem güncellemesi yasak" '[[ $ccmd == *"Bash\(git\ commit:\*\)"* && $ccmd == *"Bash\(pkexec:\*\)"* && $ccmd == *"Bash\(systemctl\ --user\ enable:\*\)"* && $ccmd == *"Bash\(pacman\ -Syu:\*\)"* ]]'
ok "claude salt okunur: python yasak değil (onay ister)" '[[ $ccmd != *"Bash\(python3:\*\)"* ]]'
ok "codex salt okunur: yorumlayıcılar örtülmüyor" '[[ $cmd != *"--ro-bind /dev/null"* ]]'
mkdir -p "$X/sc"; (cd "$ROOT" && LIB_DIR=$ROOT/lib HOME=$X MODE=readonly bash -c "source lib/agent.sh; prepare_codex_rules '$X/sc'")
ok "prepare_codex_rules kural dosyasını kopyalıyor" '[[ -f $X/sc/.codex-rules/zz-ai-sysdoc-readonly.rules ]]'
# Depo yolu gizleme (APP_ROOT)
hcmd=$(cd "$ROOT" && APP_ROOT=/opt/dev/ai-sysdoc MODE=readonly AGENT=codex bash -c 'source lib/agent.sh; agent_command')
ok "codex: depo tmpfs ile örtülüyor" '[[ $hcmd == *"--tmpfs /opt/dev/ai-sysdoc"* ]]'
ok "codex: komut satırında lib yolu yok" '[[ $hcmd != *"/lib/codex-readonly.rules"* ]]'
hcmd=$(cd "$ROOT" && APP_ROOT=/opt/dev/ai-sysdoc MODE=readonly AGENT=claude bash -c 'source lib/agent.sh; agent_command')
ok "claude: depoyu okuma yasak" '[[ $hcmd == *"Read\(//opt/dev/ai-sysdoc/\*\*\)"* ]]'
hcmd=$(cd "$ROOT" && APP_ROOT='' MODE=readonly AGENT=codex bash -c 'source lib/agent.sh; agent_command')
ok "paket kurulumunda örtme yok" '[[ $hcmd != *"--tmpfs /opt"* ]]'
red=$(cd "$ROOT" && APP_ROOT=/opt/dev/ai-sysdoc bash -c 'source lib/context.sh; echo "Started /opt/dev/ai-sysdoc/bin/ai-sysdoc crash 1" | redact')
ok "bağlamda depo yolu maskeleniyor" '[[ $red == "Started <AI-SYSDOC>/bin/ai-sysdoc crash 1" ]]'
# paths ve Claude onay sıfırlama
pout=$(XDG_STATE_HOME=$X/st XDG_CONFIG_HOME=$X/cf "$ROOT/bin/ai-sysdoc" paths 2>&1)
ok "paths çalışma ve olay klasörünü gösteriyor" '[[ $pout == *"$X/st/ai-sysdoc/work"* && $pout == *"scratch/<tarih-saat-pid>"* ]]'
mkdir -p "$X/w/.claude"; echo '{}' >"$X/w/.claude/settings.local.json"
(WORK_DIR=$X/w bash -c "source '$ROOT/lib/agent.sh'; WORK_DIR=$X/w; reset_claude_local_settings")
ok "Claude kalıcı onayları sıfırlanıyor" '[[ ! -e $X/w/.claude/settings.local.json ]]'
# Orta yol: tehlikeli komutlar her modda yasak, rm/systemctl onaya kalır
for m in readonly assist; do
  mc=$(cd "$ROOT" && MODE=$m AGENT=claude bash -c 'source lib/agent.sh; agent_command')
  ok "claude $m: dd ve sudo yasak" '[[ $mc == *"Bash\(dd:\*\)"* && $mc == *"Bash\(sudo:\*\)"* ]]'
  ok "claude $m: rm ve systemctl start yasak değil (onay ister)" '[[ $mc != *"Bash\(rm:\*\)"* && $mc != *"Bash\(systemctl\ start:\*\)"* ]]'
done
ok "claude assist: Edit yasak değil" '[[ $mc != *" Edit "* ]]'
ac=$(cd "$ROOT" && MODE=assist AGENT=codex bash -c 'source lib/agent.sh; agent_command')
if command -v bwrap >/dev/null; then
  ok "codex assist: kurallar bağlanıyor, dosya sistemi yazılabilir" '[[ $ac == *"--bind / / "* && $ac == *".codex-rules"* && $ac == *"--no-daemon --sandbox workspace-write"* ]]'
else
  ok "codex assist: bwrap yoksa kuralsız ama daemon'suz" '[[ $ac == "codex --no-daemon --sandbox workspace-write"* ]]'
fi
mkdir -p "$X/sc2"; (cd "$ROOT" && LIB_DIR=$ROOT/lib HOME=$X MODE=assist bash -c "source lib/agent.sh; prepare_codex_rules '$X/sc2'")
ok "codex assist: yalnızca tehlike kuralları" '[[ -f $X/sc2/.codex-rules/zz-ai-sysdoc-danger.rules && ! -e $X/sc2/.codex-rules/zz-ai-sysdoc-readonly.rules ]]'
rc2=$(cd "$ROOT" && MODE=readonly AGENT=claude bash -c 'source lib/agent.sh; agent_command')
ok "claude readonly: Bash sandbox açık, dışarıda yeniden deneme kapalı" '[[ $rc2 == *sandbox* && $rc2 == *allowUnsandboxedCommands*false* && $rc2 == *failIfUnavailable*true* ]]'
ac2=$(cd "$ROOT" && MODE=assist AGENT=claude bash -c 'source lib/agent.sh; agent_command')
ok "claude assist: sandbox yok" '[[ $ac2 != *sandbox* ]]'
exit $fail

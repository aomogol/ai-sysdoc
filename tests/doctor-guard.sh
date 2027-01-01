#!/usr/bin/env bash
# Salt okunur bayrakları eksik bir ajan sürümünde run_agent'ın ajanı başlatmadığını test eder.
# shellcheck disable=SC2034  # rc, ok() içindeki eval ile okunuyor
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd); X=$(mktemp -d); trap 'rm -rf "$X"' EXIT; fail=0
ok() { if eval "$2"; then echo "OK   $1"; else echo "FAIL $1"; fail=1; fi; }
mkdir "$X/old" "$X/new"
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
ok "codex salt okunur komutu bwrap ile başlıyor" '[[ $cmd == *"bwrap --ro-bind / / "* && $cmd == *"codex --no-daemon --sandbox read-only"* ]]'
acmd=$(cd "$ROOT" && MODE=assist AGENT=codex bash -c 'source lib/agent.sh; agent_command')
ok "codex assist komutu bwrap kullanmıyor" '[[ $acmd == codex* ]]'
want='--ro-bind "$scratch/.codex-rules" "$HOME/.codex/rules"'
ok "codex salt okunur kural dosyası bağlanıyor" '[[ $cmd == *zz-ai-sysdoc-readonly.rules* && $cmd == *"$want"* ]]'
ok "codex kural dosyası depoda var" '[[ -f $ROOT/lib/codex-readonly.rules ]]'
ccmd=$(cd "$ROOT" && MODE=readonly AGENT=claude bash -c 'source lib/agent.sh; agent_command')
ok "claude salt okunur: git commit ve python yasak" '[[ $ccmd == *"Bash\(git\ commit:\*\)"* && $ccmd == *"Bash\(python3:\*\)"* && $ccmd == *"Bash\(git\ -C:\*\)"* ]]'
exit $fail

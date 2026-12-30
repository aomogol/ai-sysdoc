#!/usr/bin/env bash
# Çökme dosyası kopyalarının otomatik silinmesini test eder. Gerçek ajan ve terminal açmaz.
# shellcheck disable=SC2329  # count, ok() içindeki eval ile çağrılıyor
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
X=$(mktemp -d); T=$X/bin; mkdir "$T"; trap 'rm -rf "$X"' EXIT
printf '#!/usr/bin/env bash\n# bash: dash dışa aktarılmış bash fonksiyonlarını (sahte ajanlar) siler\nshift; exec "$@"\n' >"$T/faketerm"; chmod +x "$T/faketerm"
W=$X/state/ai-sysdoc/work/scratch; fail=0
ok() { if eval "$2"; then echo "OK   $1"; else echo "FAIL $1"; fail=1; fi; }
count() { find "$W" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l; }
run() { XDG_STATE_HOME=$X/state PATH=$PATH:$T bash -c "
  claude(){ $1; }; export -f claude
  source '$ROOT/lib/agent.sh'; AGENT=claude MODE=readonly TERMINAL=faketerm; run_agent 'bağlam' </dev/null >/dev/null 2>&1"; }
holder() { # canlı olay klasörünün .lock dosyasını açık tutan kabuğun PID'si
  local l; l="$(live_dir)/.lock"
  for fd in /proc/[0-9]*/fd/9; do [[ $(readlink "$fd" 2>/dev/null) == "$l" ]] && { p=${fd#/proc/}; echo "${p%%/*}"; return; }; done; }
# Kilidi gerçekten tutulan (canlı) bir olay klasörü görünene kadar bekle; yolunu yazdır.
live_dir() { local l; for l in "$W"/*/.lock; do [[ -f $l ]] && ! flock -n "$l" true 2>/dev/null && { echo "${l%/.lock}"; return 0; }; done; return 1; }
wait_dir() { for _ in $(seq 200); do live_dir >/dev/null && return 0; sleep 0.05; done; echo "zaman aşımı: canlı olay klasörü yok" >&2; return 1; }

mkdir -p "$W/20261229-185713-1010071" && echo CORE >"$W/20261229-185713-1010071/core.946066"
run 'echo CORE > "$scratch/core.1"'
ok "normal çıkışta olay klasörü siliniyor, kilitsiz eski sızıntı süpürülüyor" '[[ $(count) -eq 0 ]]'

run 'echo CORE > "$scratch/core.2"; sleep 30' & wait_dir; kill -HUP "$(holder)"; wait
ok "pencere kapatılınca (HUP) siliniyor" '[[ $(count) -eq 0 ]]'

run 'echo CORE > "$scratch/core.3"; sleep 30' & wait_dir; kill -KILL "$(holder)"; wait 2>/dev/null; pkill -f "^sleep 30$"
ok "ajan kabuğu SIGKILL ile ölünce dış süreç klasörü siliyor" '[[ $(count) -eq 0 ]]'

# Tüm süreç ağacı ölmüş gibi sahipsiz klasör: kilit var ama tutan yok
dead=$W/20261230-000000-999999; mkdir -p "$dead"; : >"$dead/.lock"; echo CORE >"$dead/core.4"
XDG_STATE_HOME=$X/state bash -c "source '$ROOT/lib/agent.sh'; sweep_scratch"
ok "yeni (2 dk'dan genç) sahipsiz klasöre dokunulmuyor" '[[ -d $dead ]]'
touch -d '5 min ago' "$dead/.lock"
run 'sleep 8' & wait_dir
live=$(live_dir)
ok "yeni olay başlarken eski sahipsiz klasör süpürülüyor" '[[ ! -d $dead ]]'
touch -d '5 min ago' "$live/.lock"; XDG_STATE_HOME=$X/state bash -c "source '$ROOT/lib/agent.sh'; sweep_scratch"
ok "kilidi tutulan canlı oturum süpürülmüyor" '[[ -d $live ]]'
wait; ok "canlı oturum bitince siliniyor" '[[ $(count) -eq 0 ]]'
ok "/tmp altında prompt dosyası kalmıyor" '! ls /tmp/ai-sysdoc.*.md >/dev/null 2>&1'
exit $fail

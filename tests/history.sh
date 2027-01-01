#!/usr/bin/env bash
# Olay geçmişi: ekleme, maskeleme, sınır, bağlam, kapatma.
# shellcheck disable=SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd); X=$(mktemp -d); trap 'rm -rf "$X"' EXIT; fail=0
ok() { if eval "$2"; then echo "OK   $1"; else echo "FAIL $1"; fail=1; fi; }
H() { XDG_STATE_HOME=$X/st HOME=$X/home bash -c "cd '$ROOT'; source lib/context.sh; source lib/history.sh; $1"; }
F=$X/st/ai-sysdoc/history.tsv
H "printf 'ÖZET: libfoo uyumsuz - güncelle\n' | history_add crash /usr/bin/foo SIGSEGV"
ok "kayıt ekleniyor ve ÖZET öneki kırpılıyor" '[[ $(cut -f5 "$F") == "libfoo uyumsuz - güncelle" ]]'
ok "dosya yalnızca sahibine açık" '[[ $(stat -c %a "$F") == 600 ]]'
H "printf 'ip 203.0.113.9\tsekme\n' | history_add crash /usr/bin/foo SIGABRT"
ok "özet maskeleniyor, sekme alanı bozmuyor" '[[ $(tail -1 "$F" | awk -F"\t" "{print NF}") == 5 && $(tail -1 "$F") == *"<IP-1>"* ]]'
H "echo | history_add unit bar.service exit-code"
ok "boş özet de kaydediliyor" '[[ $(wc -l <"$F") == 3 ]]'
c=$(H "history_context /usr/bin/foo")
ok "bağlam yalnızca aynı anahtarı içeriyor" '[[ $c == *"libfoo uyumsuz"* && $c != *"bar.service"* ]]'
ok "boş özet (özet yok) olarak gösteriliyor" '[[ $(H "history_context bar.service") == *"(özet yok)"* ]]'
ok "bilinmeyen anahtar bağlam üretmiyor" '[[ -z $(H "history_context /usr/bin/yok") ]]'
H "for i in \$(seq 20); do echo s\$i | HISTORY_MAX=10 history_add crash /x s; done"
ok "HISTORY_MAX sınırı uygulanıyor" '[[ $(wc -l <"$F") -le 11 ]]'
n=$(wc -l <"$F"); H "echo x | HISTORY=0 history_add crash /x s"
ok "HISTORY=0 kaydı kapatıyor" '[[ $(wc -l <"$F") == "$n" ]]'
s=$(H "INVOKE=/usr/bin/ai-sysdoc history_ask_snippet crash /usr/bin/foo SIGSEGV")
ok "özet sorusu ai-sysdoc history add çağırıyor" '[[ $s == *"/usr/bin/ai-sysdoc history add crash /usr/bin/foo SIGSEGV"* ]]'
H "show_history --clear" >/dev/null; ok "history --clear siliyor" '[[ ! -e $F ]]'
exit $fail

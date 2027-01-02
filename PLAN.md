# ai-sysdoc Planı

## Amaç
Omarchy'nin crash-diagnosis özelliğini her Linux dağıtımına ve her AI ajanına taşımak: bir program çöktüğünde ya da bir servis başarısız olduğunda bildirimden tek tıkla ajan açılır, sorunu teşhis eder ve kullanıcı onaylarsa aynı oturumda düzeltir.

## Mimari
- `bin/ai-sysdoc` — CLI: crash, unit, context, unit-context, onfailure, watch, config, paths, agents, history, doctor, version
- `lib/context.sh` — bağlam toplama ve maskeleme (IP, MAC, makine adı, Machine ID, e-posta, token, depo yolu)
- `lib/agent.sh` — ajan başlatıcı, terminal seçimi, olay klasörü, izin ve yasak listeleri, bubblewrap önekleri, `paths`
- `lib/profiles.sh` — kullanıcı ajan profilleri (`~/.config/ai-sysdoc/agents/<ad>.conf`), `agents`
- `lib/history.sh` — olay geçmişi ve teşhis özetleri, `history`
- `lib/notify.sh` — bildirim, etkinleştirme belirteci, coredump izleyici
- `lib/unit.sh` — başarısız servis yakalama (`OnFailure=`), bekleme süresi, mute
- `lib/doctor.sh` — kurulum ve ajan bayrak kontrolleri
- `lib/codex-danger.rules`, `lib/codex-readonly.rules` — Codex komut kuralları
- `systemd/` — izleyici servisi, `ai-sysdoc-unit@.service`
- `skills/sysdoc-diagnose/SKILL.md` — ajan yönergesi
- `examples/agents/` — Gemini CLI, Aider profil örnekleri
- `tools/check-personal-data.sh`, `.githooks/` — kişisel veri denetimi
- `packaging/aur/` — `ai-sysdoc-git` PKGBUILD

## Fazlar
1. v0.1 (yayında): coredump izleme, bildirim, Claude/Codex, salt okunur mod, maskeleme, doctor, CI, AUR
2. v0.2 (hazırlanıyor): başarısız servisler, onaylı düzeltme modu ve tehlikeli komut yasakları, bubblewrap ve Claude sandbox ile readonly, ajan profilleri, olay geçmişi, kişisel veri denetimi
3. v0.3: `config set/get`, `mute` komutu, sabit sürüm AUR paketi, .deb/.rpm, kernel (dmesg) hataları, upstream bug rapor şablonu
4. v1.0: opencode/ollama doğrulaması, GNOME/mako/dunst bildirim testleri, dokümantasyon

## İlkeler
- Varsayılan mod onaylı düzeltme (`MODE=assist`): ajan teşhis eder, açıklar, kullanıcı onaylarsa kendisi uygular. Kopyala-yapıştır komut yok.
- Geri dönüşü olmayan işlemler her modda kesin yasak: sudo, disk/bölüm araçları, kök/ev dizini silme, yeniden başlatma, git geçmişi.
- Root gereken düzeltmeler `pkexec` ile: kullanıcı grafik pencerede ayrıca onaylar.
- `MODE=readonly`: kalıcı değişiklik yok, teşhis testleri onayla serbest; güvence dosya sistemi düzeyinde (bubblewrap, Claude sandbox).
- Güvenlik kilitleri ajanın oturum içinden gevşetilemez (auto/bypass kapalı, kalıcı onaylar her açılışta sıfırlanır).
- Gizli veri ajana gitmeden maskelenir; depoya kişisel veri girmez.
- Bağımlılık minimum: bash, systemd, libnotify, perl, util-linux; isteğe bağlı gdb, bubblewrap, socat.

## Dizin düzeni (XDG)
`ai-sysdoc paths` gerçek yolları gösterir.

| Amaç | Yol |
|---|---|
| Yapılandırma, mute, ajan profilleri | `~/.config/ai-sysdoc/` |
| Ajan çalışma klasörü (sabit) | `~/.local/state/ai-sysdoc/work/` |
| Olay klasörü (ajan kapanınca silinir) | `~/.local/state/ai-sysdoc/work/scratch/<tarih-saat-pid>/` |
| Olay geçmişi | `~/.local/state/ai-sysdoc/history.tsv` |
| Prompt dosyası | `/tmp/ai-sysdoc.*.md`, okunur okunmaz silinir |
| Servis bekleme damgaları | `$XDG_RUNTIME_DIR/ai-sysdoc/unit-stamps/` |
| Bayrak önbelleği | `~/.cache/ai-sysdoc/` |

Servis dosyasında `StateDirectory=` kullanılmaz: `~/.config/ai-sysdoc` varken systemd `~/.local/state/ai-sysdoc` yolunu ona sembolik link yapıyor.

## Terminal seçimi
Öncelik: config `TERMINAL` > `xdg-terminal-exec` > KDE `kdeglobals TerminalApplication` (yoksa konsole) > GNOME gsettings > yedek liste.

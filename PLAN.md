# ai-sysdoc Planı

## Amaç
Omarchy'nin crash-diagnosis özelliğini her Linux dağıtımına, her ajana taşımak.

## Mimari
- `bin/ai-sysdoc` — CLI girişi (crash, unit, context, watch, config)
- `lib/context.sh` — bağlam toplama + maskeleme
- `lib/agent.sh` — ajan başlatıcı (claude/codex/opencode/ollama)
- `lib/notify.sh` — bildirim
- `systemd/` — watcher user servisi, `OnFailure=` şablonu
- `skills/sysdoc-diagnose/SKILL.md` — ajan yönergesi
- `packaging/aur/PKGBUILD`

## Fazlar
1. v0.1 MVP: coredump izleme, bildirim, claude/codex, salt okunur
2. v0.2: başarısız servisler, opencode/ollama, mute listesi
3. v0.3: .deb/.rpm, kernel (dmesg) hataları, rapor şablonu (upstream bug)
4. v1.0: testler, CI (shellcheck, bats), dokümantasyon, AUR yayını

## İlkeler
- Onaysız değişiklik yok, varsayılan salt okunur
- Gizli veri ajana gitmeden maskelenir
- Bağımlılık minimum: bash, systemd, libnotify, perl (maskeleme), util-linux (flock), gdb (opsiyonel)

## Dizin düzeni (XDG)
| Amaç | Yol |
|---|---|
| Yapılandırma, mute listesi | `~/.config/ai-sysdoc/` |
| Ajan çalışma klasörü (sabit, tek Claude/Codex proje kaydı) | `~/.local/state/ai-sysdoc/work/` |
| Olay başına geçici dosyalar (ajan kapanınca silinir; sahipsizse sonraki olayda süpürülür) | `~/.local/state/ai-sysdoc/work/scratch/<tarih-pid>/` |
| Prompt dosyası | `/tmp/ai-sysdoc.*.md`, okunur okunmaz silinir |

`$HOME` altına dosya yazılmaz. Servis dosyasında `StateDirectory=` kullanılmaz: `~/.config/ai-sysdoc` varken systemd `~/.local/state/ai-sysdoc` yolunu ona sembolik link yapıyor. Çalışma klasörünü `run_agent` kendisi oluşturur.

## Terminal seçimi
Öncelik: config `TERMINAL` > `xdg-terminal-exec` > KDE `kdeglobals TerminalApplication` (yoksa konsole) > GNOME gsettings > yedek liste.

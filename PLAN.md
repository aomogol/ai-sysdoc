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
- Bağımlılık minimum: bash, systemd, libnotify, gdb (opsiyonel)

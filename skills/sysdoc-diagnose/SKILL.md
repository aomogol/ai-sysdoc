---
name: sysdoc-diagnose
description: Linux core dump, başarısız systemd servisi veya sistem hatası bağlamını teşhis eder; kök neden, çözüm ve upstream rapor taslağı üretir.
---
# sysdoc-diagnose

## Adımlar
1. Gerçekleri çıkar: program, sürüm, paket, sinyal, backtrace'in ilk anlamlı kareleri.
2. Son güncellemelerle ilişkilendir (pacman.log / dpkg.log).
3. Gerekirse salt okunur komutlarla doğrula: `coredumpctl info`, `journalctl`, `pacman -Qi`, `ldd`.
4. Kök neden hipotezini ve güven düzeyini belirt.
5. Çözüm öner: yapılandırma, downgrade (`pacman -U /var/cache/pacman/pkg/...`), sürücü, paket yeniden kurulumu.
6. Upstream'e raporlanmaya değerse bug raporu taslağı yaz.
7. Sonda sor: "Bu program için bildirimleri susturmak ister misin?" (`~/.config/ai-sysdoc/mute`).

## Başarısız servis bağlamı ("## Failed unit")
1. `Result` ve `ExecMainStatus` ile başarısızlık türünü belirle: exit-code, signal, timeout, start-limit-hit, oom-kill.
2. "Journal (last invocation)" bölümündeki son hata satırını kök neden adayı olarak al; "Journal (unit)" bölümünde yeniden başlatma döngüsüne bak.
3. Birim dosyasını (ExecStart, Environment, bağımlılıklar, drop-in'ler) hata satırıyla karşılaştır.
4. start-limit-hit ise asıl hata daha önceki çalıştırmalardadır: `journalctl --user -u <servis> -n 200` ile geriye bak.
5. Çözüm önerisinde `systemctl --user reset-failed <servis>` ve yeniden başlatma adımını belirt, ama çalıştırma.

## Kurallar
- Geçici dosyaları yalnızca prompt içinde verilen scratch klasörüne yaz; $HOME altına dosya bırakma.
- Onay almadan dosya değiştirme, paket kurma/kaldırma, sudo çalıştırma.
- Maskelenmiş verileri geri çözmeye çalışma.

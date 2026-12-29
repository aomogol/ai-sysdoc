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

## Kurallar
- Geçici dosyaları yalnızca prompt içinde verilen scratch klasörüne yaz; $HOME altına dosya bırakma.
- Onay almadan dosya değiştirme, paket kurma/kaldırma, sudo çalıştırma.
- Maskelenmiş verileri geri çözmeye çalışma.

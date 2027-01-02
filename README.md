# ai-sysdoc

[![CI](https://github.com/aomogol/ai-sysdoc/actions/workflows/ci.yml/badge.svg)](https://github.com/aomogol/ai-sysdoc/actions/workflows/ci.yml)

Linux'ta çöken programları ve başarısız systemd servislerini yakalayıp, tek tıkla seçtiğiniz AI ajanına (Claude Code, Codex, OpenCode, Ollama) teşhis ettiren, dağıtım bağımsız araç.

> Durum: v0.1.0, ilk sürüm. Arch/CachyOS + KDE üzerinde test edildi.

## Özellikler (hedef)
- `systemd-coredump` ve başarısız servis izleme
- Masaüstü bildirimi + "Ajanla incele" butonu
- Ajan bağımsız: claude, codex, opencode, ollama
- Bağlam toplama: coredumpctl, gdb backtrace, journalctl, paket sürümleri
- Gizli bilgi maskeleme, varsayılan salt okunur mod

## Kurulum

Arch Linux / CachyOS (AUR):
```bash
yay -S ai-sysdoc            # kararlı sürüm; en son kod için: ai-sysdoc-git
systemctl --user enable --now ai-sysdoc-watch.service
ai-sysdoc doctor
```

Geliştirme (kaynaktan):
```bash
./install.sh
systemctl --user enable --now ai-sysdoc-watch.service
```

## Başarısız servisler (OnFailure)
```bash
ai-sysdoc onfailure enable            # tüm kullanıcı servislerine OnFailure ekler
ai-sysdoc onfailure status
ai-sysdoc onfailure disable
ai-sysdoc onfailure enable --system   # sistem servisleri: yalnızca paketle kurulumda, sudo ister
```
Bir servis başarısız olunca bildirim gelir; "Ajanla incele" servis durumu, birim dosyası ve son çalıştırmanın günlüğüyle ajanı açar. Aynı servis için 10 dakikada en fazla bir bildirim gösterilir, `~/.config/ai-sysdoc/mute` dosyasındaki servisler yok sayılır. D-Bus ile başlatılan servisler sayaçsız adla yazılır: `dbus-:1.2-org.kde.KSplash@6.service` için `dbus-org.kde.KSplash.service`.

## Güvenlik
`MODE=assist` (varsayılan) onaylı düzeltme modudur: ajan teşhis eder, düzeltmeyi açıklar ve sen onaylarsan aynı oturumda kendisi uygular. Her komut ve dosya değişikliği onay ister; root gereken komutlar `pkexec` ile çalışır, yani KDE/GNOME parola penceresinde ayrıca onaylarsın. Değiştirdiği dosyaların yedeğini alır. Geri dönüşü olmayan işlemler her modda kesin yasaktır: `sudo`, disk ve bölüm araçları (`dd`, `mkfs`, `wipefs`, `parted`…), kök ya da ev dizinini silmek, yeniden başlatma ve kapatma, `git push/commit/reset`.

`MODE=readonly` yalnızca teşhis içindir: kalıcı değişiklik yapılamaz. Dosya düzenleme, root (`pkexec`), paket kurma/kaldırma/güncelleme (pacman, apt, dnf, flatpak, pip, npm -g…), kalıcı servis değişikliği (`systemctl enable/disable/mask/edit`) ve git yazma işlemleri yasaktır; Codex bubblewrap ile, Claude kendi Bash sandbox'ıyla (bubblewrap + socat gerekir) salt okunur dosya sisteminde çalışır; onay verilse bile yalnızca olay klasörüne ve ai-sysdoc'un çalışma klasörüne yazılabilir. Teşhisi doğrulayan geçici işlemler onayla serbesttir: `rm`, `mkdir`, `systemctl --user start/stop/restart`, python gibi yorumlayıcılar, `pacman -Si` gibi sorgular.

Ajana giden bağlamda IP ve MAC adresleri, makine adı, Machine ID, e-posta adresleri ve token'lar maskelenir. Aynı değer hep aynı etiketi alır (`<IP-1>`), böylece ajan ilişkileri yine kurabilir. Ağ maskelemesini kapatmak için yapılandırmaya `REDACT_NET=0` ekleyin.

Katkıda bulunurken kişisel veri kancasını açın: `git config core.hooksPath .githooks`. Bilinçli istisna satırlarına `pii-ok` ekleyin.

Dosyaların nerede tutulduğunu görmek için: `ai-sysdoc paths`.

### Olay geçmişi
Ajan teşhisin sonunda tek satır `ÖZET:` yazar. Ajan kapanınca terminal bu özeti sorar
(Enter ile atlanabilir) ve program, sinyal ve tarihle birlikte
`~/.local/state/ai-sysdoc/history.tsv` dosyasına kaydeder. Aynı program ya da servis
yeniden sorun çıkarınca son üç kayıt ajana bağlam olarak verilir. Bu, ajanın kendi
hafızasından bağımsızdır, her ajanla çalışır. `ai-sysdoc history` gösterir,
`--clear` siler, yapılandırmada `HISTORY=0` kapatır.

### Başka bir ajan kullanmak
Claude Code ve Codex yerleşik gelir. Başka bir araç (Gemini CLI, Aider…) için
`~/.config/ai-sysdoc/agents/<ad>.conf` profili yazıp yapılandırmada `AGENT=<ad>` seçin.
Örnekler ve anahtarlar: [`examples/agents/`](examples/agents/). Tanımlı ajanları görmek için
`ai-sysdoc agents`. Salt okunur modda profil ajanları bubblewrap içinde salt okunur
dosya sisteminde açılır; `READONLY=none` diyen profil yalnızca `MODE=assist` ile çalışır.

## Kullanım
```bash
ai-sysdoc crash <pid>      # bir core dump'ı incele
ai-sysdoc unit <servis>    # başarısız servisi incele
ai-sysdoc context <pid>    # sadece bağlamı yazdır
ai-sysdoc config           # yapılandırmayı göster
ai-sysdoc doctor           # kurulumu ve ajan bayraklarını kontrol et
```

## Lisans
MIT

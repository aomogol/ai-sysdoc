# Changelog
Biçim: [Keep a Changelog](https://keepachangelog.com/tr/1.1.0/), sürümleme: SemVer.

## [Unreleased]
### Added
- 2027-01-02: AUR'da sabit sürüm paketi [`ai-sysdoc`](https://aur.archlinux.org/packages/ai-sysdoc) (etiket arşivi + sha256); `ai-sysdoc-git` en son kod için kalır. README kurulumu sabit paketi önerir.

## [0.2.0] - 2027-01-02
### Added
- 2027-01-02: `doctor` test edilen Codex sürümü 0.179.0 (önceki 0.170.0).
- 2027-01-01: Olay geçmişi: ajan kapanınca teşhis özeti sorulur ve program/servis, sinyal/sonuç ve tarihle `history.tsv`'ye (600) maskelenerek yazılır. Aynı anahtar için son 3 kayıt sonraki olayda prompt'a eklenir. `ai-sysdoc history [--clear]`, `HISTORY=0`, `HISTORY_MAX` (300). Ajan yanıtı `ÖZET:` satırıyla biter.
- 2027-01-01: Ajan profilleri: `~/.config/ai-sysdoc/agents/<ad>.conf` ile listede olmayan ajanlar tanımlanır (`CMD`, `ASSIST_CMD`, `READONLY=bwrap|none`, `WORKDIR`, `RW_PATHS`, `MASK_INTERPRETERS`; `{prompt}`, `{prompt_file}`, `{scratch}`). Dosya çalıştırılmaz, yalnızca okunur. Readonly modda profil ajanları bubblewrap ile salt okunur dosya sisteminde açılır. `ai-sysdoc agents` komutu, `doctor` profil doğrulaması, Gemini CLI ve Aider örnekleri.
- 2027-01-01: `ai-sysdoc paths`: ayar, ajan çalışma klasörü, olay klasörü, geçici dosyalar, ajan geçmişi ve önbellek yollarını gösterir. Claude'un "bir daha sorma" onayları (`work/.claude/settings.local.json`) her açılıştan önce silinir; salt okunur kısıtlar olaydan olaya gevşemez. Eski bayrak önbellekleri temizlenir.
- 2027-01-01: Geliştirme deposunun yolu ajandan gizlenir: alt süreçler `~/.local/bin/ai-sysdoc` yoluyla başlatılır (günlükte depo yolu görünmez), bağlamda yol `<AI-SYSDOC>` olarak maskelenir, skill'ler kopyalanır (sembolik bağ değil), Codex kural dosyası ai-sysdoc tarafından önceden kopyalanır. Readonly modda depo Codex'te boş tmpfs ile örtülür, Claude'da Read/Grep/Glob yasaktır. Paket kurulumunda (/usr) etkisizdir.
- 2027-01-01: Readonly modda git yazma işlemleri ve betik yorumlayıcıları (python, perl, node, ruby…) yasak. Claude: `--disallowedTools` kuralları (`git commit`, `git -C`, `python3`, tam yollar). Codex: `lib/codex-readonly.rules` oturum başına `~/.codex/rules` üstüne salt okunur bağlanır, ayrıca git ve yorumlayıcı dosyaları bwrap içinde `/dev/null` ile örtülür; tam yol, `bash -c` ya da `env` ile de çalışmazlar.
- 2027-01-01: Codex salt okunur modda bubblewrap içinde açılır: dosya sistemi salt okunur, yalnızca olay klasörü ve `~/.codex` yazılabilir. Oturum içinde tam erişime geçilse bile repo ve ev dizini değiştirilemez. Codex `--no-daemon` ile açılır; aksi halde arayüz bwrap dışındaki ortak app-server'a bağlanıp komutları kilit dışında çalıştırır ve özel /tmp yüzünden 30 sn sonra kapanırdı. `bwrap` yoksa salt okunur Codex başlatılmaz, `doctor` bunu bildirir.
- 2027-01-01: AUR paketi `ai-sysdoc-git` 0.1.0.r14.gb53f67e-1: `bubblewrap` isteğe bağlı bağımlılık olarak eklendi, `codex-readonly.rules` `/usr/lib/ai-sysdoc/` altına kuruluyor.
- 2027-01-01: Claude ajanı `--settings` ile `disableAutoMode` ve `disableBypassPermissionsMode` kilitleriyle açılır; oturum içinde Shift+Tab ile auto/bypass moduna geçilemez, `--dangerously-skip-permissions` yok sayılır. `doctor` artık `--settings` desteğini de kontrol eder.
- 2026-12-31: Kişisel veri denetimi: `tools/check-personal-data.sh` pre-commit kancası (`.githooks`) ve CI adımı. Ev dizini yolları, `/mnt/data`, kişisel e-postalar, anahtar/token kalıpları ve yerelde bu makinenin hostname, machine-id, boot-id ve git e-postasını engeller; değerler depoya yazılmaz.
- 2026-12-30: Başarısız servis yakalama: `ai-sysdoc onfailure enable` tüm kullanıcı servislerine `OnFailure=` ekler. Servis başarısız olunca bildirim, tıklanınca durum + birim dosyası + son çalıştırma günlüğüyle ajan açılır. 10 dk bekleme süresi, mute listesi, `unit-context` komutu. Sistem servisleri `--system` ile, yalnızca root’a ait paketli kurulumda.
- 2026-12-30: AUR paketi yayında: `ai-sysdoc-git` (https://aur.archlinux.org/packages/ai-sysdoc-git). Kurulum mesajı İngilizce.
- 2026-12-30: AUR PKGBUILD: `pkgver()` sürümü git etiketinden üretir (`0.1.0.r2.gaf13327`), `check()` maskeleme testlerini çalıştırır, kurulum sonrası kullanıcı adımlarını gösterir.

### Changed
- 2027-01-02: AUR paketi `ai-sysdoc-git` 0.1.0.r24.g3e9c205-1: `socat` isteğe bağlı bağımlılığı (Claude readonly sandbox), `profiles.sh`, `history.sh`, `codex-danger.rules` ve `/usr/share/doc/ai-sysdoc/agents/` örnekleri pakette.
- 2027-01-02: Claude readonly modda Bash sandbox'ıyla açılır (`sandbox.enabled`, `allowUnsandboxedCommands: false`, `failIfUnavailable: true`): onaylanan kabuk komutları da yalnızca olay klasörüne, çalışma klasörüne ve Claude'un geçici klasörüne yazabilir. `doctor` readonly Claude için bwrap ve socat'ı kontrol eder; AUR'a `socat` isteğe bağlı bağımlılığı eklendi.
- 2027-01-02: Codex readonly modda `--sandbox workspace-write` ile açılır (bubblewrap içinde). Codex'in `read-only` sandbox'ı olay klasörüne de yazmayı kapatıyordu, geçici dosyayla test yapılamıyordu; salt okunur güvence bubblewrap'tadır, ev dizini ve sistem yazılamaz.
- 2027-01-02: Readonly yasak listesi "kalıcı değişiklik yok, teşhis testleri serbest" mantığıyla yeniden yazıldı. Yeni yasaklar: `pkexec`, sistem güncellemesi (`pacman -Syu` ve türevleri; önceki `pacman -S:*` kuralı bunu kapsamıyordu), yay/paru, flatpak/snap/pip/pipx/npm -g/cargo kurulumları, `systemctl [--user] enable/disable/mask/edit/revert`, crontab -e/-r, passwd/chsh/usermod. Kaldırılanlar (onaya döndü): python/perl/node gibi yorumlayıcılar; `apt`/`dnf` yalnızca kurma/kaldırma alt komutlarıyla yasak, `apt show` gibi sorgular serbest. Codex readonly'de yorumlayıcılar artık örtülmüyor (dosya sistemi zaten salt okunur); profillerde `MASK_INTERPRETERS` varsayılanı `no`.
- 2027-01-02: Orta yol: varsayılan mod `assist` (onaylı düzeltme). Ajan teşhis eder, onaylanınca aynı oturumda uygular; root için `pkexec` kullanır, değiştirdiği dosyaları yedekler. Tehlikeli komutlar (`sudo`, disk araçları, kök/ev dizini silme, yeniden başlatma, `git push/commit/reset`) her modda yasak: Claude'da `--disallowedTools`, Codex'te `codex-danger.rules`. Readonly modda `rm`, `mkdir`, `systemctl start/stop/restart/enable` artık yasak değil, onay ister.

### Fixed
- 2026-12-31: D-Bus ile başlatılan servislerde (`dbus-:1.2-<ad>@<N>.service`) mute listesi ve 10 dk bekleme süresi artık çalışıyor; addaki değişen sayaç yok sayılıyor.
- 2026-12-30: Başarısız servis bağlamı `systemctl status` hata kodu yüzünden yarıda kesiliyordu; bağlam toplayıcılar artık `set -e` kuralından bağımsız.
- 2026-12-30: Paketle kurulumda `/usr/bin/../lib` (= `/usr/lib`) yanlışlıkla kütüphane klasörü sanılıyordu; artık `/usr/lib/ai-sysdoc` kullanılıyor.

## [0.1.0] - 2026-12-30
İlk sürüm.

### Added
- 2026-12-30: GitHub Actions CI: her push ve PR için shellcheck ve testler (Ubuntu + Arch Linux). shellcheck uyarıları temizlendi, `.shellcheckrc` eklendi.
- 2026-12-30: `ai-sysdoc doctor` komutu. Claude ve Codex sürümlerini ve salt okunur bayraklarını servisin PATHi üzerinden kontrol eder. Bayraklar eksikse salt okunur modda ajan başlatılmaz.
- 2026-12-30: Maskeleme genişletildi: IPv4/IPv6, MAC, makine adı, Machine ID, Bearer token. Aynı değer aynı etiketi alır; sürüm numaraları, backtrace, saat ve loopback korunur. `REDACT_NET=0` ile ağ maskelemesi kapatılabilir.
- 2026-12-29: Salt okunur mod ajan izin sistemleriyle zorlanıyor (claude manual + allowedTools/disallowedTools, codex read-only sandbox, opencode edit=deny). Kullanıcının auto/bypass ayarı ezilir.
- 2026-12-29: SI_USER kodlu SEGV/BUS/ILL/FPE çökmeleri bildirimde ve prompt içinde "elle gönderilmiş sinyal" olarak etiketleniyor (ABRT hariç).
- 2026-12-29: İlk manuel test: kurulum, crash context, maskeleme ve unit bağlamı çalıştı.
- 2026-12-29: Proje iskeleti, CLI taslağı, watcher servisi, skill, PKGBUILD, plan/todo/handoff dosyaları.

### Fixed
- 2026-12-30: `user@1000.service` gibi systemd birimleri artık e-posta sanılıp maskelenmiyor; "secret exchange" gibi düz metin bozulmuyor.
- 2026-12-30: Çökme dosyası kopyaları artık otomatik siliniyor: ajan nasıl kapanırsa kapansın olay klasörü temizleniyor, sahipsiz kalanlar bir sonraki olayda süpürülüyor. Eski 7 günlük bekleme kaldırıldı.
- 2026-12-29: Backtrace bölümündeki tekrarlanan coredumpctl info başlığı kırpıldı, gdb debuginfod sorusu kapatıldı.
- 2026-12-29: systemd StateDirectory= kaldırıldı; çalışma klasörü yanlışlıkla ~/.config/ai-sysdoc/work oluyordu. Eski sembolik link otomatik kaldırılıyor.
- 2026-12-29: Terminal artık masaüstü varsayılanından seçiliyor (KDE: konsole); ajan $HOME yerine ~/.local/state/ai-sysdoc/work içinde çalışıyor.
- 2026-12-29: Aynı çökme için çift bildirim giderildi; ajan servis dışında (systemd-run) başlatılıyor.
- 2026-12-29: Geçici prompt dosyası (/tmp/ai-sysdoc.*.md) artık okunur okunmaz siliniyor; hata durumlarında da temizleniyor.

[Unreleased]: https://github.com/aomogol/ai-sysdoc/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/aomogol/ai-sysdoc/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/aomogol/ai-sysdoc/releases/tag/v0.1.0

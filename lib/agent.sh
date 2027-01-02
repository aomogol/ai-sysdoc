# Ajan başlatıcı
SKILL_HINT="sysdoc-diagnose skill'ini kullan."

build_prompt() {
  local ctx=$1 rule="Önce teşhis et ve düzeltmeyi açıkla; kullanıcı onaylarsa aynı oturumda kendin uygula, kullanıcıya kopyala-yapıştır komutu verme. Root gereken komutları sudo yerine pkexec ile çalıştır (kullanıcı grafik pencerede onaylar). Değiştirdiğin her dosyanın önce bir yedeğini al (dosya.ai-sysdoc.bak). Disk, bölüm, yeniden başlatma ve git geçmişi işlemleri yasak; gerekirse kullanıcıya öner."
  [[ $MODE == readonly ]] && rule="SALT OKUNUR MOD: hiçbir dosyayı değiştirme, sadece teşhis ve öneri sun."
  printf '%s\nÇalışma klasörün: %s. Geçici dosyaları yalnızca bu klasöre yaz, $HOME altına dosya oluşturma.\nAşağıdaki Linux hata bağlamını incele, kök nedeni bul, çözüm öner ve gerekiyorsa upstream bug raporu taslağı hazırla. %s\nYanıtının en sonuna tek satır yaz: "ÖZET: <kök neden> - <çözüm>" (kişisel veri ve dosya yolu içermesin).\n\n%s\n' "$SKILL_HINT" "${SCRATCH:-$WORK_DIR}" "$rule" "$ctx"
}

# Varsayılan terminali masaüstü ayarlarından bul. Çıktı: komut + "çalıştır" ayırıcısı.
detect_terminal() {
  local t=""
  if [[ $TERMINAL != auto ]]; then t=$TERMINAL
  elif command -v xdg-terminal-exec >/dev/null; then echo "xdg-terminal-exec"; return
  elif [[ ${XDG_CURRENT_DESKTOP:-} == *KDE* ]]; then
    t=$(kreadconfig6 --file kdeglobals --group General --key TerminalApplication 2>/dev/null \
        || kreadconfig5 --file kdeglobals --group General --key TerminalApplication 2>/dev/null)
    t=${t:-konsole}
  elif [[ ${XDG_CURRENT_DESKTOP:-} == *GNOME* ]] && command -v gsettings >/dev/null; then
    t=$(gsettings get org.gnome.desktop.default-applications.terminal exec 2>/dev/null | tr -d "'")
  fi
  [[ -z $t || ! $(command -v "${t%% *}") ]] && t=""
  if [[ -z $t ]]; then
    for c in konsole gnome-terminal kitty alacritty foot wezterm xterm; do
      command -v "$c" >/dev/null && { t=$c; break; }
    done
  fi
  [[ -z $t ]] && return
  case "${t##*/}" in
    gnome-terminal|kgx|ptyxis) echo "$t --" ;;
    wezterm) echo "$t start --" ;;
    *) echo "$t -e" ;;
  esac
}

# Ajan çalışma alanı: $HOME'u kirletmemek için sabit, tek bir klasör (XDG state).
WORK_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/ai-sysdoc/work"
# Her olay klasöründe .lock dosyası var; ajanı çalıştıran kabuk bu kilidi açık tutar.
# Kilit boştaysa klasör sahipsizdir (ajan kapandı, pencere çöktü, oturum düştü) ve silinir.
# Yeni oluşturulup henüz kilitlenmemiş klasörleri korumak için 2 dakikadan genç olanlara dokunulmaz.
sweep_scratch() {
  local d
  for d in "$WORK_DIR"/scratch/*/; do
    [[ -d $d ]] || continue
    if [[ -f $d.lock ]]; then
      flock -n "$d.lock" true 2>/dev/null || continue
      [[ -n $(find "$d.lock" -mmin -2 2>/dev/null) ]] && continue
    fi
    rm -rf -- "$d"
  done
}

prepare_workdir() {
  local base="${WORK_DIR%/work}"
  # Eski sürümün (systemd StateDirectory) bıraktığı ~/.config yönlendirmesini kaldır
  [[ -L $base ]] && rm -f "$base"
  mkdir -p "$WORK_DIR/scratch" && chmod 700 "$WORK_DIR/scratch"
  sweep_scratch
  local id; id="$(date +%Y%m%d-%H%M%S)-$$"
  mkdir -m 700 "$WORK_DIR/scratch/$id"; : >"$WORK_DIR/scratch/$id/.lock"
  echo "$WORK_DIR/scratch/$id"
}

# Salt okunur modda ajan, kendi izin sistemiyle kısıtlanır; prompt kuralına güvenilmez.
# Yalnızca okuyan teşhis komutları onaysız çalışır, geri kalan her kabuk komutu onay ister.
CLAUDE_RO_ALLOW=(Read Grep Glob WebSearch WebFetch
  "Bash(coredumpctl info:*)" "Bash(coredumpctl list:*)" "Bash(journalctl:*)" "Bash(systemctl status:*)"
  "Bash(systemctl --user status:*)" "Bash(pacman -Q:*)" "Bash(dpkg -S:*)" "Bash(dpkg -l:*)"
  "Bash(rpm -q:*)" "Bash(uname:*)" "Bash(ldd:*)" "Bash(file:*)" "Bash(readelf:*)" "Bash(objdump:*)")
# Her modda kesin yasak: geri dönüşü olmayan ya da sistemi bozabilecek komutlar.
# Bunların dışındaki her komut ve düzenleme onay ister (--permission-mode manual).
# Root gereken düzeltmeler pkexec ile çalışır: kullanıcı grafik parola penceresinde onaylar.
# Not: Claude "Bash(x:*)" önek eşleşmesidir; "rm -rf /" gibi yollar önek olursa
# "/home/..." da eşleşirdi, bu yüzden onlar tam eşleşme olarak yazıldı.
CLAUDE_DANGER=("Bash(sudo:*)" "Bash(su:*)" "Bash(doas:*)" "Bash(run0:*)"
  "Bash(dd:*)" "Bash(mkfs:*)" "Bash(mkfs.ext4:*)" "Bash(mkfs.btrfs:*)" "Bash(mkfs.xfs:*)" "Bash(mkfs.vfat:*)"
  "Bash(mkswap:*)" "Bash(wipefs:*)" "Bash(fdisk:*)" "Bash(sfdisk:*)" "Bash(cfdisk:*)" "Bash(gdisk:*)" "Bash(sgdisk:*)"
  "Bash(parted:*)" "Bash(shred:*)" "Bash(blkdiscard:*)" "Bash(cryptsetup:*)"
  "Bash(pkexec dd:*)" "Bash(pkexec mkfs:*)" "Bash(pkexec wipefs:*)" "Bash(pkexec fdisk:*)" "Bash(pkexec parted:*)"
  "Bash(pkexec shred:*)" "Bash(pkexec cryptsetup:*)" "Bash(pkexec rm:*)" "Bash(pkexec chmod:*)" "Bash(pkexec chown:*)"
  "Bash(pkexec bash:*)" "Bash(pkexec sh:*)" "Bash(pkexec su:*)"
  "Bash(rm -rf /)" "Bash(rm -rf /*)" "Bash(rm -rf ~)" "Bash(rm -rf ~/)" "Bash(rm -rf ~/*)" "Bash(rm -fr /)" "Bash(rm -fr ~)"
  "Bash(rm -r /)" "Bash(rm -r ~)" "Bash(rm -rf /home)" "Bash(rm -rf /etc)" "Bash(rm -rf /usr)" "Bash(rm --no-preserve-root:*)"
  "Bash(chmod -R 777 /)" "Bash(chown -R root /)"
  "Bash(shutdown:*)" "Bash(reboot:*)" "Bash(poweroff:*)" "Bash(halt:*)"
  "Bash(systemctl reboot:*)" "Bash(systemctl poweroff:*)" "Bash(systemctl halt:*)" "Bash(systemctl kexec:*)"
  "Bash(systemctl isolate:*)" "Bash(systemctl rescue:*)" "Bash(systemctl emergency:*)" "Bash(systemctl soft-reboot:*)"
  "Bash(git push:*)" "Bash(git commit:*)" "Bash(git reset:*)" "Bash(git clean:*)" "Bash(git filter-branch:*)"
  "Bash(git filter-repo:*)" "Bash(git -C:*)" "Bash(git --git-dir:*)" "Bash(git -c:*)")
# Salt okunur mod = teşhis ve doğrulama testleri serbest (onayla), kalıcı değişiklik yok.
# Tehlikeli komutlara ek olarak yasak olanlar:
#  - dosya düzenleme araçları
#  - root ile her şey (pkexec): sistem geneline kalıcı dokunur
#  - paket kurma/kaldırma/güncelleme (root'suz denemeler zaten başarısız olur,
#    ama kullanıcı paket yöneticileri de var: pip, npm -g, cargo, flatpak)
#  - kalıcı servis değişikliği: enable/disable/mask/edit/set-default
#    (start/stop/restart geçicidir, onayla serbest)
#  - git depo yazma işlemleri
# Yorumlayıcılar (python, perl…) yasak değil, onay ister: teşhiste sık gerekir.
# Sorgular (pacman -Si/-Qi, apt show, systemctl status) serbesttir: Claude'un
# "x:*" kuralı kelime sınırıyla eşleşir, "pacman -S:*" -Si'yi kapsamaz.
CLAUDE_RO_DENY=(Edit Write NotebookEdit "${CLAUDE_DANGER[@]}" "Bash(pkexec:*)"
  "Bash(pacman -S:*)" "Bash(pacman -Sy:*)" "Bash(pacman -Syu:*)" "Bash(pacman -Syyu:*)" "Bash(pacman -Su:*)"
  "Bash(pacman -R:*)" "Bash(pacman -Rs:*)" "Bash(pacman -Rns:*)" "Bash(pacman -Rdd:*)" "Bash(pacman -U:*)"
  "Bash(yay:*)" "Bash(paru:*)"
  "Bash(apt install:*)" "Bash(apt remove:*)" "Bash(apt purge:*)" "Bash(apt upgrade:*)" "Bash(apt full-upgrade:*)" "Bash(apt autoremove:*)"
  "Bash(apt-get install:*)" "Bash(apt-get remove:*)" "Bash(apt-get purge:*)" "Bash(apt-get upgrade:*)" "Bash(apt-get dist-upgrade:*)"
  "Bash(dnf install:*)" "Bash(dnf remove:*)" "Bash(dnf upgrade:*)" "Bash(dnf erase:*)" "Bash(zypper install:*)" "Bash(zypper remove:*)"
  "Bash(flatpak install:*)" "Bash(flatpak uninstall:*)" "Bash(flatpak update:*)" "Bash(snap install:*)" "Bash(snap remove:*)"
  "Bash(pip install:*)" "Bash(pip3 install:*)" "Bash(pip uninstall:*)" "Bash(pipx install:*)" "Bash(npm install -g:*)" "Bash(npm i -g:*)" "Bash(cargo install:*)"
  "Bash(systemctl enable:*)" "Bash(systemctl disable:*)" "Bash(systemctl mask:*)" "Bash(systemctl unmask:*)" "Bash(systemctl edit:*)"
  "Bash(systemctl set-default:*)" "Bash(systemctl revert:*)" "Bash(systemctl preset:*)"
  "Bash(systemctl --user enable:*)" "Bash(systemctl --user disable:*)" "Bash(systemctl --user mask:*)" "Bash(systemctl --user unmask:*)"
  "Bash(systemctl --user edit:*)" "Bash(systemctl --user revert:*)"
  "Bash(crontab -e:*)" "Bash(crontab -r:*)" "Bash(chsh:*)" "Bash(passwd:*)" "Bash(usermod:*)"
  "Bash(git merge:*)" "Bash(git rebase:*)" "Bash(git cherry-pick:*)" "Bash(git am:*)" "Bash(git apply:*)"
  "Bash(git tag:*)" "Bash(git checkout:*)" "Bash(git switch:*)" "Bash(git restore:*)" "Bash(git stash:*)")

# auto ve bypassPermissions modlarını kilitler. Bu anahtarlar "kilit" türündedir:
# hangi kaynaktan gelirse gelsin en sıkı değer uygulanır, kullanıcı/proje ayarı
# ya da oturum içinde Shift+Tab ile geri açılamaz. Her iki modda da uygulanır.
CLAUDE_LOCK_SETTINGS='{"permissions":{"disableAutoMode":"disable","disableBypassPermissionsMode":"disable"}}'
# Salt okunur modda ek olarak Claude'un Bash sandbox'ı: kabuk komutları yalnızca
# çalışma klasörüne (ai-sysdoc'un kendi durum klasörü), olay klasörüne (--add-dir)
# ve Claude'un geçici klasörüne yazabilir; onay verilse bile ev dizini ve sistem
# yazılamaz. allowUnsandboxedCommands=false: sandbox dışında yeniden deneme yok.
# failIfUnavailable: sandbox kurulamıyorsa (bwrap/socat yok) korumasız çalışmaz.
CLAUDE_RO_SETTINGS='{"permissions":{"disableAutoMode":"disable","disableBypassPermissionsMode":"disable"},"sandbox":{"enabled":true,"failIfUnavailable":true,"allowUnsandboxedCommands":false}}'

# Salt okunur modda yorumlayıcılar bwrap içinde /dev/null ile örtülür: tam yol,
# bash -c ya da env ile çağrılsalar da çalışmazlar. Kural dosyası ayrıca
# git yazma işlemlerini ve yorumlayıcıları açık bir mesajla reddeder.
RO_INTERPRETERS=(git python python2 python3 pypy pypy3 perl ruby node nodejs deno bun php lua luajit tclsh)
ro_masked_bins() {
  local d n f
  for d in /usr/bin /usr/local/bin /bin "$HOME/.local/bin"; do
    for n in "${RO_INTERPRETERS[@]}"; do
      for f in "$d/$n" "$d/$n".[0-9]*; do
        # bwrap sembolik bağ üstüne bağlayamaz: yalnızca gerçek dosya yolu
        [[ -e $f ]] && readlink -f "$f"
      done
    done
  done | sort -u
}

# Kural klasörünü olay klasöründe kurar: kullanıcının kuralları + ai-sysdoc
# kuralları. ai-sysdoc yapar, böylece ajanın komut satırında depo yolu görünmez.
prepare_codex_rules() { # $1 = olay klasörü
  mkdir -p "$1/.codex-rules" || return 1
  cp -f "$HOME/.codex/rules/"*.rules "$1/.codex-rules/" 2>/dev/null
  cp -f "$LIB_DIR/codex-danger.rules" "$1/.codex-rules/zz-ai-sysdoc-danger.rules" || return 1
  [[ $MODE == readonly ]] || return 0
  cp -f "$LIB_DIR/codex-readonly.rules" "$1/.codex-rules/zz-ai-sysdoc-readonly.rules"
}

# bwrap önekini üretir. Kural klasörü (prepare_codex_rules) ~/.codex/rules
# üstüne salt okunur bağlanır; diskteki ~/.codex/rules değişmez.
# Genel salt okunur bwrap öneki. $1 = yorumlayıcıları ört (yes|no),
# geri kalanlar olay klasörü dışında yazılabilir kalacak yollar.
# BWRAP_EXTRA: yazılabilir bağlardan sonra eklenecek bwrap argümanları (metin).
bwrap_ro_prefix() {
  local mask=$1 f d; shift
  printf '%s' 'bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp'
  for d in "$@"; do [[ -e $d ]] && printf ' --bind %q %q' "$d" "$d"; done
  printf '%s' ' --bind "$scratch" "$scratch"'
  printf '%s' "${BWRAP_EXTRA:-}"
  # Geliştirme deposu boş tmpfs ile örtülür: içerik okunamaz, yazılamaz
  [[ -n ${APP_ROOT:-} ]] && printf ' --tmpfs %q' "$APP_ROOT"
  if [[ $mask == yes ]]; then
    while read -r f; do printf ' --ro-bind /dev/null %q' "$f"; done < <(ro_masked_bins)
  fi
  printf '%s' ' --die-with-parent --new-session '
}

codex_ro_prefix() {
  # Yorumlayıcılar örtülmez: dosya sistemi salt okunur, kalıcı değişiklik zaten olamaz.
  BWRAP_EXTRA=' --ro-bind "$scratch/.codex-rules" "$HOME/.codex/rules"' bwrap_ro_prefix no "$HOME/.codex"
}

# Ajanın dosya düzeni. Ajan her olayda sabit çalışma klasöründe açılır
# (Claude oturum geçmişi ve otomatik hafızası tek proje altında birikir),
# olaya ait dosyalar ise kapanınca silinen olay klasöründedir.
agent_workdir() {
  if declare -F load_profile >/dev/null && load_profile "$AGENT" 2>/dev/null; then
    [[ $PF_WORKDIR == scratch ]] && echo "$WORK_DIR/scratch/<olay>" || echo "$WORK_DIR"; return
  fi
  case "$AGENT" in
    codex) echo "$WORK_DIR/scratch/<olay>  (-C ile)" ;;
    *)     echo "$WORK_DIR" ;;
  esac
}

show_paths() {
  local st="${XDG_STATE_HOME:-$HOME/.local/state}/ai-sysdoc"
  local rt="${XDG_RUNTIME_DIR:-/tmp}/ai-sysdoc"
  local ca="${XDG_CACHE_HOME:-$HOME/.cache}/ai-sysdoc"
  local slug; slug=$(printf '%s' "$WORK_DIR" | sed 's#[^A-Za-z0-9]#-#g')
  cat <<P
Ayarlar
  yapılandırma      $CONFIG
  sessize alınanlar ${MUTE_FILE:-${CONFIG%/*}/mute}

Ajan ($AGENT, MODE=$MODE)
  açıldığı klasör   $(agent_workdir)
  olay klasörü      $WORK_DIR/scratch/<tarih-saat-pid>/   (700; ajan kapanınca silinir)
  prompt dosyası    /tmp/ai-sysdoc.XXXXXX.md   (okunur okunmaz silinir)
P
  [[ $AGENT == claude ]] && cat <<P
  Claude geçmişi    $HOME/.claude/projects/$slug/   (Claude'a ait; ai-sysdoc silmez)
  Claude onayları   $WORK_DIR/.claude/settings.local.json   (her açılışta sıfırlanır)
P
  [[ $AGENT == codex ]] && cat <<P
  Codex geçmişi     $HOME/.codex/sessions/   (Codex'e ait; ai-sysdoc silmez)
P
  cat <<P

Durum ve önbellek
  durum             $st/
  olay geçmişi      ${HISTORY_FILE:-$st/history.tsv}   (HISTORY=0 kapatır; ai-sysdoc history)
  servis damgaları  $rt/unit-stamps/   (oturum kapanınca silinir)
  önbellek          $ca/
P
}

# Claude "bir daha sorma" onaylarını çalışma klasörünün .claude/settings.local.json
# dosyasına yazar ve sonraki olaylarda uygular. Salt okunur garantinin olaydan
# olaya gevşememesi için her açılıştan önce silinir.
reset_claude_local_settings() {
  rm -f -- "$WORK_DIR/.claude/settings.local.json"
}

# Ajan komutunu üretir. $p prompt, $scratch olay klasörü (alt kabukta tanımlı).
agent_command() {
  local ro=0; [[ $MODE == readonly ]] && ro=1
  # Kullanıcı profili varsa yerleşik tanımın önüne geçer
  if declare -F profile_file >/dev/null && [[ -n $(profile_file "$AGENT") ]]; then
    profile_command; return
  fi
  case "$AGENT" in
    claude)
      if ((ro)); then
        # manual: listede olmayan her araç onay ister; auto/bypass ayarı ezilir
        printf '%s' 'claude --permission-mode manual --add-dir "$scratch"'
        printf ' --settings %q' "$CLAUDE_RO_SETTINGS"
        printf ' --allowedTools'; printf ' %q' "${CLAUDE_RO_ALLOW[@]}"
        printf ' --disallowedTools'; printf ' %q' "${CLAUDE_RO_DENY[@]}"
        # Geliştirme deposu: okuma ve arama da yasak (yazma zaten yasak)
        if [[ -n ${APP_ROOT:-} ]]; then
          local t; for t in Read Grep Glob Edit Write; do printf ' %q' "$t(/${APP_ROOT}/**)"; done
        fi
        printf '%s' ' -- "$p"'
      else
        # onaylı düzeltme: her adım onay ister, yalnızca tehlikeli komutlar yasak
        printf '%s' 'claude --permission-mode manual --add-dir "$scratch"'
        printf ' --settings %q' "$CLAUDE_LOCK_SETTINGS"
        printf ' --allowedTools'; printf ' %q' "${CLAUDE_RO_ALLOW[@]}"
        printf ' --disallowedTools'; printf ' %q' "${CLAUDE_DANGER[@]}"
        printf '%s' ' -- "$p"'
      fi ;;
    codex)
      # Codex'te oturum başına mod kilidi yok (requirements.toml sistem geneli).
      # Salt okunur modda dosya sistemi bubblewrap ile salt okunur bağlanır:
      # oturum içinde "full access"e geçilse bile yalnızca olay klasörü ve
      # ~/.codex yazılabilir kalır. --no-daemon şart: yoksa arayüz bwrap dışındaki
      # ortak app-server'a (/tmp/codex-daemon-*) bağlanır ve komutlar kilit dışında çalışır.
      # Salt okunur güvence bubblewrap'ta: Codex'in kendi read-only sandbox'ı olay
      # klasörünü de kapattığı için workspace-write kullanılır (yalnızca -C klasörü yazılabilir).
      if ((ro)); then codex_ro_prefix; printf '%s' 'codex --no-daemon --sandbox workspace-write --ask-for-approval on-request -C "$scratch" "$p"'
      # Onaylı düzeltme: Codex'in workspace-write korumasıyla; olay klasörü dışına yazmak
      # ve ağ onay ister. Tehlikeli komut kuralları bwrap ile yalnızca ~/.codex/rules
      # üstüne bağlanır (dosya sistemi yazılabilir kalır). bwrap yoksa kurallar olmadan açılır.
      else
        if command -v bwrap >/dev/null; then
          printf '%s' 'bwrap --bind / / --dev /dev --proc /proc --ro-bind "$scratch/.codex-rules" "$HOME/.codex/rules" --die-with-parent --new-session '
        fi
        printf '%s' 'codex --no-daemon --sandbox workspace-write --ask-for-approval on-request -C "$scratch" "$p"'
      fi ;;
    opencode)
      # opencode izinleri yapılandırma ile verilir: düzenleme ve kabuk her zaman onay ister
      if ((ro)); then printf '%s' 'OPENCODE_CONFIG_CONTENT='\''{"permission":{"edit":"deny","bash":"ask","webfetch":"allow"}}'\'' opencode run "$p"'
      else printf '%s' 'opencode run "$p"'; fi ;;
    ollama)
      # ollama araç çalıştırmaz, yapısı gereği salt okunur
      printf '%s' "ollama run ${OLLAMA_MODEL:-qwen2.5-coder} \"\$p\"; read -rp 'Enter...'" ;;
    *) return 1 ;;
  esac
}

run_agent() {
  local run
  local rc=0; run=$(agent_command) || rc=$?
  if ((rc == 2)); then
    local msg="$AGENT profili salt okunur modu desteklemiyor (READONLY=none); ajan başlatılmadı. MODE=assist kullanın."
    echo "$msg" >&2; notify-send -a ai-sysdoc -u critical "ai-sysdoc" "$msg" 2>/dev/null || true; return 1
  elif ((rc)); then echo "Bilinmeyen ajan ya da geçersiz profil: $AGENT (ai-sysdoc agents)" >&2; return 1; fi
  # Salt okunur modun dayandığı bayraklar bu ajan sürümünde yoksa ajanı kısıtlamasız başlatma
  if [[ $MODE == readonly ]] && declare -F readonly_flags_ok >/dev/null && ! readonly_flags_ok; then
    local msg="$AGENT sürümü salt okunur bayraklarını desteklemiyor; ajan başlatılmadı. Ayrıntı: ai-sysdoc doctor"
    echo "$msg" >&2; notify-send -a ai-sysdoc -u critical "ai-sysdoc" "$msg" 2>/dev/null || true
    return 1
  fi
  SCRATCH=$(prepare_workdir); cd "$WORK_DIR" || return 1
  [[ $AGENT == claude ]] && reset_claude_local_settings
  if [[ $AGENT == codex ]]; then
    prepare_codex_rules "$SCRATCH" || { echo "Codex kural dosyası kurulamadı" >&2; return 1; }
  fi
  local f; f=$(mktemp --suffix=.md /tmp/ai-sysdoc.XXXXXX)
  build_prompt "$1" >"$f"
  # Prompt okunur okunmaz dosya silinir; ajan ne kadar açık kalırsa kalsın /tmp'de iz kalmaz.
  # Ajan nasıl kapanırsa kapansın (çıkış, pencere kapatma/HUP, Ctrl+C) olay klasörü silinir:
  # içinde çökme dosyası kopyaları olabilir, onlar parola ve oturum verisi taşıyabilir.
  local qs; qs=$(printf %q "$SCRATCH")
  local cmd
  cmd="umask 077; p=\$(cat '$f'); rm -f '$f'; scratch=$qs
exec 9<\"\$scratch/.lock\"; flock 9; trap 'rm -rf -- \"\$scratch\"' EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
$run$( [[ -n ${HIST_KIND:-} ]] && history_ask_snippet "$HIST_KIND" "$HIST_KEY" "${HIST_DETAIL:-}"); :"
  if [[ -t 1 ]]; then bash -c "$cmd"
  else
    local term; term=$(detect_terminal)
    if [[ -z $term ]]; then echo "Terminal bulunamadı" >&2; rm -f "$f"; return 1; fi
    # shellcheck disable=SC2086
    $term bash -c "$cmd" || { rm -f "$f"; rm -rf -- "$SCRATCH"; return 1; }
  fi
  # Terminal hemen dönebilir (gnome-terminal); klasörü burada değil, kilit boşalınca süpürücü siler.
}

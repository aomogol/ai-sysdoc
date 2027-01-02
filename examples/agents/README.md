# Ajan profilleri

Listede olmayan bir aracı kullanmak için bu klasördeki bir dosyayı
`~/.config/ai-sysdoc/agents/<ad>.conf` olarak kopyalayın ve yapılandırmada
`AGENT=<ad>` yazın. `ai-sysdoc agents` tanımlı ajanları, `ai-sysdoc doctor`
profil hatalarını gösterir.

| Anahtar | Değer | Açıklama |
|---|---|---|
| `CMD` | komut | Salt okunur modda çalışacak komut |
| `ASSIST_CMD` | komut | `MODE=assist` için (yoksa `CMD`) |
| `READONLY` | `bwrap` \| `none` | `bwrap`: dosya sistemi salt okunur, yalnızca olay klasörü ve `RW_PATHS` yazılabilir. `none`: readonly modda açılmaz |
| `WORKDIR` | `scratch` \| `work` | Ajanın açıldığı klasör |
| `RW_PATHS` | `~/.a:~/.b` | Ajanın kendi ayar/önbellek klasörleri |
| `MASK_INTERPRETERS` | `no` (varsayılan) \| `yes` | git, python, node… bwrap içinde örtülsün mü. Dosya sistemi zaten salt okunur olduğu için genelde gerekmez; ajan kendisi python/node ise `yes` yapmayın |

Yer tutucular: `{prompt}` prompt metni, `{prompt_file}` prompt dosyası, `{scratch}` olay klasörü.

Dosya çalıştırılmaz, yalnızca `ANAHTAR=değer` satırları okunur. Aynı adla
yerleşik bir ajan (claude, codex, opencode, ollama) varsa profil onun yerine geçer.

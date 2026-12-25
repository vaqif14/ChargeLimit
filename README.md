# ChargeLimit

Mac-ın batareya menyusuna şarj limiti slider-i əlavə edir (Energy Mode altında). Öz ikonu yoxdur.

macOS sistem menyusuna sətir əlavə etməyə icazə vermir. Ona görə menyu açılanda onun üstündə eyni məzmunlu
panel görünür; Apple sətirləri Accessibility ilə əsl menyudakı sətirlərə ötürülür.

- **İkon:** şarj gedəndə ildırım, adapter qoşulu olub şarj getməyəndə plug.

- **80, 85, 100%:** limiti macOS saxlayır, app bağlı olanda da işləyir.
- **60, 70%:** macOS bunları qəbul etmir. Root helper limitdə adapteri kəsir, 5% aşağıda qoşur.
  Mac bu vaxt batareyadan işləyir, batareya daim boşalıb-dolur.
  Mac yatanda və qapaq bağlı olanda adapter qoşulu qalır, onda batareya 80%-ə qədər dola bilər.
- Menyu üzərində sağ klik: login-də açılma və çıxış.
- Tələb: Apple silicon, macOS 26.4+, Accessibility icazəsi (menyunun yerini tapmaq üçün).

## Quraşdırma

    scripts/build.sh                      # dist/ChargeLimit.app
    sudo scripts/install-app.sh           # sistem hissəsi kimi, Apps siyahısında görünmür
    sudo scripts/install-helper.sh        # yalnız 60/70% üçün
    sudo scripts/uninstall-helper.sh      # helper-i silir, adapteri qoşur
    sudo scripts/uninstall-app.sh         # sistem hissəsini silir, limit qalır

Test: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`
Terminaldan: `ChargeLimit.app/Contents/MacOS/ChargeLimit --status | --set 80 | --pause`

## Təhlükəsizlik

Helper istifadəçidən yalnız `/Library/Application Support/ChargeLimit/target` faylını oxuyur: qovluq root-a
məxsusdur, `060` və `070`-dən başqa hər şey "söndürülüb" sayılır, symlink rədd edilir. Yalnız `CHIE` SMC açarını
`00` və ya `08` edir. Dayananda, səhvdə və yuxudan əvvəl adapteri geri qoşur.

`PowerUI.framework` və `CHIE` Apple-ın sənədləşdirmədiyi interfeyslərdir, macOS yeniləməsi onları dəyişə bilər.

# UnboundOS

**Мобильная ОС на чистом Mainline Linux 6.12 LTS + Rust с собственной AMOLED dot-matrix Wayland-оболочкой.**
Без Android LXC, без Waydroid, без `libhybris` и без проприетарных `.ko`-модулей. Основное устройство — **Honor Play (`COR-L29`, Kirin 970)**; заложен шаблон для переноса на другие смартфоны (`ports/oneplus-template/`).

[English](README.md) · [Установка (RU)](docs/INSTALL.md) · [Install (EN)](docs/INSTALL.en.md) · [Статус](docs/STATUS.md) · [Changelog](CHANGELOG.md)

![UnboundOS — Главный экран, Шторка, Настройки, Файлы и Браузер на Honor Play COR-L29](docs/screens/hero.png)

## О проекте

UnboundOS запускает настоящее ядро Linux 6.12 LTS с собственными Rust-драйверами и лёгкой Wayland-оболочкой на Qt 6 (`naomi-shell` + `naomid`) прямо на железе смартфона. Все экраны — рабочий стол, шторка, настройки, галерея, файловый менеджер и браузер — приведены к единому стилю `#000000` AMOLED dot-matrix.

### Ключевые особенности

- **Чистый Mainline 6.12 + Rust**: 10 Rust-модулей ядра (`cor_mainline_rs`, `cor_hi1102_rs`, `cor_vibrator_rs`, `cor_nfc_rs`, `cor_dss_rs`, `cor_otg_rs`, `cor_fp_rs`, `cor_sensorhub_rs`, `cor_hi6403_rs`, `cor_vdec_rs`) и zero-dependency Rust-демоны (`cor-hi1102-fw`, `cor-hi1102-wifi`, `cor-hi1102-wland`, `cor-hi1102-btd`, `cor-mtpd`, `cor-nfcd`, `cor-sensorhubd`, `cor-fpd`, `cor-i2cprobe`, `naomi-hwkeys`).
- **Единый AMOLED dot-matrix стиль**: `100%` токенов `Theme.*` + `DotIcon` во всех 57 корневых QML-файлах (`0` Material Symbols, `0` случайных hex-цветов), плюс единая тёмная GTK3/4 тема (`#000000` / `#0c0c0a` / `#161614` / `#ece9e3` / `#d8b25a`) для `Portfolio` (Файлы) и `Epiphany` (Unbound Web).
- **Глобальный C++ `GestureRouter` уровня композитора**: фильтр событий на `QQuickWindow` перехватывает свайпы «назад» с краёв, верхнюю шторку, нижнюю полосу (Домой / Recents / переключение приложений) и мультитач (2/3 пальца) *до того*, как их заберут Wayland-окна (`Portfolio`, `Epiphany`) или QML `Flickable`.
- **Настраиваемая оболочка (`Настройки → Экран`)**:
  - **Раздельная шторка** (`splitShade`): единая или слева уведомления / справа быстрые настройки.
  - **Менеджер открытых приложений** (`recentsEnabled`): опциональный Recents и быстрое переключение по нижней полоске.
  - **Меню всех приложений** (`appDrawerEnabled`): опциональный App Drawer по свайпу вверх на главном экране.
  - Также: экран блокировки свайпом, иммерсивная полоса жестов, панель задач в приложениях, эко-режим, масштаб шрифта, хаптик и скриншот тремя пальцами.
- **Стабилизация GPU Panfrost (фикс жёлтых полос)**: ограничение `gpufreq/max_freq = 415 МГц` (на Kirin 970 используется dummy regulator), `GSK_RENDERER=cairo` для GTK4 Wayland-клиентов (`Files`/`Web`), `PAN_MESA_DEBUG=nocrc,noafbc`, `Shape.GeometryRenderer` и clamp UV в `edgeblur.frag` — всплеск Panfrost `js fault` снижен с `+31` за прогон до `0` на всех 6 экранах.

## Скриншоты (живые `1080×2340` с Honor Play `COR-L29`)

<details open>
<summary><b>Все живые экраны</b></summary>

| Главный экран | Шторка | Настройки |
|:---:|:---:|:---:|
| ![Главный экран](docs/screens/home.png) | ![Шторка](docs/screens/quickshade.png) | ![Настройки](docs/screens/settings.png) |

| Галерея | Файлы (`Portfolio`) | Браузер (`Unbound Web`) |
|:---:|:---:|:---:|
| ![Галерея](docs/screens/gallery.png) | ![Файлы](docs/screens/files.png) | ![Браузер](docs/screens/web.png) |

</details>

## Что работает и что пока НЕ работает (`COR-L29`, Mainline 6.12 `v45 #54`)

| Работает вживую | Частично / Пока не работает |
|---|---|
| Чистый Mainline Linux 6.12 LTS + Rust (`8/8` ядер, `3.4 ГБ` RAM, `512 МБ` `zstd` zram swap) | **Камеры**: закрытый аппаратный блокер — CSI2 заведён через защищённый `HISP160` (`use_secisp=1`, подписанный `isp_fw.elf`) |
| CPUFreq (`cor_cpufreq` LITTLE/BIG) + Mali-G72 `panfrost` + лимит `gpufreq` `415 МГц` | **Сотовая связь / звонки / SMS / мобильный интернет**: закрытый аппаратный блокер — модем Balong LTE требует Huawei TEE (`tzdriver`/`teecd`) |
| `simpledrm` `1080×2340` @ `60 Гц`, подсветка PWM (`cor_blpwm`), тач FT8719 (SPI), кнопки питания и громкости | **Внутренний звук и микрофон (ЧАСТИЧНО)**: ядро ALSA (`k6.12.0`), USB Audio и `UHID` включены; Hi6403 SSI / `TAS2560` SmartPA и SLIMbus/ASP DMA в работе |
| **Сон/пробуждение DSS v410 и VSYNC IRQ** (`cor_dss_rs`): DCS/ULPS sleep/wake и VSYNC IRQ 277 (`seq=14`) проверены *(доработка маски IRQ в планах)* | **GNSS / GPS (ЧАСТИЧНО — транспорт)**: Hi1102 BFGX возвращает `SYS_INF_GNSS_INIT` в `/run/cor-gnss.sock`; закрытый бинарный протокол GNSS-ME (PVT/NMEA) ещё не декодирован |
| **Вибромотор / хаптик** (`cor_vibrator_rs`, Hi6421V600 LDO17, `/sys/class/leds/vibrator/*`, авто-стоп 35 мс) | **Распознавание отпечатков**: питание, IRQ и ID чипа работают; регистрация/сравнение в `libfprint` — следующий шаг |
| **NFC (NXP PN551)** (`cor_nfc_rs` + `cor-nfcd` на `/dev/i2c-1` `0x28`: `CORE_RESET` NCI v1.1, `CORE_INIT`, `RF_DISCOVER`) | **Аппаратное декодирование кадров VPU**: питание и сброс работают; отправка дескрипторов H.264/HEVC в `VDH500` — следующий шаг |
| **Физические датчики через SensorHub** (`cor_sensorhub_rs` + `cor-sensorhubd` `TAG_I2C`): `LSM6DS3` (аксел/гиро), `RPR531` (ALS/приближение), `AKM09918` (магнетометр) | **Банковские и закрытые Android-приложения** (Android-среды нет принципиально) |
| **USB MTP + RNDIS composite** (`cor-mtpd` FunctionFS v2, одновременно `UnboundOS Internal` WPD и `192.168.2.15:23`) | |
| **USB OTG-хост + Type-C PD** (`cor_otg_rs` + `hi6523` 5В boost + `RT1711H @0x4e`, USB 2.0 и USB 3.1 `xhci-hcd` с автовозвратом) | |
| **Сканер отпечатков (`FPC1023`)** (`cor_fp_rs` LDO34 2.8В + IRQ 61 + ID `[0x06, 0x12]` через `TAG_SPI`) | |
| **Питание и сброс VPU (`vdec_hivna`)** (`cor_vdec_rs`: BL31 SMC + `HiVDHV500R002`/`HiSCDV300`, `rst_ok=0xff`) | |
| Hi1102 Wi-Fi STA (скан 2.4/5 ГГц, WPA2-PSK CCMP, `udhcpc` DHCP, DNS, HTTP) | |
| Hi1102 Bluetooth 4.2 + BLE через `/dev/vhci` (`hci0`, BlueZ 5.82, работает одновременно с Wi-Fi) | |
| Единый `naomi-shell` (Главный, Шторка, Настройки, Галерея, AppDrawer, Recents, Split/Float) + глобальный C++ `GestureRouter` | |
| GTK4 Wayland-приложения в тёмной AMOLED-теме: **Файлы** (`Portfolio`) и **Браузер** (`Epiphany` + `Unbound Web`) | |
| Аппаратный RTC, PMIC батарея/зарядка, термозоны | |

## Архитектура

```
┌──────────────────────────────────────────────────────────┐
│  Qt 6 Wayland оболочка (`naomi-shell`) + GestureRouter   │
│  Главный · Шторка · Настройки · Галерея · Drawer/Recents │
│  Wayland-программы: Файлы (Portfolio) · Web (Epiphany)   │
├──────────────────────────────────────────────────────────┤
│  Службы: `naomid` · BlueZ 5.82 · `naomi-hwkeys`          │
│  Rust-демоны: hi1102-{fw,wifi,wland,btd} · mtpd · nfcd   │
│               sensorhubd · fpd · i2cprobe                │
├──────────────────────────────────────────────────────────┤
│  Mainline Linux 6.12 LTS + 10 Rust-модулей ядра          │
│  (`cor_mainline_rs`, `cor_hi1102_rs`, `cor_vibrator_rs`, │
│   `cor_nfc_rs`, `cor_dss_rs`, `cor_otg_rs`, `cor_fp_rs`, │
│   `cor_sensorhub_rs`, `cor_hi6403_rs`, `cor_vdec_rs`)    │
└──────────────────────────────────────────────────────────┘
```

## Сборка (Mainline ARM64)

```bash
cmake -S shell -B build-arm64 -G Ninja \
  -DNAOMI_MAINLINE=ON \
  -DNAOMI_CAMERA=OFF \
  -DNAOMI_VIDEO=OFF \
  -DCMAKE_CXX_FLAGS="-DNAOMI_DEVICE_COR_L29"

cmake --build build-arm64 --target naomi-shell naomid naomi-shell-qml -j$(nproc)
```

При запуске базовый `rootfs.img` монтируется строго **только для чтения** (`ro,noload,loop`), все изменения живут в отдельном overlay (`/mnt/ml`).

## Портируемость

Параметры конкретных устройств вынесены в `ports/`:
- `ports/honor-play-cor-l29/` — активный порт Honor Play (`COR-L29`, Kirin 970).
- `ports/oneplus-template/` — шаблон для будущих портов на OnePlus.

## Безопасность

- Экспериментальная сборка. Разблокировка загрузчика и прошивка стирают данные.
- Не храните важные данные и не используйте систему для экстренных вызовов (модем пока не поддерживается на Mainline).

## Лицензия

[MIT](LICENSE). Шрифты, патчи ядра и сторонние заголовки сохраняют свои лицензии ([THIRD-PARTY.md](THIRD-PARTY.md)).

# UnboundOS

**Мобильная ОС на чистом Mainline Linux 6.12 LTS + Rust с собственной AMOLED dot-matrix Wayland-оболочкой.**
Без Android LXC, без Waydroid, без `libhybris` и без проприетарных `.ko`-модулей. Основное устройство — **Honor Play (`COR-L29`, Kirin 970)**; заложен шаблон для переноса на другие смартфоны (`ports/oneplus-template/`).

[English](README.md) · [Установка (RU)](docs/INSTALL.md) · [Install (EN)](docs/INSTALL.en.md) · [Статус](docs/STATUS.md) · [Changelog](CHANGELOG.md)

![UnboundOS — Главный экран, Шторка, Настройки, Файлы и Браузер на Honor Play COR-L29](docs/screens/hero.png)

## О проекте

UnboundOS запускает настоящее ядро Linux 6.12 LTS с собственными Rust-драйверами и лёгкой Wayland-оболочкой на Qt 6 (`naomi-shell` + `naomid`) прямо на железе смартфона. Все экраны — рабочий стол, шторка, настройки, галерея, файловый менеджер и браузер — приведены к единому стилю `#000000` AMOLED dot-matrix.

### Ключевые особенности

- **Чистый Mainline 6.12 + Rust**: `cor_mainline_rs`, `cor_hi1102_rs`, `cor-hi1102-fw`, `cor-hi1102-wifi`, `cor-hi1102-wland`, `cor-hi1102-btd`, `naomi-hwkeys`.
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

## Что работает и что пока НЕ работает (`COR-L29`, Mainline 6.12)

| Работает вживую | Пока не работает / отключено |
|---|---|
| Чистый Mainline Linux 6.12 LTS + Rust (`8/8` ядер, `3.4 ГБ` RAM, `512 МБ` `zstd` zram swap) | **Камеры**: нет mainline-драйвера Kirin 970 ISP |
| CPUFreq (`cor_cpufreq` LITTLE/BIG) + Mali-G72 `panfrost` + лимит `gpufreq` `415 МГц` | **Сотовая связь / звонки / SMS / мобильный интернет**: нет mainline-драйвера модема Balong LTE |
| `simpledrm` `1080×2340` @ `60 Гц`, подсветка PWM (`cor_blpwm`), тач FT8719 (SPI), кнопки питания и громкости | **Звук, микрофон и вибромотор**: намеренно отключены (`# CONFIG_SOUND is not set`, `NAOMI_NO_AUDIO=1`); Hi6403/SLIMbus ещё не портированы |
| Hi1102 Wi-Fi STA (скан 2.4/5 ГГц, WPA2-PSK CCMP, `udhcpc` DHCP, DNS, HTTP) | **Сканер отпечатков**: нет mainline-драйвера |
| Hi1102 Bluetooth 4.2 + BLE через `/dev/vhci` (`hci0`, BlueZ 5.82, работает одновременно с Wi-Fi) | **Настоящий KMS/DSI deep sleep и смена частоты**: `kirin-drm` не поддерживает Kirin 970 DSS v320 (`simpledrm` 60 Гц) |
| Единый `naomi-shell` (Главный, Шторка, Настройки, Галерея со скриншотами, AppDrawer, Recents, Split/Float) | **Аппаратное декодирование видео (VPU)**: не портировано |
| Глобальный C++ `GestureRouter` (проверен живым `evdev` поверх шторки и Wayland `Epiphany`) | **IIO-стриминг датчиков**: `cor_sensorhub` IPC отвечает `ST_MINSYSREADY=2` на холодном старте ядра `#50`, но `sensor_detect` и вывод акселерометра/освещённости в UI ещё не готовы |
| GTK4 Wayland-приложения в тёмной AMOLED-теме: **Файлы** (`Portfolio`) и **Браузер** (`Epiphany` + `Unbound Web`) | **GPS / NFC / USB OTG-хост / MTP** |
| USB RNDIS сеть, аппаратный RTC, PMIC батарея/зарядка, термозоны | **Банковские и закрытые Android-приложения** (Android-среды нет принципиально) |

## Архитектура

```
┌──────────────────────────────────────────────────────────┐
│  Qt 6 Wayland оболочка (`naomi-shell`) + GestureRouter   │
│  Главный · Шторка · Настройки · Галерея · Drawer/Recents │
│  Wayland-программы: Файлы (Portfolio) · Web (Epiphany)   │
├──────────────────────────────────────────────────────────┤
│  Службы: `naomid` · BlueZ 5.82 · `naomi-hwkeys`          │
│  Rust-стек Hi1102: fw / wifi / wland / btd               │
├──────────────────────────────────────────────────────────┤
│  Mainline Linux 6.12 LTS + Rust (`cor_mainline_rs`,      │
│  `cor_hi1102_rs`, `cor_cpufreq`, `cor_ft8719`,           │
│  `cor_pmic_hub`, `cor_sensorhub`, `panfrost`, `simpledrm`)│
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

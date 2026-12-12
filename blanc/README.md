# Blanc VPN CLI

Локальный менеджер подписки Blanc для Xray с native TUN. Без онлайн-конвертеров:
ссылки, UUID и ключи остаются на машине.

CLI написан на Python 3 (только стандартная библиотека) и управляет Xray через
systemd и локальный API. Постоянного SOCKS-прокси нет: весь трафик идёт через
TUN-интерфейс `blanc-tun`.

## Требования

- Linux с systemd и ядром с поддержкой TUN.
- `python3`, `curl`, `iproute2`, `sudo`.
- `systemd-resolved` и `resolvectl` — для автоматического DNS takeover.
- `unzip` — только если Xray нужно скачать автоматически.
- Xray **26.11.9** или новее. Версия из репозитория Manjaro (`26.3.27`) не умеет
  назначать TUN-адрес и маршруты: нужен официальный бинарник с
  `autoSystemRoutingTable`.

## Установка на новой машине

```bash
# 1. Зависимости
sudo pacman -S --needed python curl unzip iproute2 sudo

# 2. Симлинк CLI + Xray 26.11.9 + первичная генерация конфига.
#    Подписка спросится один раз; вставь ссылку из кабинета Blanc.
~/.config/blanc/setup.sh

# 3. Системная часть: Xray, /etc/blanc/config.json, systemd, sudoers.
sudo ~/.config/blanc/install.sh

# 4. Включить
blanc on
blanc status
```

`setup.sh` кладёт Xray в `~/.local/share/blanc/xray`, если подходящей версии ещё
нет. `install.sh` скачивает официальный Xray при необходимости, проверяет
SHA256, устанавливает его в `/usr/local/bin/xray`, копирует конфиг в
`/etc/blanc/config.json` и создаёт sudoers-правило только для
`systemctl start|stop|restart blanc.service`.

Без `setup.sh` можно вручную:

```bash
blanc update --no-install
sudo ~/.config/blanc/install.sh
blanc on
```

Для этого Xray уже должен быть доступен в `~/.local/share/blanc/xray`,
`/usr/local/bin/xray` или `/usr/bin/xray`.

## Команды

```bash
blanc update              # подписка -> профили -> конфиг -> restart (если сервис запущен)
blanc list [фильтр]       # список локаций
blanc use 12              # переключить на loc-12 без рестарта
blanc use prague          # по подстроке названия
blanc use auto            # вернуть leastPing
blanc status              # сервис, TUN, маршрут, балансировщик, IP, DNS
blanc ping                # TCP-задержки до всех серверов
blanc probe 12            # проверить локацию через временный SOCKS, без root
blanc on / off / restart
blanc ip
blanc log -f
blanc convert 'vless://…' # Xray outbound JSON
blanc export 12           # полный Xray JSON для одной локации
blanc menu                # выбор через rofi или терминал
```

## Файлы

Исходники (в git):

- `~/.config/blanc/blanc` — CLI.
- `~/.config/blanc/install.sh` — установщик.
- `~/.config/blanc/setup.sh` — подготовка новой машины.
- `~/.config/blanc/blanc.service` — systemd unit.

Рабочие файлы (не в git):

- `/etc/blanc/config.json` — рабочий конфиг Xray (600, root).
- `/etc/blanc` — каталог с режимом `711`: файл не читается другими, но
  `blanc on` может проверить его существование.
- `/etc/systemd/system/blanc.service` — установленный сервис.
- `/etc/sudoers.d/blanc` — правило для systemctl.
- `~/.local/share/blanc/settings.json` — URL подписки и выбранная локация (600).
- `~/.local/share/blanc/profiles.json` — разобранные профили (600).
- `~/.cache/blanc/config.json` — последний сгенерированный конфиг (600).
- `~/.local/share/blanc/xray` — скачанный Xray 26.11.9.

**Не коммить** `settings.json`, `profiles.json`, конфиги и бинарник Xray: там
URL подписки, UUID и ключи. Репозиторий с Blanc должен содержать только код,
unit и документацию.

## Как это работает

- Xray запускается как root и создаёт TUN `blanc-tun` с адресами
  `172.19.0.1/30` и `fdfe:dcba:9876::1/126`.
- Default-маршруты `0.0.0.0/0` и `::/0` уходят в TUN.
- DNS забирается через `resolvectl` на `172.19.0.2`, запросы идут через DoH
  (`1.1.1.1`, `8.8.8.8`) внутри VPN.
- Локальная сеть, link-local, multicast и broadcast идут напрямую.
- Глобальный IPv6 заворачивается в TUN и блокируется, чтобы не было утечки.
- Балансировщик `leastPing` + observatory выбирает быструю локацию.
- `blanc use` переключает outbound через API `127.0.0.1:10085` без рестарта.
- `blanc probe` поднимает временный SOCKS только на время проверки.

## Особенности

- Сервис после установки **не включён в автозапуск**: VPN поднимается командой
  `blanc on`. Если нужен автозапуск: `sudo systemctl enable blanc.service`.
- `blanc on` предупреждает, если найден интерфейс `wg*`/`awg*` (Amnezia).
  Активный `AmneziaVPN.service` без такого интерфейса конфликтом не является.
- Если `systemd-resolved` не используется, автоматический DNS takeover не
  сработает. Тогда нужно отключить `autoSystemDnsToGateway` в `build_config()`
  и управлять DNS вручную.
- Split tunneling, kill switch и автообновление подписки пока не реализованы.
- Старую ссылку подписки лучше перевыпустить в кабинете Blanc, если она когда-либо
  попадала в историю shell. На новой машине вставляй её в интерактивный запрос
  `blanc update`, а не в командную строку.

## Диагностика

```bash
blanc status
blanc log -f
sudo systemctl status blanc.service
ip -brief link show blanc-tun
ip route show default
resolvectl status
```

Если `blanc on` пишет, что нет `/etc/blanc/config.json`, проверь режим каталога:

```bash
sudo chmod 711 /etc/blanc
```

Если Xray не поддерживает TUN, установщик завершится с ошибкой. Нужен официальный
Xray 26.11.9:

- release: `https://github.com/XTLS/Xray-core/releases/tag/v26.11.9`
- `Xray-linux-64.zip`
- SHA256: `b651f7e1d9966ee2c1b1ee1bf8b52c72771824d3065dce96bbc8bcc19ed95f82`

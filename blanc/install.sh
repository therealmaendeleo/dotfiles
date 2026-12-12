#!/usr/bin/env bash
# Установка Blanc VPN: Xray native TUN, systemd-сервис и sudoers-правило.
# Запускать из пользовательской сессии: sudo ~/.config/blanc/install.sh
set -euo pipefail

XRAY_VERSION="26.11.9"
XRAY_SHA256="b651f7e1d9966ee2c1b1ee1bf8b52c72771824d3065dce96bbc8bcc19ed95f82"
XRAY_ZIP="Xray-linux-64.zip"
XRAY_URL="https://github.com/XTLS/Xray-core/releases/download/v${XRAY_VERSION}/${XRAY_ZIP}"

if [[ ${EUID} -ne 0 ]]; then
    echo "Запусти через sudo: sudo $0" >&2
    exit 1
fi

HERE=$(cd -- "$(dirname -- "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
REAL_USER="${SUDO_USER:-$(logname 2>/dev/null || true)}"
if [[ -z "$REAL_USER" || "$REAL_USER" == "root" ]]; then
    echo "Не удалось определить пользователя. Запусти из своей сессии: sudo $0" >&2
    exit 1
fi

REAL_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)
if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
    echo "Не найден домашний каталог пользователя $REAL_USER" >&2
    exit 1
fi

RUNTIME_DIR="$REAL_HOME/.local/share/blanc"
USER_CONFIG="$REAL_HOME/.cache/blanc/config.json"
SERVICE_SRC="$HERE/blanc.service"

CLEANUP_PATHS=()
cleanup() {
    local path
    for path in "${CLEANUP_PATHS[@]}"; do
        rm -rf -- "$path"
    done
}
trap cleanup EXIT

for required in "$SERVICE_SRC" /usr/bin/systemctl /usr/bin/install /usr/bin/visudo; do
    if [[ ! -e "$required" ]]; then
        echo "Не найден обязательный файл: $required" >&2
        exit 1
    fi
done

echo "==> Xray"
XRAY_SOURCE=""
for candidate in "$HERE/xray" "$RUNTIME_DIR/xray"; do
    if [[ -x "$candidate" ]]; then
        XRAY_SOURCE="$candidate"
        break
    fi
done

if [[ -n "$XRAY_SOURCE" ]] && ! grep -aq 'autoSystemRoutingTable' "$XRAY_SOURCE"; then
    echo "    найденный Xray не поддерживает native TUN; будет скачан официальный."
    XRAY_SOURCE=""
fi

if [[ -z "$XRAY_SOURCE" && -x /usr/local/bin/xray ]] \
    && grep -aq 'autoSystemRoutingTable' /usr/local/bin/xray; then
    echo "    использую существующий /usr/local/bin/xray"
else
    if [[ -z "$XRAY_SOURCE" ]]; then
        for tool in curl unzip sha256sum; do
            if ! command -v "$tool" >/dev/null 2>&1; then
                echo "Не найден $tool (нужен для загрузки Xray)." >&2
                exit 1
            fi
        done

        case "$(uname -m)" in
            x86_64|amd64) ;;
            *)
                echo "Автозагрузка поддерживается только на x86_64." >&2
                echo "Скачай Xray $XRAY_VERSION вручную в $RUNTIME_DIR/xray и повтори." >&2
                exit 1
                ;;
        esac

        XRAY_TMP=$(mktemp -d)
        CLEANUP_PATHS+=("$XRAY_TMP")
        echo "    скачиваю Xray $XRAY_VERSION..."
        if ! curl -fL --retry 3 --connect-timeout 15 \
            -o "$XRAY_TMP/$XRAY_ZIP" "$XRAY_URL"; then
            echo "Не удалось скачать $XRAY_URL" >&2
            exit 1
        fi
        printf '%s  %s\n' "$XRAY_SHA256" "$XRAY_TMP/$XRAY_ZIP" | sha256sum -c - >/dev/null
        unzip -q "$XRAY_TMP/$XRAY_ZIP" xray -d "$XRAY_TMP"
        XRAY_SOURCE="$XRAY_TMP/xray"
    fi

    install -m 755 -o root -g root "$XRAY_SOURCE" /usr/local/bin/xray.new
    mv -f /usr/local/bin/xray.new /usr/local/bin/xray
    echo "    установлен $(/usr/local/bin/xray version | head -n 1)"
fi

if ! grep -aq 'autoSystemRoutingTable' /usr/local/bin/xray; then
    echo "ОШИБКА: /usr/local/bin/xray не поддерживает native TUN." >&2
    echo "Нужен официальный Xray >= $XRAY_VERSION (с autoSystemRoutingTable)." >&2
    exit 1
fi

echo "==> Конфигурация"
install -d -m 711 -o root -g root /etc/blanc
if [[ -f "$USER_CONFIG" ]]; then
    install -m 600 -o root -g root "$USER_CONFIG" /etc/blanc/config.json
    echo "    /etc/blanc/config.json <- $USER_CONFIG"
elif [[ -f /etc/blanc/config.json ]]; then
    chown root:root /etc/blanc/config.json
    chmod 600 /etc/blanc/config.json
    echo "    использую существующий /etc/blanc/config.json"
else
    echo "Нет конфига. Сначала выполни: blanc update --no-install" >&2
    exit 1
fi

if ! /usr/local/bin/xray run -test -format=json -c /etc/blanc/config.json >/dev/null 2>&1; then
    echo "Конфиг /etc/blanc/config.json не прошёл проверку Xray:" >&2
    /usr/local/bin/xray run -test -format=json -c /etc/blanc/config.json >&2 || true
    exit 1
fi
echo "    конфиг проверен"

echo "==> systemd"
install -m 644 -o root -g root "$SERVICE_SRC" /etc/systemd/system/blanc.service

echo "==> sudoers"
install -d -m 750 -o root -g root /etc/sudoers.d
SUDOERS_TMP=$(mktemp)
CLEANUP_PATHS+=("$SUDOERS_TMP")
cat > "$SUDOERS_TMP" <<EOF
# Blanc VPN: управление сервисом без пароля.
$REAL_USER ALL=(root) NOPASSWD: /usr/bin/systemctl start blanc.service, /usr/bin/systemctl stop blanc.service, /usr/bin/systemctl restart blanc.service
EOF
visudo -cf "$SUDOERS_TMP" >/dev/null
install -m 440 -o root -g root "$SUDOERS_TMP" /etc/sudoers.d/blanc

systemctl daemon-reload

for unit in xray.service sing-box.service; do
    if systemctl is-active --quiet "$unit"; then
        echo "ВНИМАНИЕ: $unit активен. Останови его, чтобы не было конфликта TUN/маршрутов." >&2
    fi
done

echo
echo "Готово."
echo "  Проверить: blanc status"
echo "  Включить:  blanc on"
echo "  Выключить: blanc off"
echo
echo "Сервис не добавлен в автозапуск: VPN включается командой 'blanc on'."
echo "При следующих 'blanc update' пароль sudo понадобится только для обновления /etc/blanc/config.json."

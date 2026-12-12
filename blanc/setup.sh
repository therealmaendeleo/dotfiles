#!/usr/bin/env bash
# Подготовка Blanc VPN на новой машине: symlink CLI, Xray 26.11.9,
# первичное скачивание подписки и генерация конфига. Запускать БЕЗ sudo.
set -euo pipefail

XRAY_VERSION="26.11.9"
XRAY_SHA256="b651f7e1d9966ee2c1b1ee1bf8b52c72771824d3065dce96bbc8bcc19ed95f82"
XRAY_ZIP="Xray-linux-64.zip"
XRAY_URL="https://github.com/XTLS/Xray-core/releases/download/v${XRAY_VERSION}/${XRAY_ZIP}"

if [[ ${EUID} -eq 0 ]]; then
    echo "Запусти без sudo, от своего пользователя: $0" >&2
    exit 1
fi

HERE=$(cd -- "$(dirname -- "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/blanc"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/blanc"
BIN_DIR="$HOME/.local/bin"

mkdir -p "$DATA_DIR" "$CACHE_DIR" "$BIN_DIR"
chmod 700 "$DATA_DIR" "$CACHE_DIR"
chmod +x "$HERE/blanc"
ln -sfn "$HERE/blanc" "$BIN_DIR/blanc"

xray_ok() {
    [[ -x "$1" ]] && grep -aq 'autoSystemRoutingTable' "$1"
}

XRAY="$DATA_DIR/xray"
if ! xray_ok "$XRAY"; then
    if xray_ok /usr/local/bin/xray; then
        XRAY=/usr/local/bin/xray
        echo "Xray уже установлен: $XRAY"
    else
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
                echo "Скачай Xray $XRAY_VERSION вручную в $XRAY и повтори." >&2
                exit 1
                ;;
        esac

        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        echo "Скачиваю Xray $XRAY_VERSION..."
        if ! curl -fL --retry 3 --connect-timeout 15 \
            -o "$tmp/$XRAY_ZIP" "$XRAY_URL"; then
            echo "Не удалось скачать $XRAY_URL" >&2
            exit 1
        fi
        printf '%s  %s\n' "$XRAY_SHA256" "$tmp/$XRAY_ZIP" | sha256sum -c - >/dev/null
        unzip -q "$tmp/$XRAY_ZIP" xray -d "$tmp"
        install -m 755 "$tmp/xray" "$XRAY"
        echo "Xray: $("$XRAY" version | head -n 1)"
    fi
fi

echo
echo "Обновляю подписку и генерирую конфиг..."
BLANC_XRAY="$XRAY" "$BIN_DIR/blanc" update --no-install

echo
echo "Готово. Дальше:"
echo "  sudo $HERE/install.sh"
echo "  blanc on"

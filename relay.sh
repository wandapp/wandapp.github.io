#!/bin/sh
# Install and start `wand-relay` as a background service (systemd on Linux, launchd on macOS).
# Environment overrides:
#   WAND_RELAY_PORT         listen port (default: 8443)
#   WAND_RELAY_LISTEN       bind IP (default: 0.0.0.0)
#   WAND_RELAY_URL          optional public URL (e.g. https://relay.example.com behind your reverse proxy)
#   WAND_RELAY_HOME         SQLite data dir (default: ~/.wand-relay or /var/lib/wand-relay for system installs)
#   WAND_RELAY_PREFIX       install dir (default: /opt/wand-relay on Linux, ~/Library/Application Support/Wand/relay on macOS)
#   WAND_RELAY_BIN          optional local wand-relay binary path (skips download, for offline installs/tests)
#   WAND_RELAY_RELEASE_URL  override download URL for the platform archive/binary
#   WAND_RELAY_SKIP_SERVICE set to 1 to install files only without touching systemd/launchd
# Flags:
#   --print-invite          print an initial WR1. host invite code after startup
set -eu

fail() { printf '%s\n' "$*" >&2; exit 1; }

PRINT_INVITE=0
for arg in "$@"; do
  case "$arg" in
    --print-invite) PRINT_INVITE=1 ;;
    -h|--help)
      printf '%s\n' 'usage: relay.sh [--print-invite]'
      exit 0
      ;;
    *) fail "Unknown option: $arg" ;;
  esac
done

OS=$(uname -s)
ARCH_RAW=$(uname -m)
case "$ARCH_RAW" in
  aarch64|arm64) ARCH=arm64 ;;
  x86_64|amd64) ARCH=x64 ;;
  *) fail "Unsupported CPU architecture: $ARCH_RAW" ;;
esac

case "$OS" in
  Linux)
    PLATFORM="linux-$ARCH"
    DEFAULT_PREFIX=/opt/wand-relay
    DEFAULT_HOME=/var/lib/wand-relay
    ;;
  Darwin)
    PLATFORM="macos-$ARCH"
    DEFAULT_PREFIX="$HOME/Library/Application Support/Wand/relay"
    DEFAULT_HOME="$HOME/.wand-relay"
    ;;
  *) fail "Unsupported OS: $OS (Linux and macOS are supported)" ;;
esac

PORT=${WAND_RELAY_PORT:-8443}
LISTEN=${WAND_RELAY_LISTEN:-0.0.0.0}
PUBLIC_URL=${WAND_RELAY_URL:-}
PREFIX=${WAND_RELAY_PREFIX:-$DEFAULT_PREFIX}
HOME_DIR=${WAND_RELAY_HOME:-$DEFAULT_HOME}
SKIP_SERVICE=${WAND_RELAY_SKIP_SERVICE:-0}

case "$PORT" in
  ''|0*|*[!0-9]*) fail 'WAND_RELAY_PORT must be an integer between 1 and 65535.' ;;
esac
[ "$PORT" -ge 1 ] && [ "$PORT" -le 65535 ] || fail 'WAND_RELAY_PORT must be an integer between 1 and 65535.'

if [ "$OS" = Linux ] && [ "$SKIP_SERVICE" != 1 ] && [ "$(id -u)" != 0 ]; then
  command -v sudo >/dev/null || fail 'sudo is required to install wand-relay as a systemd service.'
  exec sudo env \
    "WAND_RELAY_PORT=$PORT" \
    "WAND_RELAY_LISTEN=$LISTEN" \
    "WAND_RELAY_URL=$PUBLIC_URL" \
    "WAND_RELAY_HOME=$HOME_DIR" \
    "WAND_RELAY_PREFIX=$PREFIX" \
    "WAND_RELAY_BIN=${WAND_RELAY_BIN:-}" \
    "WAND_RELAY_RELEASE_URL=${WAND_RELAY_RELEASE_URL:-}" \
    "WAND_RELAY_SKIP_SERVICE=$SKIP_SERVICE" \
    sh "$0" "$@"
fi

BIN_DIR="$PREFIX/bin"
BIN_DEST="$BIN_DIR/wand-relay"
mkdir -p "$BIN_DIR" "$HOME_DIR"
chmod 700 "$HOME_DIR"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/wand-relay-install.XXXXXX")
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

if [ -n "${WAND_RELAY_BIN:-}" ]; then
  [ -f "$WAND_RELAY_BIN" ] || fail "WAND_RELAY_BIN does not exist: $WAND_RELAY_BIN"
  cp "$WAND_RELAY_BIN" "$TMP/wand-relay"
else
  command -v curl >/dev/null || fail 'curl is required.'
  RELEASE_URL=${WAND_RELAY_RELEASE_URL:-"https://github.com/wandapp/core/releases/latest/download/wand-relay-$PLATFORM.tar.gz"}
  MIRROR_URL="https://wand.huniu.fun/wandapp/core/releases/latest/download/wand-relay-$PLATFORM.tar.gz"
  ARCHIVE="$TMP/wand-relay.tar.gz"
  if ! curl --proto '=https' --tlsv1.2 --connect-timeout 8 --max-time 180 -fLSs "$RELEASE_URL" -o "$ARCHIVE"; then
    [ -z "${WAND_RELAY_RELEASE_URL:-}" ] || fail "Failed to download $RELEASE_URL"
    curl --proto '=https' --tlsv1.2 --connect-timeout 8 --max-time 180 -fLSs "$MIRROR_URL" -o "$ARCHIVE" \
      || fail "Failed to download wand-relay from release and mirror."
  fi
  mkdir -p "$TMP/extract"
  tar -xzf "$ARCHIVE" -C "$TMP/extract" || fail 'Unreadable wand-relay archive.'
  FOUND=$(find "$TMP/extract" -type f -name wand-relay | head -n 1)
  [ -n "$FOUND" ] || fail 'Archive does not contain wand-relay binary.'
  cp "$FOUND" "$TMP/wand-relay"
fi

chmod 755 "$TMP/wand-relay"
mv "$TMP/wand-relay" "$BIN_DEST"

if [ -n "$PUBLIC_URL" ]; then
  WAND_RELAY_HOME="$HOME_DIR" "$BIN_DEST" set-url "$PUBLIC_URL" >/dev/null
fi

# Install CLI symlink when a writable bin directory exists.
CLI_PATH="$BIN_DEST"
if [ "$OS" = Linux ] && [ "$SKIP_SERVICE" != 1 ]; then
  ln -sf "$BIN_DEST" /usr/local/bin/wand-relay
  CLI_PATH=/usr/local/bin/wand-relay
elif [ "$OS" = Darwin ] && [ "$SKIP_SERVICE" != 1 ]; then
  for dir in /opt/homebrew/bin /usr/local/bin "$HOME/.local/bin"; do
    if [ -d "$dir" ] && [ -w "$dir" ]; then
      ln -sf "$BIN_DEST" "$dir/wand-relay"
      CLI_PATH="$dir/wand-relay"
      break
    fi
  done
fi

if [ "$SKIP_SERVICE" != 1 ]; then
  if [ "$OS" = Linux ]; then
    [ -d /run/systemd/system ] || fail 'systemd is required on Linux unless WAND_RELAY_SKIP_SERVICE=1.'
    UNIT=/etc/systemd/system/wand-relay.service
    cat > "$UNIT" <<UNIT_EOF
[Unit]
Description=Wand zero-knowledge relay
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
Environment="WAND_RELAY_HOME=$HOME_DIR"
ExecStart=$BIN_DEST serve --listen $LISTEN:$PORT
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT_EOF
    systemctl daemon-reload
    systemctl enable --now wand-relay.service
  else
    PLIST_DIR="$HOME/Library/LaunchAgents"
    mkdir -p "$PLIST_DIR"
    PLIST="$PLIST_DIR/dev.wandapp.relay.plist"
    cat > "$PLIST" <<PLIST_EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>dev.wandapp.relay</string>
  <key>ProgramArguments</key>
  <array>
    <string>$BIN_DEST</string>
    <string>serve</string>
    <string>--listen</string>
    <string>$LISTEN:$PORT</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>WAND_RELAY_HOME</key><string>$HOME_DIR</string>
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>$HOME_DIR/relay.log</string>
  <key>StandardErrorPath</key><string>$HOME_DIR/relay.err.log</string>
</dict>
</plist>
PLIST_EOF
    launchctl bootout "gui/$(id -u)/dev.wandapp.relay" >/dev/null 2>&1 || true
    launchctl bootstrap "gui/$(id -u)" "$PLIST"
  fi

  # Wait until local health endpoint answers.
  HEALTH_HOST="$LISTEN"
  case "$HEALTH_HOST" in
    0.0.0.0|::|\[::\]) HEALTH_HOST=127.0.0.1 ;;
  esac
  HEALTH_URL="http://$HEALTH_HOST:$PORT/v1/relay/health"
  READY=0
  for _ in $(seq 1 40); do
    if command -v curl >/dev/null && curl -fsS "$HEALTH_URL" >/dev/null 2>&1; then
      READY=1
      break
    fi
    sleep 0.25
  done
  [ "$READY" = 1 ] || fail "wand-relay did not become ready at $HEALTH_URL"
fi

printf 'wand-relay installed: %s\n' "$BIN_DEST"
printf 'data dir: %s\n' "$HOME_DIR"
printf 'listen: %s:%s\n' "$LISTEN" "$PORT"
if [ -n "$PUBLIC_URL" ]; then
  printf 'public url: %s\n' "$PUBLIC_URL"
fi

if [ "$PRINT_INVITE" = 1 ]; then
  printf 'invite:\n'
  WAND_RELAY_HOME="$HOME_DIR" "$CLI_PATH" invite
else
  printf 'next: WAND_RELAY_HOME=%s %s invite --copy\n' "$HOME_DIR" "$CLI_PATH"
fi

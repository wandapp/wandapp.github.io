#!/bin/sh
# Install Wand Core (sessiond + agentd + gatewayd + updater) as systemd services under /opt/wand-core.
# The signed update feed cannot be verified before the first install: the trust key ships inside
# the bundle. This script therefore relies on HTTPS plus the sha256 and size in the feed; later
# updates are verified by the installed updater against the pinned key.
# --beta installs the newest build, stable or Beta, and keeps the Core on the Beta channel; without it, stable.
# Either way the update source becomes the official feed (a host this one followed is forgotten), and the run ends
# only when every module answers on the new build: the gateway and web client by restarting the gateway, the
# terminal and conversation services by restarting them too (executions are interrupted; conversation history is kept).
# First install: WAND_PORT defaults to 3210. WAND_SERVICE_USER defaults to the sudo caller or to wand for root.
# Updates keep the existing port and service user.
# Tests only: WAND_MANIFEST_URL overrides the feed (file:// is accepted only through it),
# WAND_PLATFORM picks the artifact, WAND_PRINT_PLAN=1 prints the resolved plan and exits.
set -eu
fail() { printf '%s\n' "$*" >&2; exit 1; }
CHANNEL=stable
for arg in "$@"; do
  case "$arg" in
    --beta) CHANNEL=beta ;;
    *) fail "Unknown option: $arg (only --beta is supported)" ;;
  esac
done
if [ "$CHANNEL" = beta ]; then MANIFEST_URL=${WAND_MANIFEST_URL:-https://github.com/wandapp/core/releases/download/beta/manifest.json}
else MANIFEST_URL=${WAND_MANIFEST_URL:-https://github.com/wandapp/core/releases/latest/download/manifest.json}; fi
RELEASE_PREFIX=https://github.com/wandapp/core/releases/download/v

# json_field FLAT_JSON KEY KIND -> value of the first KEY (KIND: string|number)
json_field() {
  if [ "$3" = first_string ]; then
    # Durable restart records serialize their status before per-service result statuses.
    printf '%s' "$1" | awk -v field="$2" 'match($0, "\"" field "\"[[:space:]]*:[[:space:]]*\"[^\"]*\"") { text = substr($0, RSTART, RLENGTH); sub(/^[^:]*:[[:space:]]*"/, "", text); sub(/"$/, "", text); print text; exit }'
  elif [ "$3" = string_boolean ]; then
    printf '%s' "$1" | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\\([a-z][a-z]*\\).*/\\1/p"
  elif [ "$3" = number ]; then
    printf '%s' "$1" | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\\([0-9][0-9]*\\).*/\\1/p"
  else
    printf '%s' "$1" | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\"\\([^\"]*\\)\".*/\\1/p"
  fi
}

# resolve_artifact MANIFEST_FILE PLATFORM -> sets ART_URL ART_SHA ART_SIZE or fails
resolve_artifact() {
  flat=$(tr -d '\n\r' < "$1")
  core=$(printf '%s' "$flat" | sed -n 's/.*"core"[[:space:]]*:[[:space:]]*{\(.*\)}[[:space:]]*,[[:space:]]*"issued".*/\1/p')
  [ -n "$core" ] || core=$(printf '%s' "$flat" | sed -n 's/.*"core"[[:space:]]*:[[:space:]]*{\(.*\)/\1/p')
  entry=$(printf '%s' "$core" | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*{\\([^}]*\\)}.*/\\1/p")
  [ -n "$entry" ] || fail "Wand Core is not published for $2 yet; nothing was installed."
  ART_URL=$(json_field "$entry" url string)
  ART_SHA=$(json_field "$entry" sha256 string)
  ART_SIZE=$(json_field "$entry" size number)
  case "$ART_SHA" in ''|*[!0-9a-fA-F]*) fail 'Invalid checksum in the release feed.' ;; esac
  [ "${#ART_SHA}" = 64 ] || fail 'Invalid checksum length in the release feed.'
  [ -n "$ART_SIZE" ] || fail 'Invalid size in the release feed.'
  name=${ART_URL##*/}
  ver=${name#wand-core-}; ver=${ver%-"$2".tar.gz}
  printf '%s' "$ver" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-beta\.[0-9]+)?$' || fail 'Unexpected download URL in the release feed.'
  [ "$ART_URL" = "$RELEASE_PREFIX$ver/wand-core-$ver-$2.tar.gz" ] || fail 'Unexpected download URL in the release feed.'
}

fetch_manifest() { # fetch_manifest DEST
  case "$MANIFEST_URL" in
    https://github.com/wandapp/core/releases/*)
      mirror="https://wand.huniu.fun/wandapp/${MANIFEST_URL#https://github.com/wandapp/}"
      race_dir=$(mktemp -d "${TMPDIR:-/tmp}/wand-m.XXXXXX")
      ( curl --proto '=https' --tlsv1.2 --connect-timeout 4 --max-time 15 -fLSs "$MANIFEST_URL" -o "$race_dir/gh.json" 2>/dev/null && [ -s "$race_dir/gh.json" ] && echo "$race_dir/gh.json" > "$race_dir/win" ) &
      p1=$!
      ( curl --proto '=https' --tlsv1.2 --connect-timeout 4 --max-time 15 -fLSs "$mirror" -o "$race_dir/mirror.json" 2>/dev/null && [ -s "$race_dir/mirror.json" ] && echo "$race_dir/mirror.json" > "$race_dir/win" ) &
      p2=$!
      won=
      for _ in $(seq 1 200); do
        if [ -s "$race_dir/win" ]; then won=$(cat "$race_dir/win"); break; fi
        if ! kill -0 "$p1" 2>/dev/null && ! kill -0 "$p2" 2>/dev/null; then break; fi
        sleep 0.1
      done
      kill "$p1" "$p2" 2>/dev/null || true
      wait "$p1" "$p2" 2>/dev/null || true
      [ -n "$won" ] || { [ -s "$race_dir/win" ] && won=$(cat "$race_dir/win"); }
      if [ -z "$won" ]; then rm -rf "$race_dir"; fail 'Could not read the release feed.'; fi
      cp "$won" "$1"
      rm -rf "$race_dir" ;;
    https://*) curl --proto '=https' --tlsv1.2 --connect-timeout 4 --max-time 15 -fLSs "$MANIFEST_URL" -o "$1" || fail 'Could not read the release feed.' ;;
    file://*) [ -n "${WAND_MANIFEST_URL:-}" ] || fail 'Unexpected release feed location.'
      curl -fSs "$MANIFEST_URL" -o "$1" || fail 'Could not read the release feed.' ;;
    *) fail 'Unexpected release feed location.' ;;
  esac
}

download_asset_with_fallback() { # download_asset_with_fallback PRIMARY_URL DEST
  primary=$1 dest=$2
  case "$primary" in
    https://github.com/wandapp/core/releases/*)
      mirror="https://wand.huniu.fun/wandapp/${primary#https://github.com/wandapp/}" ;;
    *)
      curl --proto '=https' --tlsv1.2 -fLSs "$primary" -o "$dest"
      return $? ;;
  esac
  probe_dir=$(mktemp -d "${TMPDIR:-/tmp}/wand-probe.XXXXXX")
  ( curl --proto '=https' --tlsv1.2 --connect-timeout 4 --max-time 10 --range 0-65535 --max-filesize 65536 -fLSs "$primary" -o "$probe_dir/a" 2>/dev/null && [ -s "$probe_dir/a" ] && echo "$primary" > "$probe_dir/win" ) &
  pa=$!
  ( curl --proto '=https' --tlsv1.2 --connect-timeout 4 --max-time 10 --range 0-65535 --max-filesize 65536 -fLSs "$mirror" -o "$probe_dir/b" 2>/dev/null && [ -s "$probe_dir/b" ] && echo "$mirror" > "$probe_dir/win" ) &
  pb=$!
  first=$primary second=$mirror
  for _ in $(seq 1 120); do
    if [ -s "$probe_dir/win" ]; then
      winner=$(cat "$probe_dir/win")
      if [ "$winner" = "$mirror" ]; then first=$mirror second=$primary; fi
      break
    fi
    if ! kill -0 "$pa" 2>/dev/null && ! kill -0 "$pb" 2>/dev/null; then break; fi
    sleep 0.1
  done
  kill "$pa" "$pb" 2>/dev/null || true
  wait "$pa" "$pb" 2>/dev/null || true
  rm -rf "$probe_dir"
  if curl --proto '=https' --tlsv1.2 --connect-timeout 8 --max-time 600 -fLSs "$first" -o "$dest"; then return 0; fi
  rm -f "$dest"
  curl --proto '=https' --tlsv1.2 --connect-timeout 8 --max-time 600 -fLSs "$second" -o "$dest"
}

case "$(uname -m)" in aarch64|arm64) ARCH=arm64 ;; x86_64|amd64) ARCH=x64 ;; *) ARCH= ;; esac
PLATFORM=${WAND_PLATFORM:-linux-$ARCH}

if [ "${WAND_PRINT_PLAN:-}" = 1 ]; then
  command -v curl >/dev/null || fail 'curl is required.'
  PLAN=$(mktemp -d "${TMPDIR:-/tmp}/wand-plan.XXXXXX")
  trap 'rm -rf "$PLAN"' EXIT HUP INT TERM
  fetch_manifest "$PLAN/manifest.json"
  resolve_artifact "$PLAN/manifest.json" "$PLATFORM"
  printf 'channel=%s\nplatform=%s\nurl=%s\nsha256=%s\nsize=%s\n' "$CHANNEL" "$PLATFORM" "$ART_URL" "$ART_SHA" "$ART_SIZE"
  exit 0
fi

[ "$(uname -s)" = Linux ] || fail 'Linux is required.'
[ -n "$ARCH" ] || fail 'Unsupported CPU architecture.'
# Fail before privilege escalation, account creation or installation mutations.
GLIBC=$(getconf GNU_LIBC_VERSION 2>/dev/null) || fail 'Wand requires glibc 2.36 or newer; musl systems are unsupported.'
printf '%s\n' "$GLIBC" | awk '$1 == "glibc" { split($2,v,"."); if (v[1] > 2 || (v[1] == 2 && v[2] >= 36)) ok=1 } END {exit !ok}' || fail "Wand requires glibc 2.36 or newer (found: $GLIBC)."
[ -d /run/systemd/system ] || fail 'This installer requires a booted systemd host.'
# The unified entry downloads this file before invoking it, so sudo never consumes
# a pipe containing the installer as password input. Everything below runs as root,
# so the downloaded bundle is never writable by a normal user while it is installed.
if [ "$(id -u)" != 0 ]; then
  command -v sudo >/dev/null || fail 'sudo is required for system service installation.'
  [ -f "$0" ] || fail 'Save this installer to a file before invoking it directly.'
  exec sudo env "WAND_SERVICE_USER=${WAND_SERVICE_USER:-}" "WAND_PORT=${WAND_PORT:-}" "WAND_MANIFEST_URL=${WAND_MANIFEST_URL:-}" sh "$0" "$@"
fi

service_user() {
  requested=${WAND_SERVICE_USER:-}
  installed=$1
  if [ -n "$installed" ]; then
    [ -z "$requested" ] || [ "$requested" = "$installed" ] || fail "Wand already runs as $installed; reinstalling cannot change its service user."
    user=$installed
  elif [ -n "$requested" ]; then
    user=$requested
  else
    caller_uid=$(id -u -- "${SUDO_USER:-root}" 2>/dev/null) || caller_uid=0
    user=wand
    [ "$caller_uid" = 0 ] || user=$SUDO_USER
  fi
  case "$user" in root|[!a-zA-Z_]*|*[!a-zA-Z0-9_-]*) fail 'Choose a non-root account for the Wand services.' ;; esac
  uid=$(id -u "$user" 2>/dev/null) || uid=
  [ "$uid" != 0 ] || fail 'Choose a non-root account for the Wand services.'
  printf '%s\n' "$user"
}

INSTALLED_USER=$(systemctl show --property=User --value wand-core-gatewayd.service) || fail 'Could not query the Wand service in systemd.'
if [ -f /opt/wand-core/install.json ] && [ -z "$INSTALLED_USER" ]; then
  fail 'An existing Wand installation has no service user in systemd. Restore its service configuration before reinstalling.'
fi
USER_NAME=$(service_user "$INSTALLED_USER")
PORT=${WAND_PORT:-3210}
if [ -f /opt/wand-core/install.json ]; then
  OLD=$(tr -d '\n\r' < /opt/wand-core/install.json)
  OLD_DATA=$(json_field "$OLD" data string)
  PORT=
  [ -z "$OLD_DATA" ] || [ ! -f "$OLD_DATA/network.json" ] || PORT=$(json_field "$(tr -d '\n\r' < "$OLD_DATA/network.json")" port number)
  [ -n "$PORT" ] || PORT=$(json_field "$OLD" port number)
  PORT=${PORT:-3210}
  [ "${WAND_PORT:-$PORT}" = "$PORT" ] || fail "Wand already uses port $PORT. Change it in the Web client's network settings."
fi
case "$PORT" in ''|0*|*[!0-9]*) fail 'WAND_PORT must be an integer from 1024 to 65535.' ;; esac
[ "${#PORT}" -le 5 ] && [ "$PORT" -ge 1024 ] && [ "$PORT" -le 65535 ] || fail 'WAND_PORT must be an integer from 1024 to 65535.'
for command in curl tar awk sed tr wc systemctl; do command -v "$command" >/dev/null || fail "Missing required command: $command"; done
if command -v sha256sum >/dev/null; then sha() { sha256sum "$1" | awk '{print $1}'; }
elif command -v shasum >/dev/null; then sha() { shasum -a 256 "$1" | awk '{print $1}'; }
else fail 'Missing required command: sha256sum'; fi

TEMP=$(mktemp -d "${TMPDIR:-/tmp}/wand-install.XXXXXX")
trap 'rm -rf "$TEMP"' EXIT HUP INT TERM
fetch_manifest "$TEMP/manifest.json"
resolve_artifact "$TEMP/manifest.json" "$PLATFORM"

ARCHIVE=$TEMP/core.tar.gz
download_asset_with_fallback "$ART_URL" "$ARCHIVE" || fail 'Could not download Wand Core.'
[ "$(wc -c < "$ARCHIVE" | tr -d ' ')" = "$ART_SIZE" ] || fail 'Downloaded size does not match the release feed.'
[ "$(sha "$ARCHIVE")" = "$(printf '%s' "$ART_SHA" | tr 'A-F' 'a-f')" ] || fail 'Checksum mismatch; nothing was installed.'
tar -tzf "$ARCHIVE" > "$TEMP/entries" || fail 'Unreadable archive.'
awk '/^\// || /(^|\/)\.\.($|\/)/ || !/^(\.\/)?wand-core(\/|$)/ {bad=1} END {exit bad}' "$TEMP/entries" || fail 'Unsafe archive paths.'
mkdir "$TEMP/extract"
tar -xzf "$ARCHIVE" -C "$TEMP/extract" --no-same-owner
BUNDLE=$TEMP/extract/wand-core
[ -f "$BUNDLE/install.sh" ] && [ -d "$BUNDLE/bin" ] || fail 'Unexpected bundle layout; nothing was installed.'

KEEP=0
VERSION=$(tr -d ' \r\n' < "$BUNDLE/VERSION")
BUILD=$(json_field "$(tr -d '\n\r' < "$BUNDLE/build.json")" build number)
if [ -f /opt/wand-core/current/VERSION ]; then
  current=$(cat /opt/wand-core/current/VERSION)
  current_build=$(json_field "$(cat /opt/wand-core/current/build.json 2>/dev/null)" build number)
  if [ "$("$BUNDLE/bin/updater" compare "$VERSION" "$current")" != newer ] || [ "${BUILD:-0}" -le "${current_build:-0}" ]; then
    printf 'Keeping installed Wand Core %s (%s).\n' "$current" "$current_build"
    KEEP=1
    VERSION=$current
    BUILD=$current_build
  fi
fi

RESTART_SCOPE=none
RECORD=/opt/wand-core/state/restart-terminal
select_restart_scope() {
  if grep -q -- '--restart-services)' "$1"; then
    RESTART_SCOPE=services
    RECORD=/opt/wand-core/state/restart-services
  elif grep -q -- '--restart-terminal)' "$1"; then
    RESTART_SCOPE=terminal
  fi
}

install_bundle() {
  if [ -e /opt/wand/current ] || systemctl list-unit-files wand-scheduler.service 2>/dev/null | grep -q wand-scheduler; then
    printf '%s\n' 'An older Wand install (wand-scheduler / wand-server) is left as is; both default to port 3210, so stop the old services first or set WAND_PORT to another port.'
  fi
  set -- --prefix /opt/wand-core --user "$USER_NAME" --port "$PORT"
  select_restart_scope "$BUNDLE/install.sh"
  case "$RESTART_SCOPE" in
    services) set -- "$@" --restart-services ;;
    terminal) set -- "$@" --restart-terminal ;;
  esac
  [ -z "$INSTALLED_USER" ] || printf '%s\n' 'Updating services interrupts active executions; conversation history is kept.'
  # Piped installs (curl | sh) have no terminal on stdin; the first-account prompt reads the controlling terminal.
  if [ ! -t 0 ] && ( : </dev/tty ) 2>/dev/null; then sh "$BUNDLE/install.sh" "$@" </dev/tty
  else sh "$BUNDLE/install.sh" "$@"; fi
  # The updater owns state/. Do not write into it with installer privileges.
  runuser -u "$USER_NAME" -- sh -ec 'printf "%s" "$1" > /opt/wand-core/state/channel; rm -f /opt/wand-core/state/peer' sh "$CHANNEL"
}
if [ "$KEEP" = 1 ]; then select_restart_scope /opt/wand-core/current/install.sh
else install_bundle; fi

# Every module on the new build: the gateway answers on it and the terminal service is no longer behind
# (the new gateway restarts it as soon as it is up and drops the record once it has).
LISTEN=$PORT
WEB_URL=http://127.0.0.1:$LISTEN
on_build() {
  hello=$(curl -fsS -m 2 "http://127.0.0.1:$LISTEN/v1/hello" 2>/dev/null) || return 1
  [ "$(json_field "$hello" version string)" = "$VERSION" ] && [ "$(json_field "$hello" build number)" = "${BUILD:-0}" ] \
    && [ "$(json_field "$hello" restartPending string_boolean)" = false ] \
    && { [ "$RESTART_SCOPE" != services ] || [ "$(json_field "$hello" agentRestartPending string_boolean)" = false ]; } \
    && { [ "$RESTART_SCOPE" = none ] || [ ! -e "$RECORD" ]; }
}
UP=0
ATTEMPTS=120
[ "$KEEP" = 0 ] || ATTEMPTS=1
for _ in $(seq 1 "$ATTEMPTS"); do
  if [ "$RESTART_SCOPE" = services ] && [ -f "$RECORD" ] && [ "$(json_field "$(tr -d '\n\r' < "$RECORD")" status first_string)" = failed ]; then
    fail "The confirmed terminal/conversation service restart failed; see journalctl -u wand-core-gatewayd -u wand-core-sessiond -u wand-core-agentd."
  fi
  if on_build; then UP=1; break; fi
  sleep 1
done
[ "$UP" = 1 ] || fail "Wand Core $VERSION did not confirm readiness on port $LISTEN; see journalctl -u wand-core-gatewayd -u wand-core-sessiond -u wand-core-agentd."
for daemon in gatewayd sessiond agentd; do
  systemctl is-active --quiet "wand-core-$daemon.service" || fail "Wand $daemon is not running; see journalctl -u wand-core-$daemon."
done
web_response=$(curl -fsS -m 5 "$WEB_URL/" -o /dev/null -w '%{http_code} %{content_type}') || web_response=
case "$web_response" in
  '200 text/html'*) ;;
  *) fail "Wand Core is running, but the Web client is not reachable at $WEB_URL/." ;;
esac
if [ "$KEEP" = 1 ]; then
  printf 'Installed Wand Core %s (%s) is running on port %s.\n' "$VERSION" "${BUILD:-0}" "$LISTEN"
elif [ "$RESTART_SCOPE" = services ]; then
  printf 'Wand Core %s (%s) is running on port %s, terminal and conversation services included.\n' "$VERSION" "${BUILD:-0}" "$LISTEN"
else
  printf 'Wand Core %s (%s) is running on port %s; this older package does not verify conversation service updates.\n' "$VERSION" "${BUILD:-0}" "$LISTEN"
fi
printf '\nFrom your computer, open an SSH tunnel using the same SSH login as for this server:\n'
printf '  ssh -N -L 127.0.0.1:%s:127.0.0.1:%s user@server\n' "$LISTEN" "$LISTEN"
printf 'Then open %s/ in your browser.\n' "$WEB_URL"
if [ "$(json_field "$hello" setupRequired string_boolean)" = true ]; then
  printf 'Create your Web account on that page. First-time setup cannot use the server LAN address.\n'
else
  printf 'Sign in with your existing Wand account.\n'
fi

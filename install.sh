#!/bin/sh
# One installation entry: desktop App on macOS, system services on Linux.
# Races the official GitHub Pages origin and the fallback HTTPS mirror in parallel.
set -eu
main() {
  case "$(uname -s)" in
    Darwin) installer=install-macos.sh ;;
    Linux) installer=install-linux.sh ;;
    *) echo 'Wand currently supports macOS and Linux installation.' >&2; return 1 ;;
  esac
  command -v curl >/dev/null || { echo 'curl is required.' >&2; return 1; }
  umask 077
  work=$(mktemp -d "${TMPDIR:-/tmp}/wand-install.XXXXXX")
  trap 'rm -rf "$work"' EXIT HUP INT TERM

  fetch_one() {
    url=$1 out=$2 flag=$3
    if curl --proto '=https' --tlsv1.2 --connect-timeout 4 --max-time 15 --fail --location --silent --show-error "$url" -o "$out" 2>/dev/null && [ -s "$out" ]; then
      printf '%s\n' "$out" > "$flag"
    fi
  }

  fetch_one "https://wandapp.github.io/$installer" "$work/gh.sh" "$work/gh.ok" &
  pid1=$!
  fetch_one "https://wand.huniu.fun/$installer" "$work/mirror.sh" "$work/mirror.ok" &
  pid2=$!

  script=
  for _ in $(seq 1 200); do
    if [ -s "$work/gh.ok" ]; then script="$work/gh.sh"; break; fi
    if [ -s "$work/mirror.ok" ]; then script="$work/mirror.sh"; break; fi
    if ! kill -0 "$pid1" 2>/dev/null && ! kill -0 "$pid2" 2>/dev/null; then break; fi
    sleep 0.1
  done
  kill "$pid1" "$pid2" 2>/dev/null || true
  wait "$pid1" "$pid2" 2>/dev/null || true
  if [ -z "$script" ]; then
    [ -s "$work/gh.ok" ] && script="$work/gh.sh" || { [ -s "$work/mirror.ok" ] && script="$work/mirror.sh"; }
  fi
  [ -n "$script" ] || { echo "Failed to download $installer from official and fallback sources." >&2; return 1; }
  sh "$script" "$@"
}
main "$@"

#!/bin/sh
# Read-only pre-flight for a remote install script. Never executes it.
# Usage: audit-installer.sh <url> [outfile]
set -u

if [ $# -lt 1 ]; then
    printf 'usage: %s <url> [outfile]\n' "$0" >&2
    exit 2
fi

url=$1
out=${2:-install.sh}

curl -fsSL "$url" -o "$out" || { printf 'fetch failed: %s\n' "$url" >&2; exit 1; }

printf '== file ==\n'
ls -l "$out"
sha256sum "$out"

printf '\n== risky constructs (expect: none) ==\n'
grep -nE 'eval|base64 -d|sudo|\bnc\b|--insecure|-k\b' "$out" || printf 'none\n'

printf '\n== referenced hosts ==\n'
grep -oE 'https?://[a-zA-Z0-9._/-]+' "$out" | sort -u || printf 'none\n'

printf '\n== writes outside HOME ==\n'
grep -nE '/(etc|usr|opt|var)/' "$out" || printf 'none\n'

printf '\n== checksum handling ==\n'
grep -nE 'sha256|shasum|checksums' "$out" || printf 'no checksum verification found — reject\n'

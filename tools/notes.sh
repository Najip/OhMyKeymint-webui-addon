#!/bin/sh
# Lock/unlock the internal notes with a password (AES-256, OpenSSL). Runs on your PC (WSL), not the phone.
# The password is typed at the prompt and never stored, never put on the command line, never committed.
#
#   sh tools/notes.sh lock     docs/internal/notes.md  -> docs/internal/notes.md.aes   (asks for the password twice)
#   sh tools/notes.sh unlock   docs/internal/notes.md.aes -> docs/internal/notes.md    (asks for the password)
#
# Only the .aes file is committed; the plaintext notes.md is in .gitignore so it is never committed.
# To read the notes later:  sh tools/notes.sh unlock  (then open docs/internal/notes.md, and delete it when done).
set -e
F="docs/internal/notes.md"
E="docs/internal/notes.md.aes"
ITER=300000
command -v openssl >/dev/null 2>&1 || { echo "openssl not found (install it: apt install openssl)"; exit 1; }
case "$1" in
  lock)
    [ -f "$F" ] || { echo "no plaintext at $F — put your notes there first"; exit 1; }
    openssl enc -aes-256-cbc -pbkdf2 -iter "$ITER" -salt -in "$F" -out "$E"
    echo "locked -> $E   (commit this file; $F stays local, it is git-ignored)"
    ;;
  unlock)
    [ -f "$E" ] || { echo "no encrypted notes at $E"; exit 1; }
    openssl enc -d -aes-256-cbc -pbkdf2 -iter "$ITER" -in "$E" -out "$F"
    echo "unlocked -> $F   (open it, then delete it when done so it is not left in the clear)"
    ;;
  *)
    echo "usage: sh tools/notes.sh lock|unlock"
    exit 2
    ;;
esac

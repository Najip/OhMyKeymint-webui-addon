#!/bin/sh
# Fixture tests for module/filepick.sh, the WebUI's own file picker: it lists the shared storage only, marks real
# keyboxes by their content, and never reads a file outside that storage.
cd "$(dirname "$0")/.."
P="module/filepick.sh"
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d); T=$(cd "$T" && pwd -P)
SD="$T/sd"; export OMK_TEST_ADB="$T/adb" OMK_TEST_SDCARD="$SD"
fp() { sh "$P" "$@" 2>&1; }
val() { sed -n "s/^$1=//p" | head -n 1; }
KB='<?xml version="1.0"?>
<AndroidAttestation><NumberOfKeyboxes>1</NumberOfKeyboxes><Keybox DeviceID="x"></Keybox></AndroidAttestation>'

mkdir -p "$SD/Download/Telegram" "$SD/Download/sub folder" "$SD/Documents" "$SD/Android/data/com.x" "$SD/Android/obb" "$SD/Android/media/app" "$T/outside"
printf '%s\n' "$KB" > "$SD/Download/keybox (1).xml"
printf '%s\n' "$KB" > "$SD/Download/UPPER.XML"
printf '<manifest/>\n' > "$SD/Download/other.xml"
printf 'hello\n' > "$SD/Download/notes.txt"
printf '%s\n' "$KB" > "$SD/Download/noext"
printf '%s\n' "$KB" > "$SD/Download/Telegram/tg.xml"
printf '%s\n' "$KB" > "$SD/Android/data/com.x/private.xml"
printf '%s\n' "$KB" > "$T/outside/secret.xml"
ln -s "$T/outside" "$SD/Download/outlink" 2>/dev/null
ln -s "$T/outside/secret.xml" "$SD/Download/linked.xml" 2>/dev/null

# --- where it opens
w=$(fp where)
chk "storage found" '[ "$(echo "$w" | val BASE)" = "$SD" ]'
chk "first time: the Download folder" '[ "$(echo "$w" | val START)" = "$SD/Download" ]'
chk "usual places that exist" 'echo "$w" | grep -q "^PLACE=download|$SD/Download$" && echo "$w" | grep -q "^PLACE=documents|$SD/Documents$" && echo "$w" | grep -q "^PLACE=telegram|$SD/Download/Telegram$"'
chk "no place for what is not there" '! echo "$w" | grep -q "^PLACE=whatsapp"'
fp save "$SD/Download/Telegram" name-asc >/dev/null
w=$(fp where)
chk "next time: the folder used last, and its sorting" '[ "$(echo "$w" | val START)" = "$SD/Download/Telegram" ] && [ "$(echo "$w" | val SORT)" = name-asc ]'
fp save "$T/outside" size-desc >/dev/null
chk "a folder outside the storage is not remembered" '[ "$(fp where | val START)" = "$SD/Download/Telegram" ]'
fp save "$SD/Download" "nonsense; rm" >/dev/null
chk "an unknown sorting becomes the default" '[ "$(fp where | val SORT)" = date-desc ]'
rm -rf "$SD/Download/Telegram"; mkdir -p "$SD/Download/Telegram"; printf '%s\n' "$KB" > "$SD/Download/Telegram/tg.xml"
fp save "$SD/Download/sub folder" date-desc >/dev/null; rmdir "$SD/Download/sub folder"
chk "the remembered folder is gone: Download again" '[ "$(fp where | val START)" = "$SD/Download" ]'
mkdir -p "$SD/Download/sub folder"
mv "$SD/Download" "$SD/Downloads"
chk "a phone that calls it Downloads" '[ "$(fp where | val START)" = "$SD/Downloads" ]'
mv "$SD/Downloads" "$SD/Download"

# --- what a folder shows
l=$(fp list "$SD/Download")
chk "list: the folder, and ok" '[ "$(echo "$l" | val DIR)" = "$SD/Download" ] && echo "$l" | grep -q "^LIST=ok$"'
chk "folders are listed" 'echo "$l" | grep -q "^E|directory|[0-9]*|[0-9]*|./Telegram$" && echo "$l" | grep -q "|./sub folder$"'
chk "xml files are listed, also with a blank and with capitals" 'echo "$l" | grep -q "^E|regular file|[0-9]*|[0-9]*|./keybox (1).xml$" && echo "$l" | grep -q "|./UPPER.XML$" && echo "$l" | grep -q "|./other.xml$"'
chk "other files are not, by default" '! echo "$l" | grep -q "notes.txt" && ! echo "$l" | grep -q "|./noext$"'
chk "real keyboxes are marked by their content" 'echo "$l" | grep -q "^K|./keybox (1).xml$" && echo "$l" | grep -q "^K|./UPPER.XML$" && ! echo "$l" | grep -q "^K|./other.xml$"'
chk "links are not listed (a folder link, a file link)" '! echo "$l" | grep -q "outlink" && ! echo "$l" | grep -q "linked.xml"'
la=$(fp list "$SD/Download" all)
chk "all files: everything, and a keybox without .xml is marked too" 'echo "$la" | grep -q "|./notes.txt$" && echo "$la" | grep -q "^K|./noext$"'
chk "a folder outside the storage: the storage itself is shown instead" '[ "$(fp list "$T/outside" | val DIR)" = "$SD" ] && [ "$(fp list / | val DIR)" = "$SD" ] && [ "$(fp list "$SD/.." | val DIR)" = "$SD" ]'
chk "a link that leads out of the storage: not followed" '[ "$(fp list "$SD/Download/outlink" | val DIR)" = "$SD" ]'
chk "the apps private folders are not shown" '[ "$(fp list "$SD/Android/data" | val DIR)" = "$SD" ] && [ "$(fp list "$SD/Android/data/com.x" | val DIR)" = "$SD" ] && [ "$(fp list "$SD/Android/obb" | val DIR)" = "$SD" ]'
chk "Android/media is" '[ "$(fp list "$SD/Android/media/app" | val DIR)" = "$SD/Android/media/app" ]'

# --- finding keyboxes in the usual places
f=$(fp find)
chk "find: the keyboxes in Download and Telegram" 'echo "$f" | grep -q "|$SD/Download/keybox (1).xml$" && echo "$f" | grep -q "|$SD/Download/Telegram/tg.xml$" && echo "$f" | grep -q "^FOUND=ok$"'
chk "find: each one once" '[ "$(echo "$f" | grep -c "tg.xml")" = 1 ]'
chk "find: no plain xml, nothing private, nothing through a link" '! echo "$f" | grep -q "other.xml" && ! echo "$f" | grep -q "private.xml" && ! echo "$f" | grep -q "secret.xml"'

# --- reading the chosen file
r=$(fp read "$SD/Download/keybox (1).xml")
chk "read: the file, as it is" '[ "$(echo "$r" | val READ)" = ok ] && [ "$(echo "$r" | sed "1,/^@@DATA@@$/d" | base64 -d)" = "$KB" ]'
chk "read: nothing outside the storage" '[ "$(fp read "$T/outside/secret.xml" | val READ)" = outside ] && [ "$(fp read /etc/passwd | val READ)" = outside ]'
chk "read: not with .. either" '[ "$(fp read "$SD/Download/../../outside/secret.xml" | val READ)" = outside ]'
chk "read: not through a folder link" '[ "$(fp read "$SD/Download/outlink/secret.xml" | val READ)" = outside ]'
chk "read: not a file link" '[ "$(fp read "$SD/Download/linked.xml" | val READ)" = nofile ]'
chk "read: not from an app private folder" '[ "$(fp read "$SD/Android/data/com.x/private.xml" | val READ)" = outside ]'
chk "read: a folder or a missing file is no file" '[ "$(fp read "$SD/Download/Telegram" | val READ)" = nofile ] && [ "$(fp read "$SD/Download/none.xml" | val READ)" = nofile ] && [ "$(fp read keybox.xml | val READ)" = nofile ]'
dd if=/dev/zero of="$SD/Download/big.xml" bs=1024 count=1025 2>/dev/null
chk "read: over 1 MB is refused" '[ "$(fp read "$SD/Download/big.xml" | val READ)" = toobig ]'
chk "nothing outside was touched" '[ "$(cat "$T/outside/secret.xml")" = "$KB" ] && [ "$(ls "$T/outside")" = secret.xml ]'
mkdir -p "$SD/android/data/com.priv" "$SD/Android/OBB/com.priv"
echo "$KB" > "$SD/android/data/com.priv/secret.xml"
echo "$KB" > "$SD/Android/OBB/com.priv/secret.xml"
chk "case-variant android/data is refused" '[ "$(fp read "$SD/android/data/com.priv/secret.xml" | val READ)" = outside ]'
chk "case-variant Android/OBB is refused" '[ "$(fp read "$SD/Android/OBB/com.priv/secret.xml" | val READ)" = outside ]'

# --- a folder with very many files still lists in one go
mkdir -p "$SD/Download/many"; i=0; while [ $i -lt 1200 ]; do : > "$SD/Download/many/f$i.xml"; i=$((i + 1)); done
chk "1200 files in a folder" '[ "$(fp list "$SD/Download/many" | grep -c "^E|")" = 1200 ]'

# --- no storage to list
OMK_TEST_SDCARD="$T/missing"
w=$(fp where)
chk "no storage: says so, lists nothing" '[ -z "$(echo "$w" | val BASE)" ] && echo "$w" | grep -q "^PICK=nostorage$" && [ -z "$(fp list / | grep "^E|")" ]'
chk "usage" 'OMK_TEST_SDCARD="$SD" sh "$P" nonsense >/dev/null 2>&1; [ $? = 2 ]'
rm -rf "$T"
exit $fail

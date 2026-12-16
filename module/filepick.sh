#!/system/bin/sh
# The WebUI's own file picker for a keybox (Keybox tab > Import > From file).
#
# Android's picker filters by the type the phone stored for a file, not by its name or content: a keybox.xml saved by
# Telegram or a browser as a generic binary is greyed out there. This lists the storage itself instead, so a file is
# offered for what it is.
#
# Only the phone's shared storage, the files any file manager shows without root (/sdcard). Nothing above it, no link
# that leads out of it, and not the apps' private folders (Android/data, Android/obb).
#
#   where              BASE=<storage>, START=<folder to open: the last one used, else Download>, SORT=<last sorting>,
#                      PLACE=<id>|<folder> for each usual place that exists (download, documents, telegram, whatsapp)
#   list <dir> [all]   DIR=<folder shown>, then E|<type>|<size>|<time>|./<name> for each folder and each .xml file
#                      (with "all": every file), and K|./<name> for each file that holds a keybox. LIST=ok at the end.
#   find               E|... lines (full paths) of the keyboxes in the usual places, FOUND=ok at the end
#   read <file>        READ=ok, a line @@DATA@@, then the file as base64 (1 MB at most, a real file inside the storage);
#                      else READ=outside|nofile|toobig
#   save <dir> <sort>  remembers the folder and the sorting for next time
ADB="${OMK_TEST_ADB:-/data/adb}"
HOME_DIR="$ADB/omk_control"
STATE="$HOME_DIR/picker"
MARK='<AndroidAttestation'
FMT='E|%F|%s|%Y|%n'

# the shared storage as a real path; the first of these that can be listed
base() {
  for _b in ${OMK_TEST_SDCARD:-/storage/emulated/0 /sdcard /data/media/0}; do
    _p=$(cd "$_b" 2>/dev/null && pwd -P) || continue
    [ -n "$_p" ] && [ "$_p" != / ] && ls "$_p" >/dev/null 2>&1 && { printf '%s\n' "$_p"; return 0; }
  done
  return 1
}
# inside DIR: the real path of that folder when it is in the storage, else fails. A link that leads out of the storage
# resolves to a path outside of it and is refused here.
inside() {
  [ -n "$1" ] || return 1
  _p=$(cd -- "$1" 2>/dev/null && pwd -P) || return 1
  case "$_p" in "$BASE"|"$BASE"/*) ;; *) return 1 ;; esac
  case "$_p/" in "$BASE"/[Aa][Nn][Dd][Rr][Oo][Ii][Dd]/[Dd][Aa][Tt][Aa]/*|"$BASE"/[Aa][Nn][Dd][Rr][Oo][Ii][Dd]/[Oo][Bb][Bb]/*) return 1 ;; esac
  printf '%s\n' "$_p"
}
telegram_dirs() {
  for _d in "$BASE/Download/Telegram" "$BASE/Android/media/org.telegram.messenger/Telegram/Telegram Documents" \
            "$BASE/Android/media/org.telegram.messenger/Telegram/Telegram Files" "$BASE/Telegram/Telegram Documents"; do
    [ -d "$_d" ] && printf '%s\n' "$_d"
  done
}
whatsapp_dirs() {
  for _d in "$BASE/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Documents" "$BASE/WhatsApp/Media/WhatsApp Documents"; do
    [ -d "$_d" ] && printf '%s\n' "$_d"
  done
}
download_dir() { for _d in "$BASE/Download" "$BASE/Downloads"; do [ -d "$_d" ] && { printf '%s\n' "$_d"; return 0; }; done; return 1; }

BASE=$(base) || { echo "BASE="; echo "PICK=nostorage"; exit 0; }

case "$1" in
  where)
    echo "BASE=$BASE"
    last=""; srt=""
    [ -r "$STATE" ] && { IFS= read -r last; IFS= read -r srt; } < "$STATE"
    start=$(inside "$last") || start=$(download_dir) || start=$BASE
    echo "START=$start"
    echo "SORT=$srt"
    d=$(download_dir) && echo "PLACE=download|$d"
    [ -d "$BASE/Documents" ] && echo "PLACE=documents|$BASE/Documents"
    d=$(telegram_dirs | head -n 1); [ -n "$d" ] && echo "PLACE=telegram|$d"
    d=$(whatsapp_dirs | head -n 1); [ -n "$d" ] && echo "PLACE=whatsapp|$d"
    ;;
  list)
    d=$(inside "$2") || d=$BASE
    cd "$d" 2>/dev/null || { echo "LIST=failed"; exit 0; }
    echo "DIR=$d"
    # one "find" hands all names to one "stat" (and one "grep"): no program is started per file, also in a big folder
    if [ "$3" = all ]; then
      find . -maxdepth 1 -mindepth 1 \( -type d -o -type f \) -exec stat -c "$FMT" {} + 2>/dev/null
      find . -maxdepth 1 -mindepth 1 -type f -size -262145c -exec grep -l -s -e "$MARK" {} + 2>/dev/null | sed 's/^/K|/'
    else
      find . -maxdepth 1 -mindepth 1 \( -type d -o -type f -iname '*.xml' \) -exec stat -c "$FMT" {} + 2>/dev/null
      find . -maxdepth 1 -mindepth 1 -type f -iname '*.xml' -size -1048577c -exec grep -l -s -e "$MARK" {} + 2>/dev/null | sed 's/^/K|/'
    fi
    echo "LIST=ok"
    ;;
  find)
    # the usual places only (three folders deep): a search of the whole storage would take too long on an older phone
    NL='
'
    roots="$(download_dir)$NL$BASE/Documents$NL$(telegram_dirs)$NL$(whatsapp_dirs)"
    set --
    OLDIFS=$IFS; IFS=$NL
    for r in $roots; do [ -d "$r" ] && set -- "$@" "$r"; done
    IFS=$OLDIFS
    if [ $# -gt 0 ]; then
      find "$@" -maxdepth 3 -type f -iname '*.xml' -size -1048577c -exec grep -l -s -e "$MARK" {} + 2>/dev/null | sort -u | head -n 200 |
        while IFS= read -r f; do stat -c "$FMT" "$f" 2>/dev/null; done
    fi
    echo "FOUND=ok"
    ;;
  read)
    f=$2
    case "$f" in */*) ;; *) echo "READ=nofile"; exit 0 ;; esac
    d=$(inside "${f%/*}") || { echo "READ=outside"; exit 0; }
    t="$d/${f##*/}"
    { [ -f "$t" ] && [ ! -L "$t" ]; } || { echo "READ=nofile"; exit 0; }
    s=$(stat -c %s "$t" 2>/dev/null)
    case "$s" in ''|*[!0-9]*) echo "READ=nofile"; exit 0 ;; esac
    [ "$s" -le 1048576 ] || { echo "READ=toobig"; exit 0; }
    echo "READ=ok"; echo "@@DATA@@"
    base64 "$t" 2>/dev/null
    ;;
  save)
    d=$(inside "$2") || exit 0
    case "$3" in date-desc|date-asc|name-asc|name-desc|size-desc|size-asc) s=$3 ;; *) s=date-desc ;; esac
    mkdir -p "$HOME_DIR" 2>/dev/null && printf '%s\n%s\n' "$d" "$s" > "$STATE"
    ;;
  *) echo "usage: filepick.sh where|list <dir> [all]|find|read <file>|save <dir> <sort>"; exit 2 ;;
esac
exit 0

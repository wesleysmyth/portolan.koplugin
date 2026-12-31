#!/bin/sh
# Tries the plugin in a real KOReader on a virtual screen: installs the release zip like a user would, then plays test/koreader/drive.lua.
# usage: run.sh STORY KOREADER_FOLDER RELEASE_ZIP_FOLDER OUT_FOLDER [WIDTH HEIGHT]
#   STORY               chart, sleep, signs, book or home, see drive.lua; they can run at the same time, each with an OUT_FOLDER of its own
#   KOREADER_FOLDER     unpacked koreader-linux-*.tar.xz (not changed)
#   RELEASE_ZIP_FOLDER  folder that holds portolan.koplugin, as unpacked from the release
#   OUT_FOLDER          empty folder: gets the settings, the pictures and result.txt
# The story home needs one of the home screens made by others: HOME_SCREEN=FOLDER/bookshelf.koplugin, simpleui.koplugin or zenos.koplugin, unpacked from its release (not changed)
# needs: Xvfb, xdotool, import and compare (ImageMagick), and a place without network: docker run --network none, or unshare --net on a throwaway machine such as a CI runner
set -eu
[ -r /proc/net/dev ] && [ "$(tail -n +3 /proc/net/dev | grep -cv '^ *lo:')" -eq 0 ] || { echo "there is a network here, see the top of this file" >&2; exit 2; }
STORY=$1; KO=$(realpath "$2"); PLUGIN=$(realpath "$3"); OUT=$(realpath "$4"); W=${5:-758}; H=${6:-1024}
case $STORY in chart|sleep|signs|book|home) ;; *) echo "no story $STORY" >&2; exit 2 ;; esac
HERE=$(dirname "$(realpath "$0")")
[ -x "$KO/bin/koreader" ] || { echo "no KOReader in $KO" >&2; exit 2; }
[ -f "$PLUGIN/portolan.koplugin/main.lua" ] || { echo "no portolan.koplugin in $PLUGIN" >&2; exit 2; }
START=filemanager
if [ "$STORY" = home ]; then
    HOME_SCREEN=$(realpath "$HOME_SCREEN")
    [ -f "$HOME_SCREEN/main.lua" ] || { echo "no plugin in $HOME_SCREEN" >&2; exit 2; }
    DRIVE_HOME=$(basename "$HOME_SCREEN" .koplugin); export DRIVE_HOME
    case $DRIVE_HOME in simpleui) START=homescreen_simpleui ;; bookshelf) START=bookshelf ;; zenos) ;; *) echo "unknown home screen $DRIVE_HOME" >&2; exit 2 ;; esac
fi
[ -z "$(ls -A "$OUT")" ] || { echo "$OUT is not empty" >&2; exit 2; }

PLUGINS=$OUT/home/koreader/plugins
mkdir -p "$PLUGINS/drive.koplugin" "$OUT/books" "$OUT/pictures"
cp -r "$PLUGIN/portolan.koplugin" "$PLUGINS/"
if [ "$STORY" = home ]; then cp -r "$HOME_SCREEN" "$PLUGINS/"; fi
cp "$HERE/drive.lua" "$PLUGINS/drive.koplugin/main.lua"
echo 'return { name = "drive", fullname = "Test driver", description = "Not part of Portolan." }' > "$PLUGINS/drive.koplugin/_meta.lua"
cat > "$OUT/home/koreader/settings.reader.lua" <<EOF
return {
    ["home_dir"] = "$OUT/books", ["lastdir"] = "$OUT/books", ["start_with"] = "$START",
    ["quickstart_shown_version"] = 209900000000, ["color_rendering"] = false,
    ["screensaver_type"] = "cover", ["screensaver_show_message"] = true,
    ["statistics"] = { ["is_enabled"] = true, ["min_sec"] = 1, ["max_sec"] = 120 },
}
EOF

export XDG_CONFIG_HOME="$OUT/home" DRIVE_OUT="$OUT" DRIVE_STORY="$STORY" SDL_VIDEODRIVER=x11
export EMULATE_READER_W="$W" EMULATE_READER_H="$H" EMULATE_READER_DPI="${DPI:-212}"
case $STORY in signs) DISPLAY=:96 ;; chart) DISPLAY=:97 ;; sleep) DISPLAY=:98 ;; book) DISPLAY=:99 ;; home) DISPLAY=:95 ;; esac
export DISPLAY
Xvfb "$DISPLAY" -screen 0 "${W}x${H}x24" >/dev/null 2>&1 &
SCREEN=$!
trap 'kill $SCREEN 2>/dev/null || true' EXIT
sleep 1
timeout "${LIMIT:-240}" "$KO/bin/koreader" "$OUT/books" > "$OUT/koreader.log" 2>&1 || echo "KOReader ended with code $?" >> "$OUT/result.txt"
cat "$OUT/result.txt"
grep -iE 'portolan.*(error|stopped|attempt)|attempt to|stack traceback' "$OUT/koreader.log" | head -20 || true
grep -q '^done, 0 failed' "$OUT/result.txt"

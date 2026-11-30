#!/usr/bin/env bash
REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
SETTINGS_FILE=$(mktemp)
target_key() { case "$1" in gtk) printf gtk;; qt-kde) printf qtKde;; dark-reader) printf darkReader;; pear) printf pear;; *) return 1;; esac; }
eval "$(sed -n '/^target_enabled()/,/^}$/p' $REPO/bin/hyprchroma)"
# Omarchy from before 4.6 until the section that takes 4.6 up below, so this
# machine's Omarchy does not decide Qt/KDE's default.
omarchy_themes_qt(){ false; }
eval "$(sed -n '/^declare -A FRAMEWORK_SWITCH/,/^FRAMEWORKS_READ=0$/p;/^read_framework_switches()/,/^}$/p' $REPO/bin/hyprchroma)"
chk(){ [[ $2 == "$3" ]] && echo "  PASS $1" || echo "  FAIL $1: got $2 want $3"; }
r(){ target_enabled "$1" && echo enabled || echo disabled; }

printf '{"frameworks":{"gtk":false,"qtKde":false,"darkReader":true,"pear":true}}' > "$SETTINGS_FILE"
chk "gtk false -> disabled"        "$(r gtk)"         "disabled"
chk "qt-kde false -> disabled"     "$(r qt-kde)"      "disabled"
chk "dark-reader true -> enabled"  "$(r dark-reader)" "enabled"
printf '{"frameworks":{}}' > "$SETTINGS_FILE"
chk "missing key -> enabled"       "$(r gtk)"         "enabled"
printf '{}' > "$SETTINGS_FILE"
chk "no frameworks -> enabled"     "$(r gtk)"         "enabled"
printf 'not json' > "$SETTINGS_FILE"
chk "corrupt file -> enabled"      "$(r gtk)"         "enabled"
rm -f "$SETTINGS_FILE"
chk "absent file -> enabled"       "$(r gtk)"         "enabled"

# --- read once per sync -------------------------------
# The same answers from one read as from a jq per check, and nothing new can
# turn an opt-in framework on.
target_key() { case "$1" in gtk) printf gtk;; qt-kde) printf qtKde;; dark-reader) printf darkReader;; pear) printf pear;;
                 flatpak) printf flatpak;; icons) printf icons;; browsers) printf browsers;; *) return 1;; esac; }
both(){ local a b; FRAMEWORKS_READ=0; a=$(r "$1"); read_framework_switches; b=$(r "$1"); FRAMEWORKS_READ=0; echo "$a/$b"; }
printf '{"frameworks":{"gtk":false,"qtKde":false,"darkReader":true,"pear":"true","flatpak":1,"icons":"yes"}}' > "$SETTINGS_FILE"
chk "one read agrees with a jq per check, value by value" \
  "$(both gtk) $(both qt-kde) $(both dark-reader) $(both pear) $(both flatpak) $(both icons) $(both browsers)" \
  "disabled/disabled disabled/disabled enabled/enabled enabled/enabled disabled/disabled disabled/disabled disabled/disabled"
for content in '{"frameworks":{}}' '{}' 'not json' '{"frameworks":[true]}' '{"frameworks":null}'; do
  printf '%s' "$content" > "$SETTINGS_FILE"
  chk "...and for $content" "$(both gtk) $(both flatpak)" "enabled/enabled disabled/disabled"
done
rm -f "$SETTINGS_FILE"
chk "...and with no file" "$(both gtk) $(both icons)" "enabled/enabled disabled/disabled"
# A value crafted to read as another line must not switch an opt-in framework on.
printf '{"frameworks":{"qtKde":"x\\nflatpak\\ttrue","icons\\ttrue":false,"browsers\\n":true}}' > "$SETTINGS_FILE"
read_framework_switches
chk "a value or key crafted as another line enables nothing" \
  "$(r flatpak) $(r icons) $(r browsers) $(r qt-kde)" "disabled disabled disabled disabled"
FRAMEWORKS_READ=0
printf '{"frameworks":{"flatpak":true}}' > "$SETTINGS_FILE"; read_framework_switches
printf '{"frameworks":{"flatpak":false}}' > "$SETTINGS_FILE"; read_framework_switches
chk "each read replaces the last; nothing is kept from it" "$(r flatpak)" "disabled"
rm -f "$SETTINGS_FILE"
chk "the sync reads them once, right after it takes the lock" \
  "$(grep -B1 '^read_framework_switches$' "$REPO/bin/hyprchroma" | head -1)" "fi"

# --- Omarchy 4.6 themes Qt itself: Qt/KDE is off unless switched on ----------
# The check is stubbed both ways, so this machine's Omarchy does not decide it.
eval "$(sed -n '/^omarchy_themes_qt()/,/^}$/p' "$REPO/bin/hyprchroma")"
real_check=$(declare -f omarchy_themes_qt)
for omarchy in before-4.6 4.6; do
  if [[ $omarchy == 4.6 ]]; then omarchy_themes_qt(){ true; }; else omarchy_themes_qt(){ false; }; fi
  results=""
  for content in '{}' '{"frameworks":{"qtKde":true}}' '{"frameworks":{"qtKde":false}}'; do
    printf '%s' "$content" > "$SETTINGS_FILE"
    results+="$(both qt-kde) "
  done
  want="enabled/enabled enabled/enabled disabled/disabled "
  [[ $omarchy == 4.6 ]] && want="disabled/disabled enabled/enabled disabled/disabled "
  chk "Qt/KDE on Omarchy $omarchy: nothing recorded, on, off" "$results" "$want"
  printf '{}' > "$SETTINGS_FILE"
  chk "...while GTK keeps its default (Omarchy $omarchy)" "$(both gtk)" "enabled/enabled"
done
rm -f "$SETTINGS_FILE"
eval "$real_check"

# The check itself: Omarchy's omarchy-theme-set-qt, where Omarchy keeps its
# commands or under OMARCHY_PATH. The packaged place is moved into a scratch
# folder so this machine's Omarchy does not answer.
fake=$(mktemp -d)
eval "$(sed -n '/^omarchy_themes_qt()/,/^}$/p' "$REPO/bin/hyprchroma" | sed "s|/usr/share/omarchy/bin|$fake/packaged|")"
mkdir -p "$fake/packaged" "$fake/dev/bin"
chk "without omarchy-theme-set-qt, Omarchy is from before 4.6" \
  "$(OMARCHY_PATH=$fake/dev omarchy_themes_qt && echo 4.6 || echo older)" "older"
touch "$fake/dev/bin/omarchy-theme-set-qt"
chk "...a dev checkout under OMARCHY_PATH with it is 4.6" \
  "$(OMARCHY_PATH=$fake/dev omarchy_themes_qt && echo 4.6 || echo older)" "4.6"
chk "...but only an absolute OMARCHY_PATH is looked in" \
  "$(cd "$fake" && OMARCHY_PATH=dev omarchy_themes_qt && echo 4.6 || echo older)" "older"
touch "$fake/packaged/omarchy-theme-set-qt"
chk "...and the packaged one is 4.6 whatever OMARCHY_PATH says" \
  "$(OMARCHY_PATH= omarchy_themes_qt && echo 4.6 || echo older)" "4.6"
chk "the state helper decides it the same way" "$(python3 - "$REPO" "$fake" <<'PY'
import os, sys, types
from pathlib import Path
helper = sys.argv[1] + "/lib/hyprchroma-state"
st = types.ModuleType("st"); st.__dict__["__file__"] = helper
exec(compile(open(helper).read(), "st", "exec"), st.__dict__)
fake = Path(sys.argv[2])
st.OMARCHY_PACKAGED_BIN = fake / "none"
answers = []
for path in (str(fake / "nowhere"), str(fake / "dev"), "dev"):
    os.environ["OMARCHY_PATH"] = path
    answers.append(st.omarchy_themes_qt())
st.OMARCHY_PACKAGED_BIN = fake / "packaged"
os.environ["OMARCHY_PATH"] = ""
answers.append(st.omarchy_themes_qt())
print(answers)
PY
)" "[False, True, False, True]"
rm -rf "$fake"

# Switching another framework records Qt/KDE's default, which on 4.6 is off:
# it used to record it on for every machine.
chk "the switch's write records Qt/KDE's default from the same check" \
  "$(grep -c '^frameworks.setdefault("qtKde", sys.argv\[4\] == "true")$' "$REPO/bin/hyprchroma"),$(grep -c '^ *omarchy_themes_qt && qt_default=false$' "$REPO/bin/hyprchroma")" "1,1"

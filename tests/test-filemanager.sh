#!/usr/bin/env bash
# File manager: Folio or Nautilus, as filemanager-switch picks it, and
# everything that opens a file manager pointed at it. Runs the real helper in a
# scratch home with the session left alone (no bus reload, no portal restart):
# nothing outside the scratch folder is read for writing or written.
REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
set -uo pipefail
chk(){ [[ $2 == "$3" ]] && echo "  PASS $1" || echo "  FAIL $1: got [$2] want [$3]"; }

ROOT=$(mktemp -d); trap 'rm -rf "$ROOT"' EXIT
H=$ROOT/home; C=$H/.config
mkdir -p "$C/hypr" "$C/xdg-desktop-portal" "$ROOT/run" && chmod 700 "$ROOT/run"
FM(){ env -i PATH=/usr/bin HOME="$H" XDG_RUNTIME_DIR="$ROOT/run" HYPRCHROMA_FILEMANAGER_NO_SESSION=1 \
        "$REPO/bin/hyprchroma" file-manager "$@"; }
BINDINGS=$C/hypr/bindings.lua
PORTALS=$C/xdg-desktop-portal/hyprland-portals.conf
OVERRIDE=$H/.local/share/dbus-1/services/org.freedesktop.FileManager1.service
printf 'o.bind("SUPER + RETURN", "Terminal", "uwsm-app -- xdg-terminal-exec")\n' > "$BINDINGS"
printf '[preferred]\ndefault=hyprland;gtk\norg.freedesktop.impl.portal.FileChooser=folio;gtk\n' > "$PORTALS"
have(){ [[ -x /usr/bin/$1 ]]; }

if have nautilus && have folio; then
  FM use nautilus >/dev/null
  chk "choosing Nautilus records it where filemanager-switch does" "$(cat "$C/filemanager-switch/choice")" "nautilus"
  chk "...opens folders in it" "$(env -i PATH=/usr/bin HOME="$H" xdg-mime query default inode/directory)" "org.gnome.Nautilus.desktop"
  chk "...answers Show in folder with it" "$(sed -n 's/^Exec=//p' "$OVERRIDE")" "/usr/bin/nautilus --gapplication-service"
  chk "...gives open and save dialogs to GTK, as Nautilus has none" \
    "$(grep -c '^org.freedesktop.impl.portal.FileChooser=gtk$' "$PORTALS"),$(grep -c '^default=hyprland;gtk$' "$PORTALS")" "1,1"
  chk "...and points Super+Shift+F at it, once, after the user's own keys" \
    "$(grep -c 'hyprchroma file-manager open"' "$BINDINGS"),$(grep -c 'hyprchroma file-manager open --cwd"' "$BINDINGS"),$(head -1 "$BINDINGS" | grep -c 'SUPER + RETURN')" "1,1,1"
  json=$(FM status --json)
  chk "the status the panel reads says it is all in step" \
    "$(jq -r '[.choice, .installed.folio, .installed.nautilus, .keys, .inStep] | map(tostring) | join(",")' <<<"$json")" "nautilus,true,true,managed,true"
  FM use nautilus >/dev/null; FM use folio >/dev/null
  chk "Folio takes everything back, with its own file chooser first" \
    "$(cat "$C/filemanager-switch/choice"),$(sed -n 's/^Exec=//p' "$OVERRIDE"),$(sed -n 's/^org.freedesktop.impl.portal.FileChooser=//p' "$PORTALS")" "folio,/usr/bin/folio,folio;gtk"
  chk "switching again and back adds no second keybinding block" "$(grep -c '^-- >>> filemanager-switch >>>$' "$BINDINGS")" "1"

  # A portal configuration without a FileChooser line gets one under
  # [preferred]; none at all is not made.
  printf '[preferred]\ndefault=hyprland;gtk\n' > "$PORTALS"
  FM use nautilus >/dev/null
  chk "a portal configuration without a file chooser gets one, under [preferred]" \
    "$(sed -n '2p' "$PORTALS")" "org.freedesktop.impl.portal.FileChooser=gtk"
  rm -f "$PORTALS"; FM use folio >/dev/null
  chk "...and none is made where there was none" "$([[ -e $PORTALS ]] && echo made || echo none)" "none"

  # An override of the user's own is kept beside it.
  printf '[D-BUS Service]\nName=org.freedesktop.FileManager1\nExec=/opt/mine\n' > "$OVERRIDE"
  FM use nautilus >/dev/null
  chk "a FileManager1 override of the user's own is kept beside ours" \
    "$(sed -n 's/^Exec=//p' "$OVERRIDE.bak.omarchroma"),$(sed -n 's/^Exec=//p' "$OVERRIDE")" "/opt/mine,/usr/bin/nautilus --gapplication-service"

  # filemanager-switch's own block reads the same choice file: it is left as it is.
  printf 'o.bind("SUPER + RETURN", "Terminal", "x")\n\n-- >>> filemanager-switch >>>\no.bind("SUPER + SHIFT + F", "File manager", "filemanager-switch open")\n-- <<< filemanager-switch <<<\n' > "$BINDINGS"
  cp "$BINDINGS" "$ROOT/theirs"
  FM use folio >/dev/null
  chk "a block filemanager-switch added is kept, and no second is added" "$(cmp -s "$BINDINGS" "$ROOT/theirs" && echo kept || echo changed)" "kept"
  FM forget-keys
  chk "...and uninstalling leaves it, as it runs no hyprchroma" "$(cmp -s "$BINDINGS" "$ROOT/theirs" && echo kept || echo changed)" "kept"

  # Uninstalling takes out our block, and only that.
  printf 'o.bind("SUPER + RETURN", "Terminal", "x")\n' > "$BINDINGS"
  FM use nautilus >/dev/null; FM forget-keys
  chk "uninstalling takes out the block that runs hyprchroma, and nothing else" "$(cat "$BINDINGS")" 'o.bind("SUPER + RETURN", "Terminal", "x")'

  # A dotfile manager's links are written through.
  mkdir -p "$H/dotfiles"; mv "$BINDINGS" "$H/dotfiles/bindings.lua"; ln -s "$H/dotfiles/bindings.lua" "$BINDINGS"
  FM use folio >/dev/null
  chk "a linked bindings.lua is written through, and stays a link" \
    "$([[ -L $BINDINGS ]] && echo link || echo file),$(grep -c 'hyprchroma file-manager open"' "$H/dotfiles/bindings.lua")" "link,1"
  FM forget-keys; rm -f "$BINDINGS"; mv "$H/dotfiles/bindings.lua" "$BINDINGS"

  # A FIFO where a file is read is not waited on.
  rm -f "$BINDINGS"; mkfifo "$BINDINGS"
  rc=0; timeout 20 env -i PATH=/usr/bin HOME="$H" XDG_RUNTIME_DIR="$ROOT/run" HYPRCHROMA_FILEMANAGER_NO_SESSION=1 \
    "$REPO/bin/hyprchroma" file-manager use nautilus >/dev/null 2>&1 || rc=$?
  chk "a FIFO in bindings.lua's place is neither waited on nor replaced" "$rc,$([[ -p $BINDINGS ]] && echo fifo || echo replaced)" "0,fifo"
  rm -f "$BINDINGS"
else
  echo "  PASS (Folio and Nautilus are not both installed here; the switching checks need them)"
fi

# --- refused without changing anything ---------------------------------------
# A copy whose Nautilus is somewhere it is not, so it reads as not installed.
mkdir -p "$ROOT/lib"
cp "$REPO/lib/hyprchroma-state" "$ROOT/lib/"
sed 's|\[\[ -x /usr/bin/nautilus \]\]|[[ -x /nonexistent/nautilus ]]|' "$REPO/lib/hyprchroma-filemanager" > "$ROOT/lib/hyprchroma-filemanager"
chmod +x "$ROOT/lib/hyprchroma-filemanager"
rm -rf "$C/filemanager-switch"
rc=0; out=$(env -i PATH=/usr/bin HOME="$H" HYPRCHROMA_FILEMANAGER_NO_SESSION=1 "$ROOT/lib/hyprchroma-filemanager" use nautilus 2>&1) || rc=$?
chk "a file manager that is not installed is refused, and says where to install it" \
  "$rc,$(grep -c "Settings can install it" <<<"$out"),$([[ -e $C/filemanager-switch ]] && echo written || echo untouched)" "3,1,untouched"
rc=0; FM use thunar >/dev/null 2>&1 || rc=$?
chk "anything but Folio and Nautilus is refused" "$rc" "2"

# --- symlink confinement: service/choice/backup replace links; dotfiles validate -
mkdir -p "$ROOT/fmstub/bin" "$ROOT/fmstub/lib"
cp "$REPO/lib/hyprchroma-state" "$ROOT/fmstub/lib/"
sed -e 's|\[\[ -x /usr/bin/nautilus \]\]|true|' \
    -e 's|\[\[ -x /usr/bin/folio \]\]|true|' \
    "$REPO/lib/hyprchroma-filemanager" > "$ROOT/fmstub/lib/hyprchroma-filemanager"
chmod +x "$ROOT/fmstub/lib/hyprchroma-filemanager"
printf '#!/usr/bin/env bash\nexit 0\n' > "$ROOT/fmstub/bin/xdg-mime"
printf '#!/usr/bin/env bash\n[[ $1 == query && $2 == default ]] && echo org.gnome.Nautilus.desktop\nexit 0\n' > "$ROOT/fmstub/bin/xdg-mime"
chmod +x "$ROOT/fmstub/bin/xdg-mime"
FM_SAFE(){ env -i PATH="$ROOT/fmstub/bin:/usr/bin" HOME="$H" XDG_RUNTIME_DIR="$ROOT/run" HYPRCHROMA_FILEMANAGER_NO_SESSION=1 \
             "$ROOT/fmstub/lib/hyprchroma-filemanager" "$@"; }

mkdir -p "$(dirname -- "$OVERRIDE")" "$(dirname -- "$C/filemanager-switch/choice")" "$C/hypr" "$C/xdg-desktop-portal"
secret=$H/secret-token; printf 'SECRET\n' > "$secret"; chmod 600 "$secret"
ln -sf "$secret" "$OVERRIDE"
FM_SAFE use nautilus >/dev/null 2>&1
chk "a symlinked D-Bus override is replaced, never copied into .bak or overwritten" \
  "$([[ -L $OVERRIDE ]] && echo link || echo file),$([[ -e $OVERRIDE.bak.omarchroma ]] && echo leaked || echo none),$(cat "$secret")" \
  "file,none,SECRET"

victim=$H/victim-bak; printf 'KEEP\n' > "$victim"
printf '[D-BUS Service]\nName=org.freedesktop.FileManager1\nExec=/opt/mine\n' > "$OVERRIDE"
ln -sf "$victim" "$OVERRIDE.bak.omarchroma"
FM_SAFE use nautilus >/dev/null 2>&1
chk "a symlinked .bak.omarchroma is replaced with mode 600, leaving target untouched" \
  "$([[ -L $OVERRIDE.bak.omarchroma ]] && echo link || echo file),$(stat -c %a "$OVERRIDE.bak.omarchroma"),$(cat "$victim")" \
  "file,600,KEEP"

choice_victim=$H/victim-choice; printf 'OLD\n' > "$choice_victim"
ln -sf "$choice_victim" "$C/filemanager-switch/choice"
FM_SAFE use nautilus >/dev/null 2>&1
chk "a symlinked choice file is replaced, leaving target untouched" \
  "$([[ -L $C/filemanager-switch/choice ]] && echo link || echo file),$(cat "$choice_victim")" "file,OLD"

outside_fm=$ROOT/outside-bindings.lua; printf 'OUT\n' > "$outside_fm"
ln -sf "$outside_fm" "$BINDINGS"
FM_SAFE use nautilus >/dev/null 2>&1
chk "a bindings.lua symlink pointing outside HOME is refused" \
  "$(cat "$outside_fm"),$([[ -L $BINDINGS ]] && echo link)" "OUT,link"
ln -sf "$H/dangling-bindings.lua" "$BINDINGS"
FM_SAFE use nautilus >/dev/null 2>&1
chk "a dangling bindings.lua symlink creates nothing" \
  "$([[ -e $H/dangling-bindings.lua ]] && echo created || echo none)" "none"
rm -f "$BINDINGS"

# --- wiring --------------------------------------------------------------------
chk "the helper is packaged and syntax-checked with the rest" \
  "$(grep -c 'install -Dm755 lib/hyprchroma-filemanager' "$REPO/Makefile"),$(grep -c 'lib/hyprchroma-filemanager share/hooks' "$REPO/Makefile")" "1,1"
chk "setup installs one from the panel, in a terminal, taking over only the shared service file" \
  "$(grep -c '^if \[\[ ${1:-} == --file-manager \]\]; then$' "$REPO/bin/hyprchroma-setup"),$(grep -c 'run_sudo pacman -S --needed --overwrite "$FILEMANAGER_SERVICE" "$fm"' "$REPO/bin/hyprchroma-setup")" "1,1"
chk "the panel shows it in Settings, on f, and offers the install for one not installed" \
  "$(grep -c 'text: "File manager  (f)"' "$REPO/Panel.qml"),$(grep -c 'if (key === "f") { root.toggleFileManager(); return }' "$REPO/Panel.qml"),$(grep -c 'root.setupScript, "--file-manager", name ]' "$REPO/Panel.qml")" "1,1,1"
chk "the panel grays out and disables Folio on Omarchy 4.5 and below" \
  "$(grep -c 'readonly property bool folioAvailable: root.omarchyThemesQt || root.fileManagerInstalled("folio")' "$REPO/Panel.qml"),$(grep -c '!root.folioAvailable ? "Folio (not available)"' "$REPO/Panel.qml"),$(grep -c 'enabled: root.folioAvailable' "$REPO/Panel.qml"),$(grep -c 'opacity: root.folioAvailable ? 1 : 0.45' "$REPO/Panel.qml"),$(grep -c 'if (name === "folio" && !root.folioAvailable) return' "$REPO/Panel.qml"),$(grep -c 'if (!root.folioAvailable) {' "$REPO/Panel.qml")" "1,1,1,1,1,1"
chk "uninstalling the package takes Omarchroma's keys out first, so Super+Shift+F never runs a missing command" \
  "$(awk '/hyprchroma file-manager forget-keys/{f=NR} /run_sudo pacman -R hyprchroma/{p=NR} END{print (f && p && f < p) ? "first" : "after"}' "$REPO/bin/hyprchroma-uninstall")" "first"

# --- Omarchy 4.5 and below (no omarchy-theme-set-qt, no Folio) ----------------
OM45_H=$ROOT/om45/home
mkdir -p "$OM45_H/.config" "$ROOT/om45/lib" "$ROOT/om45/setup/bin"
cp "$REPO/lib/hyprchroma-state" "$ROOT/om45/lib/"
sed -e 's|/usr/share/omarchy/bin/omarchy-theme-set-qt|/nonexistent/omarchy-theme-set-qt|g' \
    -e 's|\[\[ -x /usr/bin/folio \]\]|[[ -x /nonexistent/folio ]]|g' \
    -e 's|\[\[ -x /usr/bin/nautilus \]\]|true|g' \
    "$REPO/lib/hyprchroma-filemanager" > "$ROOT/om45/lib/hyprchroma-filemanager"
chmod +x "$ROOT/om45/lib/hyprchroma-filemanager"
FM45(){ env -i PATH=/usr/bin HOME="$OM45_H" HYPRCHROMA_FILEMANAGER_NO_SESSION=1 \
        "$ROOT/om45/lib/hyprchroma-filemanager" "$@"; }

om45_json=$(FM45 status --json)
chk "on Omarchy 4.5 and below without Folio, status defaults to Nautilus and marks Folio not installed" \
  "$(jq -r '[.choice, .installed.folio] | map(tostring) | join(",")' <<<"$om45_json")" "nautilus,false"
om45_status=$(FM45 status)
chk "...and text status labels Folio as not available in Omarchy 4.5 and below" \
  "$(grep -c 'not available (Omarchy 4.5 and below)' <<<"$om45_status")" "1"
rc=0; om45_use=$(FM45 use folio 2>&1) || rc=$?
chk "...and choosing Folio is refused without touching config" \
  "$rc,$(grep -c 'not available in Omarchy 4.5 and below' <<<"$om45_use"),$([[ -e $OM45_H/.config/filemanager-switch ]] && echo written || echo untouched)" "3,1,untouched"

sed -e 's|/usr/share/omarchy/bin/omarchy-theme-set-qt|/nonexistent/omarchy-theme-set-qt|g' \
    -e 's|\[\[ ! -x /usr/bin/folio \]\]|true|g' \
    "$REPO/bin/hyprchroma-setup" > "$ROOT/om45/setup/bin/hyprchroma-setup"
chmod +x "$ROOT/om45/setup/bin/hyprchroma-setup"
rc=0; om45_setup=$(env -i PATH=/usr/bin HOME="$OM45_H" "$ROOT/om45/setup/bin/hyprchroma-setup" --file-manager folio </dev/null 2>&1) || rc=$?
chk "setup --file-manager folio refuses on Omarchy 4.5 and below" \
  "$rc,$(grep -c 'Folio is not available in Omarchy 4.5 and below.' <<<"$om45_setup")" "1,1"

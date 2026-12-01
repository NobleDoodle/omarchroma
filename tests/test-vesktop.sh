#!/usr/bin/env bash
# Vesktop (Discord): the theme goes into its QuickCSS, which it applies at
# once, as one block between two marker lines at the top. Everything else in
# the file is the user's. Runs the real script against a scratch home and a
# fake Vesktop configuration; no real Vesktop, profile or session bus.
REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
set -uo pipefail
chk(){ [[ $2 == "$3" ]] && echo "  PASS $1" || echo "  FAIL $1: got [$2] want [$3]"; }

HOME=$(mktemp -d); export HOME
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME DBUS_SESSION_BUS_ADDRESS
export XDG_RUNTIME_DIR=$HOME/run HYPRCHROMA_NO_AUTO_RESTART=1
mkdir -p -m 700 "$XDG_RUNTIME_DIR"
trap 'rm -rf "$HOME"' EXIT
source "$REPO/tests/lib-omarchy.sh"
seed_omarchy_theme
H=$REPO/bin/hyprchroma
Q=$HOME/.config/vesktop/settings/quickCss.css
BEGIN='/* Omarchroma: begin. Written from your Omarchy theme at every theme change; edits between these two lines are replaced. */'
END='/* Omarchroma: end */'
accent=$(sed -n 's/^accent = "\(#[0-9a-f]*\)"/\1/p' "$HOME/.local/state/omarchy/current/theme/colors.toml")

# --- opt-in, under Additional Apps -------------------------------------------
"$H" --target=vesktop --set-enabled=true --quiet >/dev/null 2>&1
chk "a Vesktop never started has nothing made for it" \
  "$([[ -e $HOME/.config/vesktop ]] && echo made || echo none),$(jq -r '.vesktop' "$HOME/.local/state/hyprchroma/status.json")" "none,not-installed"
"$H" --target=vesktop --set-enabled=false --quiet >/dev/null 2>&1
chk "it is off unless switched on" \
  "$(eval "$(sed -n '/^target_key()/,/^}$/p;/^omarchy_themes_qt()/,/^}$/p;/^target_enabled()/,/^}$/p' "$H")"
     SETTINGS_FILE=$(mktemp); printf '{}' > "$SETTINGS_FILE"; target_enabled vesktop && echo on || echo off; rm -f "$SETTINGS_FILE")" "off"

# --- the block, at the top, with the user's own rules kept below it ----------
mkdir -p "$HOME/.config/vesktop/settings"
printf '{"useQuickCss": true, "enabledThemes": []}\n' > "$HOME/.config/vesktop/settings/settings.json"
printf '/* mine */\n.foo { color: red; }\n' > "$Q"
"$H" --target=vesktop --set-enabled=true --quiet >/dev/null 2>&1
chk "switched on, it writes the block first, the user's rules after it" \
  "$(head -1 "$Q"),$(grep -c '^/\* mine \*/$' "$Q"),$(awk -v e="$END" '$0 == e {end = NR} /^\.foo/ {foo = NR} END {print (end && foo > end) ? "after" : "before"}' "$Q")" \
  "$BEGIN,1,after"
chk "...in the theme's colors, on Discord's own variables" \
  "$(grep -c "^  --om-accent: $accent;$" "$Q"),$(grep -c '^  --background-base-lower: var(--om-bg);$' "$Q"),$(grep -c '^  --text-default: var(--om-fg);$' "$Q")" "1,1,1"
chk "the status says so" "$(jq -r '.vesktop' "$HOME/.local/state/hyprchroma/status.json")" "synchronized"
sed -i 's/^accent = .*/accent = "#123456"/' "$HOME/.local/state/omarchy/current/theme/colors.toml"
"$H" --force --quiet >/dev/null 2>&1
chk "a theme change rewrites the block in place, once" \
  "$(grep -c "^  --om-accent: #123456;$" "$Q"),$(grep -cxF "$BEGIN" "$Q"),$(grep -cxF "$END" "$Q"),$(grep -c '^\.foo' "$Q")" "1,1,1,1"
before=$(stat -c %Y.%i "$Q")
"$H" --force --quiet >/dev/null 2>&1
chk "nothing changed, nothing is written" "$(stat -c %Y.%i "$Q")" "$before"

# --- QuickCSS switched off in Vesktop is said, not changed --------------------
printf '{"useQuickCss": false}\n' > "$HOME/.config/vesktop/settings/settings.json"
out=$("$H" --target=vesktop --force 2>&1)
chk "QuickCSS switched off in Vesktop is reported, and left off" \
  "$(grep -q 'QuickCSS is switched off in Vesktop' <<<"$out" && echo said),$(jq -r '.useQuickCss' "$HOME/.config/vesktop/settings/settings.json")" "said,false"

# --- switching off takes out exactly the block --------------------------------
"$H" --target=vesktop --set-enabled=false --quiet >/dev/null 2>&1
chk "switching off leaves the user's QuickCSS exactly as it was" "$(cat "$Q")" "$(printf '/* mine */\n.foo { color: red; }')"

# --- a broken block is not cut into --------------------------------------------
printf '%s\n.x{}\n/* mine */\n' "$BEGIN" > "$Q"
cp "$Q" "$HOME/broken"
"$H" --target=vesktop --set-enabled=true --quiet >/dev/null 2>&1
chk "a begin marker with no end is left alone, and reported" \
  "$(cmp -s "$Q" "$HOME/broken" && echo untouched || echo changed),$(jq -r '.vesktop' "$HOME/.local/state/hyprchroma/status.json")" "untouched,failed"
"$H" --target=vesktop --set-enabled=false --quiet >/dev/null 2>&1
chk "...and switching off leaves it alone too" "$(cmp -s "$Q" "$HOME/broken" && echo untouched || echo changed)" "untouched"

# --- a QuickCSS that is not a regular file, or a link through to one -----------
rm -f "$Q"; mkfifo "$Q"
rc=0; timeout 30 "$H" --target=vesktop --set-enabled=true --quiet >/dev/null 2>&1 || rc=$?
chk "a FIFO in QuickCSS's place is not waited on, nor replaced, and is reported" \
  "$rc,$([[ -p $Q ]] && echo fifo || echo replaced),$(jq -r '.vesktop' "$HOME/.local/state/hyprchroma/status.json")" "0,fifo,failed"
rm -f "$Q"; mkdir -p "$HOME/dotfiles"; printf '.mine{}\n' > "$HOME/dotfiles/quickCss.css"; ln -s "$HOME/dotfiles/quickCss.css" "$Q"
"$H" --target=vesktop --force --quiet >/dev/null 2>&1
chk "a dotfile manager's link is written through, and stays a link" \
  "$([[ -L $Q ]] && echo link || echo file),$(head -1 "$HOME/dotfiles/quickCss.css"),$(tail -1 "$HOME/dotfiles/quickCss.css")" "link,$BEGIN,.mine{}"
"$H" --target=vesktop --set-enabled=false --quiet >/dev/null 2>&1

# --- unsafe symlinks are refused on native Vesktop -----------------------------
outside=$HOME/../vesktop-outside.css
printf 'OUTSIDE\n' > "$outside"
rm -f "$Q"; ln -s "$outside" "$Q"
"$H" --target=vesktop --set-enabled=true --quiet >/dev/null 2>&1 || true
chk "a native symlink outside HOME is refused, leaving the target untouched" \
  "$(cat "$outside"),$([[ -L $Q ]] && echo link)" "OUTSIDE,link"
rm -f "$outside" "$Q"
ln -s "$HOME/does-not-exist.css" "$Q"
"$H" --target=vesktop --set-enabled=true --quiet >/dev/null 2>&1 || true
chk "a dangling native symlink creates nothing at its target" \
  "$([[ -e $HOME/does-not-exist.css ]] && echo created || echo none)" "none"
rm -f "$Q"

# --- the Flatpak's configuration too, confined to its sandbox ------------------
F=$HOME/.var/app/dev.vencord.Vesktop/config/vesktop/settings
mkdir -p "$F"
"$H" --target=vesktop --set-enabled=true --quiet >/dev/null 2>&1
chk "the Flatpak's QuickCSS is themed alongside, made if it is not there yet" "$(head -1 "$F/quickCss.css")" "$BEGIN"

# Symlinked quickCss.css, dangling symlink, linked settings dir, and JSON bomb
# inside the Flatpak sandbox are all refused without writing outside.
rm -rf "$HOME/.config/vesktop"
fvictim=$HOME/flatpak-victim.css; printf 'PRIVATE\n' > "$fvictim"
rm -f "$F/quickCss.css"; ln -s "$fvictim" "$F/quickCss.css"
"$H" --target=vesktop --force --quiet >/dev/null 2>&1 || true
chk "a Flatpak symlinked quickCss.css is refused, leaving the host file untouched" \
  "$(cat "$fvictim"),$(jq -r '.vesktop' "$HOME/.local/state/hyprchroma/status.json")" "PRIVATE,failed"
rm -f "$F/quickCss.css"; ln -s "$HOME/flatpak-dangling.css" "$F/quickCss.css"
"$H" --target=vesktop --force --quiet >/dev/null 2>&1 || true
chk "a dangling Flatpak symlink creates nothing outside the sandbox" \
  "$([[ -e $HOME/flatpak-dangling.css ]] && echo created || echo none)" "none"
rm -f "$F/quickCss.css"
python3 -I - "$F/settings.json" <<'PY'
import pathlib, sys
pathlib.Path(sys.argv[1]).write_text('{"a":' * 200000 + '1' + '}' * 200000)
PY
"$H" --target=vesktop --force --quiet >/dev/null 2>&1
chk "a nesting bomb in Flatpak settings.json does not crash sync" \
  "$(jq -r '.vesktop' "$HOME/.local/state/hyprchroma/status.json")" "synchronized"
rm -rf "$F"; mkdir -p "$HOME/outside-vesktop"
ln -s "$HOME/outside-vesktop" "$F"
"$H" --target=vesktop --force --quiet >/dev/null 2>&1 || true
chk "a Flatpak settings directory linked out of the sandbox is refused" \
  "$([[ -e $HOME/outside-vesktop/quickCss.css ]] && echo escaped || echo confined),$(jq -r '.vesktop' "$HOME/.local/state/hyprchroma/status.json")" "confined,failed"
rm -f "$F"; mkdir -p "$F"
"$H" --target=vesktop --force --quiet >/dev/null 2>&1

# --- a full revert, as uninstalling does ---------------------------------------
"$H" restore --captured >/dev/null 2>&1
chk "a full revert takes the block out of every Vesktop" \
  "$(grep -cF "$BEGIN" "$F/quickCss.css" "$HOME/dotfiles/quickCss.css" | cut -d: -f2 | paste -sd,)" "0,0"

# --- wiring --------------------------------------------------------------------
chk "the panel lists it under Additional Apps, opt-in like Thunderbird" \
  "$(grep -c '{ target: "vesktop", label: "Vesktop (Discord)"' "$REPO/Panel.qml"),$(grep -c 'key === "thunderbird" || key === "vesktop"' "$REPO/Panel.qml")" "1,1"
chk "setup asks about it, off unless answered yes, and records the answer" \
  "$(grep -c 'ask "Include Vesktop (Discord)"' "$REPO/bin/hyprchroma-setup"),$(grep -c 'hyprchroma --target=vesktop --set-enabled=' "$REPO/bin/hyprchroma-setup")" "1,2"
chk "its stylesheet is packaged" "$(grep -c 'share/vesktop-theme.css.template' "$REPO/Makefile")" "1"

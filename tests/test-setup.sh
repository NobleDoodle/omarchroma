#!/usr/bin/env bash
# The setup script is the only place a user is asked anything, so it is the
# only place that can get consent, explain what the optional frameworks are,
# and decide what to install. It runs in a terminal because every one of those
# needs somewhere to happen.
REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd -- "$REPO" || exit 1
chk(){ [[ $2 == "$3" ]] && echo "  PASS $1" || echo "  FAIL $1: got [$2] want [$3]"; }
S=bin/hyprchroma-setup
# The runs below answer questions by line, and Omarchy 4.6 adds one (Qt and
# KDE). They run a copy that answers for Omarchy before 4.6 whatever this
# machine has; the 4.6 runs further down use a copy that answers the other way.
# In bin/, beside the real script, so it finds lib/ and WHATSNEW.md.
as_omarchy(){ # <true|false> -> a runnable copy of setup in bin/
  local copy; copy=$(mktemp -p bin ".omarchy-$1-probe.XXXXXX")
  sed "/^omarchy_themes_qt() {\$/,/^}\$/c\\omarchy_themes_qt() { $1; }" $S > "$copy"
  chmod +x "$copy"; echo "$copy"
}
RUN=$(as_omarchy false)

chk "the setup script ships and is executable" "$([ -x $S ] && echo yes || echo no)" "yes"
chk "it parses" "$(bash -n $S 2>&1 && echo ok)" "ok"

# --- what this script itself needs is checked before anything else ---------
# jq is what the Dark Reader check reads its own answer with, and that check
# now runs before a single question about Pear or Dark Reader is even asked.
# A missing jq there does not fail loudly -- it reads as "not installed" no
# matter what is true, the same silent-wrong failure this project already hit
# once from calling the wrong binary path. So this has to run first, and
# unlike the optional frameworks, declining has to stop the script rather
# than continue into checks it cannot answer correctly.
base_probe=$(mktemp); trap 'rm -f "$base_probe"' EXIT
sed 's/for pkg in jq python/for pkg in definitely-not-jq definitely-not-python/' $S > "$base_probe"
chmod +x "$base_probe"
chk "the probe's substitution actually targets the real check" \
  "$(grep -c 'for pkg in jq python' $S)" "1"
base_out=$(timeout 5 "$base_probe" </dev/null 2>&1)
chk "a missing base requirement is caught before the intro banner ever prints" \
  "$(grep -c 'Omarchroma setup' <<<"$base_out")" "0"
chk "it names what is missing and how to get it" \
  "$(grep -c 'sudo pacman -S --needed definitely-not-jq definitely-not-python' <<<"$base_out")" "1"
# No stdin at all (</dev/null above): "Install them now" reads EOF, which
# bash treats as an empty answer -- the same as declining -- so this proves
# the decline path stops rather than falling through into the real questions.
chk "declining -- or having nothing to answer with -- stops the script" \
  "$(grep -c 'cannot continue without them' <<<"$base_out")" "1"
chk "and never reaches a single question about an optional app" \
  "$(grep -cE 'Include (Thunderbird|Pear Desktop|Dark Reader)' <<<"$base_out")" "0"
chk "declining exits non-zero rather than continuing" \
  "$(timeout 5 "$base_probe" </dev/null >/dev/null 2>&1; echo $?)" "1"
# Real jq and python are already required just to run this test suite, so the
# unmodified script never reaches this section at all on the machine running
# it -- confirmed against $S itself rather than a probe.
chk "the real script finds nothing missing on this machine" \
  "$(printf '\nn\nn\nn\nno\n' | timeout 30 ./$RUN 2>&1 | grep -c 'Before anything else')" "0"

# --- sudo's own credential cache is kept warm, not left to expire cold ----
# A live session on this exact hardware showed a cold prompt -- one that
# happens after the terminal has been quiet for a while -- landing on a
# documented amdgpu bug where the GPU fails to wake fast enough and sudo's
# own PAM conversation reports authentication as failed outright. Tested
# against a mocked sudo, since exercising a real one is out of scope here.
keepalive_out=$(sudo() { echo "sudo called: $*"; return 0; }
                keepalive_pid=""
                source <(awk '/^start_sudo_keepalive\(\) \{/{grab=1} grab{print; if (/^\}$/) {n++; if (n==2) exit}}' $S)
                run_sudo pacman -S --needed foo
                first_pid=$keepalive_pid
                kill -0 "$first_pid" 2>/dev/null && echo "background loop alive: yes"
                run_sudo -v
                [[ $keepalive_pid == "$first_pid" ]] && echo "still the same loop: yes"
                kill "$keepalive_pid" 2>/dev/null)
chk "the keep-alive loop actually starts" \
  "$(grep -c 'background loop alive: yes' <<<"$keepalive_out")" "1"
chk "a second sudo call does not start a second loop" \
  "$(grep -c 'still the same loop: yes' <<<"$keepalive_out")" "1"
chk "every pacman -S goes through it" \
  "$(grep -c '^ *run_sudo pacman -S --needed' $S)" "5"
chk "and the build warms the credential explicitly, in case neither did" \
  "$(grep -c '^run_sudo -v' $S)" "1"
chk "the keep-alive is torn down on exit alongside the build directory" \
  "$(grep -c 'kill .\$keepalive_pid. 2>/dev/null' $S)" "1"

# --- nothing is built without the consent we had before --------------------
out=$(printf '\nn\nn\nn\nno\n' | timeout 30 ./$RUN 2>&1)
chk "it asks for the exact acknowledgement" "$(grep -c 'Type "I understand" to continue' <<<"$out")" "1"
chk "a wrong answer cancels" "$(grep -c 'Setup cancelled; nothing was changed' <<<"$out")" "1"
# The consent text used to open straight into "built from source and
# installed with pacman" without ever saying what the thing being built
# actually does -- accurate, but only meaningful to someone who already knows.
chk "the consent explains what hyprchroma is, not only how it is installed" \
  "$(grep -c 'the background service that keeps' <<<"$out")" "1"
# The consent text names makepkg because it explains what will happen; what
# must not appear is makepkg's own output.
chk "and nothing was built" "$(grep -cE '==> Making package|Finished making' <<<"$out")" "0"
chk "makepkg only runs after the check" \
  "$(awk '/acknowledgement != "I understand"/{seen=1} /"\$here\/packaging" makepkg/{print (seen?"after":"before")}' $S)" "after"

# --- the build's own scratch space stays out of the watched plugin tree ---
# packaging/pkg and packaging/src, left where makepkg defaults to putting
# them, sit inside the same directory Omarchy's shell watches for plugin
# changes. package() writing dozens of files there fired that watcher dozens
# of times a second, mid-build, live on this project's own test machine.
chk "the build directory is under the user's own cache, not the checkout" \
  "$(grep -c 'work_dir=\$(mktemp -d -p "\$build_cache")' $S)" "1"
# Not /tmp: every other directory this project touches lives under \$HOME,
# and a directory shared by every user on the machine is a squatting target
# regardless of what mktemp's own randomized suffix does to the leaf name.
chk "and that cache directory is under \$HOME, never /tmp" \
  "$(grep -c 'build_cache=\"\${XDG_CACHE_HOME:-\$HOME/.cache}/hyprchroma-setup\"' $S)" "1"
chk "before makepkg ever runs, not after" \
  "$(awk '/^new_work_dir \|\|/{seen=1} /"\$here\/packaging" makepkg/{print (seen?"before":"after"); exit}' $S)" "before"
chk "makepkg is given it, in the sandbox and without one" \
  "$(grep -c -- '--setenv BUILDDIR "\$work/build" --setenv PKGDEST "\$work/out"' $S),$(grep -c 'BUILDDIR="\$work_dir/build" PKGDEST="\$work_dir/out"' $S)" "1,1"
chk "the temporary directory is removed no matter how the script exits" \
  "$(sed -n '/^finish()/,/^}/p' $S | grep -c 'rm -rf -- "\$dir"'),$(grep -c '^trap finish EXIT$' $S)" "1,1"
# BUILDDIR alone only moves the build's scratch space (src/ and pkg/); the
# finished package itself still defaults to \$startdir -- back inside the
# watched tree -- unless PKGDEST says otherwise. That finished file landing
# there, right as makepkg's own sudo pacman -U needs the password, reproduced
# the same reload-storm-timed PAM failure this was meant to fix.
chk "the finished package is kept out of the watched tree too" \
  "$(grep -c -- '--setenv PKGDEST "\$work/out"' $S),$(grep -c 'PKGDEST="\$work_dir/out"' $S)" "1,1"

# --- both optional frameworks are explained, not just named ---------------
chk "Pear is explained" "$(grep -c 'desktop app for YouTube Music' <<<"$out")" "1"
chk "Dark Reader is explained" "$(grep -c 'browser extension that darkens web pages' <<<"$out")" "1"
chk "it says it will not install the extension" \
  "$(grep -c 'does not install the extension' <<<"$out")" "1"
# The question itself is read's prompt, which is not part of the captured
# output. The wording lives in the script.
chk "Thunderbird, Pear Desktop and Dark Reader are each asked about" \
  "$(grep -cE 'ask "Include (Thunderbird|Pear Desktop \(YouTube Music\)|Dark Reader)"' $S)" "3"
chk "declining is the default" "$(grep -c '\[y/N\]' $S)" "1"

# --- dependencies are scanned, explained, and optional --------------------
probe=$(mktemp); trap 'rm -f "$probe"' EXIT
sed 's/adw-gtk-theme/definitely-not-a-package/g; s/python-plyvel/also-not-a-package/g' $RUN > "$probe"
chmod +x "$probe"
# n Thunderbird, n Pear, n Vesktop, y Dark Reader. The next n declines
# whatever follows (Flatpak, when it is installed here) so the Dark Reader
# dependency is the one this run is about.
want=$(printf '\nn\nn\nn\nn\ny\nn\nno\n' | timeout 30 "$probe" 2>&1)
chk "a missing dependency is named" "$(grep -c 'These are missing' <<<"$want")" "1"
chk "with what it is for" "$(grep -c 'GTK 3 apps follow the theme' <<<"$want")" "1"
chk "and the command to get it" "$(grep -c 'sudo pacman -S --needed' <<<"$want")" "1"
chk "declining leaves it uninstalled and says so" \
  "$(grep -c 'installs and runs without them' <<<"$want")" "1"

# Dark Reader's dependency is only relevant if Dark Reader was wanted.
skip=$(printf '\nn\nn\nn\nno\n' | timeout 30 "$probe" 2>&1)
# The overview before the first question names it either way; what matters is
# the list of what is missing and the command to get it.
chk "the Dark Reader dependency is not raised when it was declined" \
  "$(grep -cE 'also-not-a-package  |--needed .*also-not-a-package' <<<"$skip")" "0"
# Twice: once in the list of what is missing, once in the command to get it.
chk "it is raised when it was wanted" \
  "$(grep -cE 'also-not-a-package  |--needed .*also-not-a-package' <<<"$want")" "2"

# --- Dark Reader's own check reads its installed location, not a guess ----
# hyprchroma-dark-reader is installed to /usr/lib/hyprchroma, deliberately
# left off the trusted PATH above since it is a private helper -- a bare call
# here always failed silently and read as "not installed" regardless of the
# truth.
chk "Dark Reader's info is never read as a bare command" \
  "$(grep -c 'hyprchroma-dark-reader --info' $S)" "0"
chk "the check happens right where the question is answered, not after the build" \
  "$(awk '/"\$here\/lib\/hyprchroma-dark-reader" --info/{seen=1} /"\$here\/packaging" makepkg/{print (seen?"before":"after"); exit}' $S)" "before"
# Isolated HOME: darkReaderInstalled is judged from files under $HOME, so a
# fresh one deterministically reads as "not installed" regardless of which
# browser happens to be this machine's actual default.
dr_home=$(mktemp -d); trap 'rm -rf "$dr_home"' EXIT
dr_out=$(export HOME="$dr_home"
         printf '\nn\nn\nn\nn\ny\nno\n' | timeout 30 "./$RUN" 2>&1)
chk "the store links appear live, at the point Dark Reader is chosen" \
  "$(grep -c 'Chrome Web Store' <<<"$dr_out")" "1"
chk "before the build even starts" \
  "$(grep -cE '==> Making package|Finished making' <<<"$dr_out")" "0"
chk "where it is installed is read from the helper, by its own path" \
  "$(grep -c '"\$here/lib/hyprchroma-dark-reader" --info' $S)" "1"

# --- a full sync once the choices are applied --------------------------------
# Each choice syncs only its own framework but records the palette as synced,
# so the service's startup sync skipped GTK and Qt/KDE on a fresh install.
chk "setup runs one full, forced sync after the last choice is applied" \
  "$(grep -c '^if hyprchroma --target=all --force --quiet; then$' $S),$(awk '/hyprchroma --restart-mode=/{a=NR} /^if hyprchroma --target=all --force --quiet/{b=NR} /^systemctl --user restart hyprchromad.service/{c=NR} END{print (a < b && b < c) ? "in order" : "out of order"}' $S)" "1,in order"

# --- every framework at once ------------------------------------------------
# Reversal made absent, so whether this machine has it does not decide what is
# offered. The probe sits in the checkout so it finds lib/ and WHATSNEW.md.
all_home=$(mktemp -d)
all_probe=$(mktemp -p bin .all-probe.XXXXXX)
sed -e 's|pacman -Qq "$REVERSAL_AUR"|false|g' -e 's|-f /usr/share/icons/Reversal/index.theme|-f /nonexistent|' $RUN > "$all_probe"
chmod +x "$all_probe"
all_out=$(export HOME="$all_home"
          printf '\ny\nno\nno\nno\nno\nno\nno\n' | timeout 30 "./$all_probe" 2>&1)
rm -rf "$all_home" "$all_probe"
chk "yes to every framework asks none of them one by one" \
  "$(grep -cE 'Include (Thunderbird|Pear Desktop|Dark Reader|Flatpak apps|additional browsers|icons)' <<<"$all_out")" "0"
chk "...and says what it switched on" "$(grep -c '^Switching on:' <<<"$all_out")" "1"
chk "...then still offers what they need: Reversal, and the Dark Reader links" \
  "$(grep -c 'from the AUR as reversal-icon-theme-git' <<<"$all_out"),$(grep -c 'Chrome Web Store' <<<"$all_out")" "1,1"

# --- Pear Desktop is themed when present; setup never installs it ---------
# A real machine may already have pear-desktop, or a ~/.config/YouTube Music
# from before -- this one running the suite does, in fact, have both -- so
# both the command name and HOME are substituted, the same way the
# dependency probe above fakes a missing adw-gtk-theme.
pear_probe=$(mktemp)
sed 's/command -v pear-desktop/command -v definitely-not-pear/' $RUN > "$pear_probe"
chmod +x "$pear_probe"
pear_home=$(mktemp -d)
# n: decline Thunderbird. y: include Pear. n: decline Vesktop. n: decline
# Dark Reader, so its dependency never enters it. n: decline whatever is
# asked next. no: cancel before the build.
# Setup sets its own PATH, so the run is traced instead: bash -x records every
# command it executes, which is what the last checks read. (sudo -k, which
# setup runs on exit to forget any cached password, asks for nothing.)
pear_trace=$(mktemp); trap 'rm -rf "$pear_home"; rm -f "$pear_probe" "$pear_trace"' EXIT
pear_out=$(export HOME="$pear_home"
           printf '\nn\nn\ny\nn\nn\nn\nno\n' | timeout 30 bash -x "$pear_probe" 2>"$pear_trace")
chk "a missing, wanted Pear Desktop is named, and themed once it is installed" \
  "$(grep -c 'Pear Desktop is not installed here. The panel themes it once you install it.' <<<"$pear_out")" "1"
chk "...with the exact app and package it means: Pear Desktop, pear-desktop-bin" \
  "$(grep -c 'App:      Pear Desktop, https://github.com/pear-devs/pear-desktop' <<<"$pear_out"),$(grep -c 'Package:  pear-desktop-bin, from the AUR' <<<"$pear_out"),$(grep -c 'https://aur.archlinux.org/packages/pear-desktop-bin' <<<"$pear_out"),$(grep -c 'Setup does not install it; this is for reference only.' <<<"$pear_out")" "1,1,1,1"
chk "...as information only: no question about it, no download, no build" \
  "$(grep -ciE 'install Pear Desktop|about 110 MB|Packaging|Checking the package' <<<"$pear_out"),$(grep -c 'ask .*Pear' $S)" "0,1"
chk "...printed by notes alone: the block runs nothing but its checks and printf" \
  "$(awk '/command -v definitely-not-pear/{on=1} on && /head2 .What this installs/{exit} on' "$pear_trace" | sed -E 's/^\++ //' | awk '{print $1}' | sort -u | paste -sd' ' -)" "[[ command note printf"
chk "...and the run fetches, builds, installs and asks for sudo for nothing, Pear included" \
  "$(grep -E '^\++ (git|curl|wget|makepkg|sudo|run_sudo|authenticate_for|bwrap|in_sandbox|yay|paru|pacman -[SU])( |$)' "$pear_trace" | grep -cvx '+ sudo -k'),$(grep -c 'Setup cancelled; nothing was changed' <<<"$pear_out")" "0,1"
# Reuses $out from the top of this file, where Pear was declined outright:
# nothing about its install state should be checked or printed at all.
chk "Pear's own check is skipped entirely when it was not wanted" \
  "$(grep -c 'Pear Desktop is not installed here' <<<"$out")" "0"

# --- finishing tells the user what to restart, rather than doing it --------
# omarchy restart shell was tried here and pulled back: live on this
# project's own test machine, its relaunch step failed silently once,
# leaving no shell running at all until retried by hand. That is worse than
# the stale-code problem it exists to fix, so this only prints the command.
chk "no question is asked about restarting" \
  "$(grep -c 'ask_default_yes' $S)" "0"
chk "the restart instruction comes after the build, not before" \
  "$(awk '/"\$here\/packaging" makepkg/{seen=1} /Restart to finish/{print (seen?"after":"before")}' $S)" "after"
chk "the shell restart command is shown" \
  "$(grep -c 'omarchy restart shell$' $S)" "1"
# Not shown as code outside the printed block -- only as text inside it, and
# once more in the comment above explaining why.
without_heredoc=$(awk '/^cat <<.RESTARTINFO.$/{skip=1; next} /^RESTARTINFO$/{skip=0; next} !skip' $S)
chk "the restart command is never executed automatically" \
  "$(grep -cE '^[[:space:]]*omarchy restart shell[[:space:]]*$' <<<"$without_heredoc")" "0"

# --- the panel hands off to it -------------------------------------------
chk "the panel runs the setup script" "$(grep -c 'bin/hyprchroma-setup' Panel.qml)" "1"
chk "in a terminal the user can see (Install, Uninstall, Reversal, Yaru, a file manager)" \
  "$(grep -c 'launch", "floating", "terminal", "with", "presentation"' Panel.qml)" "5"
# The panel's comment mentions makepkg to explain why a terminal is needed;
# what it must not contain is a build command.
chk "the panel embeds no build command of its own" \
  "$(sed -e 's#^[[:space:]]*//.*##' Panel.qml | grep -c 'makepkg')" "0"

# --- removed frameworks leave the panel, and can come back ---------------
chk "the panel renders only what was not removed" \
  "$(grep -c 'model: root.visibleFrameworks' Panel.qml)" "1"
chk "removals are read from settings" "$(grep -c 'parsed.removed' Panel.qml)" "1"
chk "Settings lists the optional frameworks, and anything removed" "$(grep -c 'model: root.settingsFrameworks' Panel.qml),$(grep -c 'entry.optional === true || root.frameworkRemoved(entry.target)' Panel.qml)" "1,1"
chk "with a number key and a switch to remove each one or add it back" "$(grep -c 'text: String(shown.index + 1)' Panel.qml),$(grep -c 'root.toggleRemoved(root.settingsFrameworks\[back\].target)' Panel.qml),$(grep -c 'onToggled: root.toggleRemoved(shown.modelData.target)' Panel.qml)" "1,1,1"
chk "and both actions behind it, mirrored" "$(grep -c 'framework", "restore"' Panel.qml),$(grep -c 'framework", "remove"' Panel.qml)" "1,1"

# --- what's new ------------------------------------------------------------
# Read from the checkout's WHATSNEW.md so it cannot drift from what is being
# installed; a stale title would announce the wrong release.
chk "WHATSNEW.md is titled with this version" \
  "$(sed -n 's/^# What.s new in //p' WHATSNEW.md | head -1)" "$(cat VERSION)"
chk "the installer shows it before the first framework question" \
  "$(awk '/WHATSNEW.md/{seen=1} /ask "Include Thunderbird"/{print (seen?"before":"after"); exit}' $S)" "before"
chk "its title is shown as a heading" \
  "$(grep -c "What's new in $(cat VERSION)" <<<"$out")" "1"

# --- restarting apps after a theme change ----------------------------------
# Yes always means on; return keeps whatever is recorded. It once asked "Turn
# it off" when on, and a habitual yes switched it off on its own author.
restart_answer(){ # <recorded mode or ""> <typed answer> -> the mode applied
  local h; h=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/setup-restart-XXXXXX")
  mkdir -p "$h/hyprchroma"
  [[ -n $1 ]] && printf '{"restartMode":"%s"}\n' "$1" >"$h/hyprchroma/settings.json"
  ( XDG_STATE_HOME=$h
    head2(){ :; }; note(){ :; }
    eval "$(sed -n '/^ask() {/,/^}/p' $S)"
    eval "$(sed -n '/^# --- restarting apps/,/^# --- what those choices need/p' $S)" >/dev/null 2>&1 <<<"$2"
    echo "$want_restart" )
  rm -rf "$h"
}
chk "fresh install, return: off" "$(restart_answer '' '')" "off"
chk "fresh install, y: on" "$(restart_answer '' y)" "confirm"
chk "fresh install, Y: on" "$(restart_answer '' Y)" "confirm"
chk "already on, return: stays on" "$(restart_answer confirm '')" "confirm"
chk "already on, y: stays on" "$(restart_answer confirm y)" "confirm"
chk "already on, n: off" "$(restart_answer confirm n)" "off"
chk "a legacy force setting counts as on" "$(restart_answer force '')" "confirm"
chk "yes always means on: no question asks to turn it off" \
  "$(grep -v '^[[:space:]]*#' $S | grep -ci 'ask "turn it off')" "0"
chk "only the restart question can default to yes" \
  "$(grep -E 'ask "[^"]*" "' $S | grep -c .)" "1"
chk "the question names the risk" \
  "$(grep -c 'save your work first' $S)" "1"
chk "it leads with what yes does" \
  "$(grep -A1 "^cat <<'RESTART'" $S | tail -1 | cut -c1-4)" "Yes:"
chk "the choice is applied after the build" \
  "$(awk '/"\$here\/packaging" makepkg/{seen=1} /hyprchroma --restart-mode="\$want_restart"/{print (seen?"after":"before")}' $S)" "after"
chk "the closing hint points at Settings" \
  "$(grep -c 'press s for Settings, then its number' $S)" "1"

# --- the first screen fits Omarchy's floating terminal ------------------------
# 875x600 shows about 31 rows; the presentation wrapper's logo takes 13 of
# them (a blank line, the logo, two blank lines). Everything up to and
# including the proceed question must fit in what is left, with a row to
# spare, and nothing may wrap: 80 columns at most.
logo_rows=$(( $(wc -l < "${OMARCHY_PATH:-/usr/share/omarchy}/logo.txt" 2>/dev/null || echo 10) + 3 ))
fit_home=$(mktemp -d); trap 'rm -rf "$fit_home"' EXIT
first=$( ( unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
           export HOME=$fit_home
           printf 'n\n' | timeout 30 ./$RUN 2>&1 ) | sed 's/\x1b\[[0-9;]*m//g')
first_rows=$(sed '/^Nothing was changed\.$/,$d' <<<"$first" | wc -l)
chk "the first screen shows the intro, what is new, and the question, without scrolling" \
  "$(( logo_rows + first_rows + 1 <= 30 )),$(grep -c '^Omarchroma setup$' <<<"$first"),$(grep -c "^What's new in" <<<"$first")" "1,1,1"
chk "...and no line on it wraps" "$(awk 'length > 80' <<<"$first" | wc -l)" "0"
chk "the question is the proceed question, and no stops there" \
  "$(grep -c 'ask "Would you like to proceed with the install/update?" yes' $S),$(grep -c '^Nothing was changed\.$' <<<"$first"),$(grep -c '^Frameworks$' <<<"$first")" "1,1,0"
chk "WHATSNEW.md stays short: one line per item" \
  "$(sed '/^# /d; /^$/d' WHATSNEW.md | wc -l | awk '{print ($1 <= 10)}'),$(awk 'length > 80' WHATSNEW.md | wc -l)" "1,0"
# The next block starts on a cleared screen, and fits it too.
second=$( ( unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
            export HOME=$fit_home
            printf '\nn\nn\nn\nn\nn\nn\nn\nn\nno\n' | timeout 30 ./$RUN 2>&1 ) |
          awk 'BEGIN{RS="\033\\[H\033\\[2J"} NR==2' | sed 's/\x1b\[[0-9;]*m//g')
second_rows=$(awk '/^Additional Apps$/{exit} {print}' <<<"$second" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' | wc -l)
chk "the frameworks block starts at the top and fits, with its question" \
  "$(grep -c '^Frameworks$' <<<"$second"),$(( second_rows + 1 <= 30 && second_rows > 10 ))" "1,1"
chk "...one line per framework, none wrapping" \
  "$(awk '/^Additional Apps$/{exit} length > 80' <<<"$second" | wc -l)" "0"

# --- Omarchy 4.6: Qt and KDE is locked off, and not offered -------------------
# Omarchy themes Qt itself there (qtengine): the overview leaves it out, no
# question is asked about it, even with every framework switched on, and the
# answers line up as they do without it.
RUN46=$(as_omarchy true)
qt_home=$(mktemp -d)
mkdir -p "$qt_home/.local/state/hyprchroma"
printf '{"frameworks":{"qtKde":true}}\n' > "$qt_home/.local/state/hyprchroma/settings.json"
qt_out=$( ( unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
            export HOME=$qt_home
            printf '\ny\nno\nno\nno\nno\nno\nno\nno\n' | timeout 30 ./$RUN46 2>&1 ) | sed 's/\x1b\[[0-9;]*m//g')
chk "on 4.6, with Qt/KDE recorded on, it is neither listed, asked about, nor switched on" \
  "$(grep -cE '^ +Qt and KDE|Include Qt' <<<"$qt_out"),$(grep -c '^Switching on:' <<<"$qt_out")" "0,1"
chk "...and the run goes on to the restart question and the consent, as without it" \
  "$(grep -c 'Restart apps at theme change' <<<"$qt_out"),$(grep -c 'Setup cancelled; nothing was changed' <<<"$qt_out")" "1,1"
chk "before 4.6 it is listed as always on, and not asked about" \
  "$(grep -c 'Always on: Qt and KDE apps' <<<"$out"),$(grep -c 'Include Qt' $S)" "1,0"
chk "on 4.6, after the build, it is recorded off, which puts back KDE's files" \
  "$(grep -c '^  hyprchroma --target=qt-kde --set-enabled=false --quiet ||$' $S),$(grep -c 'set-enabled=true' <(grep 'qt-kde' $S)),$(awk '/"\$here\/packaging" makepkg/{seen=1} /hyprchroma --target=qt-kde --set-enabled=false/{print (seen?"after":"before")}' $S)" "1,0,after"
rm -rf "$qt_home"
rm -f "$RUN" "$RUN46"

# --- the file manager, chosen at install ---------------------------------------
# Folio is made present (Omarchy 4.6) and Nautilus absent, whatever this
# machine has, so the question and the install offer both show. Every
# framework at once, so the question follows the restart question directly.
fm_probe=$(as_omarchy false)
sed -i -e 's|\[\[ -x /usr/bin/folio \]\]|true|' -e 's|pacman -Qq nautilus &>/dev/null|false|' \
  -e 's|  pacman -Qq "\$fm" &>/dev/null && return 0|  [[ $fm == folio ]] \&\& return 0|' \
  -e 's|^  pacman -Qq "\$fm" &>/dev/null$|  [[ $fm == folio ]]|' "$fm_probe"
fm_home=$(mktemp -d)
# And Folio is what folders open in, as on 4.6, whatever this machine's own
# defaults say: the status setup asks for reads xdg-mime, which falls back to
# the system mimeapps.list (Nautilus before 4.6), and passes over an entry
# whose desktop file, or the program it runs, is not installed: a stand-in
# that runs /usr/bin/true.
mkdir -p "$fm_home/.config" "$fm_home/.local/share/applications"
printf '[Desktop Entry]\nType=Application\nName=Folio\nExec=/usr/bin/true %%U\nMimeType=inode/directory;\n' \
  > "$fm_home/.local/share/applications/folio.desktop"
printf '[Default Applications]\ninode/directory=folio.desktop\n' > "$fm_home/.config/mimeapps.list"
fm_run(){ ( unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
            export HOME=$fm_home
            printf "$1" | timeout 30 ./$fm_probe 2>&1 ) | sed 's/\x1b\[[0-9;]*m//g'; }
fm_out=$(fm_run '\ny\nn\n\nn\nno\nno\nno\nno\nno\n')
chk "setup asks which file manager, even with every framework switched on" \
  "$(grep -c '^File manager$' <<<"$fm_out"),$(grep -c '  1) Folio     ' <<<"$fm_out"),$(grep -c '  2) Nautilus  ' <<<"$fm_out")" "1,1,1"
chk "...saying Folio is new, Nautilus can stay and is themed, and Settings can change it later" \
  "$(grep -c "Folio is Omarchy's new file manager. You can keep Nautilus" <<<"$fm_out"),$(grep -c "Omarchroma keeps it in your theme's colors" <<<"$fm_out"),$(grep -c 'Omarchroma panel (Settings,' <<<"$fm_out")" "1,1,1"
chk "...what the choice controls" \
  "$(grep -c 'opens your folders, answers "Show in folder" in other' <<<"$fm_out")" "1"
chk "...and what is in use now, which return keeps" "$(grep -c '^In use now: Folio$' <<<"$fm_out")" "1"
chk "return, with Folio in use, offers no install" "$(grep -c '^Install Nautilus$' <<<"$fm_out")" "0"
fm_out=$(fm_run '\ny\nn\n2\nn\nno\nno\nno\nno\nno\n')
chk "Nautilus, not installed, is offered for install before the build, and declining keeps the file manager" \
  "$(grep -c '^Install Nautilus$' <<<"$fm_out"),$(grep -c 'Skipped; nothing was downloaded.' <<<"$fm_out"),$(grep -c 'The file manager stays Folio' <<<"$fm_out")" "1,1,1"
chk "...said as it is not installed, in the list" "$(grep -c 'Nautilus  GNOME Files; Omarchroma themes it (installed if you choose it)' <<<"$fm_out")" "1"
chk "the choice is applied after the build, and only when it changes something" \
  "$(awk '/"\$here\/packaging" makepkg/{seen=1} /hyprchroma file-manager use "\$want_fm"/{print (seen?"after":"before")}' $S),$(grep -c "jq -e --arg fm \"\$want_fm\" '.choice == \$fm and .inStep == true'" $S)" "after,1"
chk "before Omarchy 4.6, with no Folio, it is not asked" "$(grep -c '^if \[\[ -x /usr/bin/folio \]\]; then$' $S)" "1"
rm -rf "$fm_home"; rm -f "$fm_probe"

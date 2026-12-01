#!/usr/bin/env bash
# Icons: every Omarchy theme points at one icon theme, Omarchroma-Icons, inheriting the
# Reversal or Yaru color nearest its accent, with folders recolored from the
# theme. Everything runs against a throwaway HOME, a fake Reversal and fake
# Omarchy themes; no real icon theme, theme folder or session bus is touched.
REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
set -uo pipefail
chk(){ [[ $2 == "$3" ]] && echo "  PASS $1" || echo "  FAIL $1: got [$2] want [$3]"; }

# --- opt-in, like Flatpak and Thunderbird -----------------------------------
SETTINGS_FILE=$(mktemp)
eval "$(sed -n '/^target_key()/,/^}$/p' "$REPO/bin/hyprchroma")"
eval "$(sed -n '/^target_enabled()/,/^}$/p' "$REPO/bin/hyprchroma")"
r(){ target_enabled "$1" && echo enabled || echo disabled; }
printf '{}' > "$SETTINGS_FILE"
chk "icons is off with nothing recorded" "$(r icons)" "disabled"
printf '{"frameworks":{"icons":true}}' > "$SETTINGS_FILE"
chk "a recorded true turns icons on" "$(r icons)" "enabled"
rm -f "$SETTINGS_FILE"
chk "the panel lists Icons before Additional Apps, whose drop-down sits last" \
  "$(grep -o 'target: "icons"\|target: "apps"' "$REPO/Panel.qml" | tr '\n' ' ')" 'target: "icons" target: "apps" '
chk "the safe-io core is identical in the icons helper" "$(python3 - "$REPO" <<'PY'
import pathlib, sys
def core(n):
    s = (pathlib.Path(sys.argv[1]) / n).read_text()
    end = s.index("def prepare_lock") if "def prepare_lock" in s else s.rindex("\n", 0, s.index(" paths --")) + 1
    return s[s.index("# ------"):end].rstrip()
print("same" if core("lib/hyprchroma-state") == core("lib/hyprchroma-icons") else "drifted")
PY
)" "same"

python3 - "$REPO" <<'E'
import json, os, subprocess, sys, tempfile, types
from pathlib import Path

REPO = sys.argv[1]
root = Path(os.path.realpath(tempfile.mkdtemp()))
H = root / "home"
H.mkdir()
SHARE = root / "usr/share"
os.environ.update({
    "HOME": str(H), "XDG_RUNTIME_DIR": str(root / "run"), "XDG_DATA_DIRS": str(SHARE),
    "OMARCHY_PATH": str(root / "omarchy"), "HYPRCHROMA_ICONS_ISOLATED": "1",
})
for name in ("XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "DBUS_SESSION_BUS_ADDRESS"):
    os.environ.pop(name, None)
(root / "run").mkdir(mode=0o700)
helper = REPO + "/lib/hyprchroma-icons"
ic = types.ModuleType("ic")
ic.__dict__["__file__"] = helper
exec(compile(open(helper).read(), "ic", "exec"), ic.__dict__)

def chk(name, got, want):
    print(f"  {'PASS' if got == want else 'FAIL'} {name}" + ("" if got == want else f": got [{got}] want [{want}]"))

def cli(*args):
    return subprocess.run([sys.executable, helper, *args], capture_output=True, text=True)

# -- color choice -------------------------------------------------------------
chk("a blue accent takes Reversal's light blue", ic.base_family("#7aa2f7"), "Reversal-lightblue")
chk("a near-grey accent stays grey", ic.base_family("#808080"), "Reversal-grey")
chk("a dark near-grey accent is black", ic.base_family("#303030"), "Reversal-black")
chk("Yaru has no grey: near-grey is sage", ic.base_family("#808080", "yaru"), "Yaru-sage")
chk("gold dark is Reversal-dark, not Reversal--dark",
    ic.base_theme_name("#f5aa1e", "dark"), "Reversal-dark")
face, tab = ic.folder_colors("#7AA2F7")
chk("the folder face is the theme color exactly", face, "#7aa2f7")
chk("the tab is darker in the same hue", ic.oklch(tab)[0] < ic.oklch(face)[0], True)
chk("Yaru's roles keep the face exactly", ic.yaru_roles("#336699")["face"], "#336699")
chk("a slug that climbs out is not one", (ic.valid_slug("../x"), ic.valid_slug("tokyo-night")), ("", "tokyo-night"))

# -- a fake Reversal (the AUR package's shape: default and dark only) --------
GOLD = """<svg xmlns="http://www.w3.org/2000/svg"><path fill="#f5aa1e"/><path fill="#fafafa"/>
<path fill="#f08705"/><path fill="#ffc841"/></svg>"""
for name in ("Reversal", "Reversal-dark"):
    theme = SHARE / "icons" / name
    (theme / "places/scalable").mkdir(parents=True)
    (theme / "apps/scalable").mkdir(parents=True)
    (theme / "index.theme").write_text(f"[Icon Theme]\nName={name}\n")
    (theme / "places/scalable/folder.svg").write_text(GOLD)
    (theme / "places/scalable/network-server.svg").write_text('<svg fill="#123456"/>')
    (theme / "apps/scalable/firefox.svg").write_text("<svg/>")
chk("Reversal without its colors still counts as installed", ic.set_installed("reversal"), True)
chk("Yaru is not installed here", ic.set_installed("yaru"), False)

# -- fake Omarchy themes: a user theme with its own icons.theme, a stock one --
stock = root / "omarchy/themes"
for slug, accent, mode in (("tokyo-night", "#7aa2f7", "dark"), ("latte", "#1e66f5", "light")):
    (stock / slug).mkdir(parents=True)
    (stock / slug / "colors.toml").write_text(
        f'accent = "{accent}"\nbackground = "#1a1b26"\nlighter_background = "#24283b"\n'
        f'foreground = "#c0caf5"\nmode = "{mode}"\n')
    (stock / slug / "icons.theme").write_text("Yaru-blue\n")
user = H / ".config/omarchy/themes/mine"
user.mkdir(parents=True)
(user / "colors.toml").write_text('accent = "#a6e3a1"\nforeground = "#cdd6f4"\nbackground = "#1e1e2e"\n')
(user / "icons.theme").write_text("Papirus\n")
current = H / ".local/state/omarchy/current"
(current / "theme").mkdir(parents=True)
(current / "theme.name").write_text("tokyo-night\n")
(current / "theme/colors.toml").write_text((stock / "tokyo-night/colors.toml").read_text())
(current / "theme/icons.theme").write_text("Yaru-blue\n")
chk("a color not installed falls back to the set's own dark", ic.base_theme_for("tokyo-night"), "Reversal-dark")
chk("on a light theme, to the set itself", ic.base_theme_for("latte"), "Reversal")

# -- a planted link where the theme's index goes is replaced, not followed ---
bystander = root / "bystander"
bystander.write_text("UNTOUCHED")
(H / ".icons/Omarchroma-Icons").mkdir(parents=True)
(H / ".icons/Omarchroma-Icons/index.theme").symlink_to(bystander)

# -- an app of the user's own with an absolute icon ---------------------------
from PIL import Image
# Under ~/.local/opt, where an app of the user's own installs: Icons draws
# covers only from where app artwork lives.
art = H / ".local/opt/tool/tool.png"
art.parent.mkdir(parents=True)
Image.new("RGBA", (64, 64), (200, 40, 40, 255)).save(art)
apps = H / ".local/share/applications"
apps.mkdir(parents=True)
(apps / "my-tool.desktop").write_text(f"[Desktop Entry]\nName=Tool\nIcon={art}\nExec=true\n")
# An app Reversal draws itself, by its own icon name.
(apps / "firefox.desktop").write_text("[Desktop Entry]\nName=Firefox\nIcon=firefox\nExec=true\n")

run = cli("apply")
chk("apply succeeds", (run.returncode, run.stderr.strip()), (0, ""))
index = (H / ".icons/Omarchroma-Icons/index.theme")
chk("the theme inherits the base for the active theme", "Inherits=Reversal-dark,hicolor" in index.read_text(), True)
chk("the planted link was replaced by the theme's own file", (index.is_symlink(), bystander.read_text()), (False, "UNTOUCHED"))
chk("KDE finds it by name in ~/.local/share/icons",
    os.readlink(H / ".local/share/icons/Omarchroma-Icons"), "../../../.icons/Omarchroma-Icons")
places = H / ".local/share/hyprchroma/icons/places"
folder = (places / "folder.svg").read_text()
chk("folders take the accent by default", "#7aa2f7" in folder, True)
chk("...which is what a new install records", ic._DEFAULT_SETTINGS["folder_mode"], "accent")
chk("no gold is left in a recolored folder", any(h in folder for h in ("#f5aa1e", "#f08705", "#ffc841")), False)
chk("artwork that is not a folder is not taken", (places / "network-server.svg").exists(), False)
chk("the folder is linked into the theme",
    (H / ".icons/Omarchroma-Icons/places/scalable/folder.svg").resolve() == (places / "folder.svg").resolve(), True)
chk("the user's theme now points at Omarchroma-Icons", (user / "icons.theme").read_text(), "Omarchroma-Icons\n")
chk("a stock theme gets an overlay holding only that", sorted(p.name for p in (H / ".config/omarchy/themes/latte").iterdir()), ["icons.theme"])
chk("the staged current theme points at Omarchroma-Icons", (current / "theme/icons.theme").read_text(), "Omarchroma-Icons\n")
chk("the stock theme itself is untouched", (stock / "latte/icons.theme").read_text(), "Yaru-blue\n")
desktop = (apps / "my-tool.desktop").read_text()
chk("an absolute Icon= names its cover instead", "Icon=my-tool\n" in desktop, True)
theme_apps = H / ".icons/Omarchroma-Icons/apps"
generations = sorted(p.name for p in theme_apps.iterdir())
chk("app covers sit in one directory named after them", len(generations), 1)
chk("the cover is an SVG in the theme",
    (theme_apps / generations[0] / "my-tool.svg").resolve().read_text().startswith("<?xml"), True)
# Launchers that scan for files take the first of a name they find; Reversal's
# own icon is linked into the theme so it is found before hicolor's.
firefox = theme_apps / generations[0] / "firefox.svg"
chk("an app Reversal draws is linked to Reversal's icon",
    (firefox.is_symlink(), firefox.resolve() == (SHARE / "icons/Reversal/apps/scalable/firefox.svg").resolve()), (True, True))
chk("index.theme names that directory",
    f"Directories=apps/{generations[0]},places/scalable" in index.read_text(), True)
status = json.loads((H / ".local/state/hyprchroma/icons/status.json").read_text())
chk("status says what is applied", (status["base"], status["mode"], status["active"], status["applying"]),
    ("Reversal-dark", "accent", True, False))

again = cli("apply")
chk("a second apply changes nothing", again.stdout.strip().endswith("unchanged"), True)
chk("...and keeps the covers' directory", sorted(p.name for p in theme_apps.iterdir()), generations)

# The app launcher keeps every icon it has drawn by its path; a cover redrawn
# in place kept its old picture until the shell restarted. Changed covers get
# a new directory, so a new path, and the old one goes.
cli("covers", "off"); cli("apply")
after_off = sorted(p.name for p in theme_apps.iterdir())
chk("switching covers off moves the covers to a new directory", (len(after_off), after_off != generations), (1, True))
chk("...which index.theme follows", f"Directories=apps/{after_off[0]},places/scalable" in index.read_text(), True)
cli("covers", "on"); cli("apply")
chk("switching them back on returns to the same name", sorted(p.name for p in theme_apps.iterdir()), generations)

# -- a theme change skips the app pass when nothing about apps moved -------
#. The stamp is untrusted state: anything wrong with it
# may cost a full pass, never more.
import re
store = ic.cover_store()
stamp_file = H / ".local/state/hyprchroma/icons/apps-stamp.json"
def times():
    return {p.name: os.lstat(p).st_mtime_ns for p in store.iterdir()}
def counts(out):
    found = re.search(r"(\d+) app icons drawn, (\d+) aliased", out)
    return found.groups() if found else None
full = cli("apply")
chk("an explicit apply always runs the app pass", "apps unchanged" in full.stdout, False)
before = times()
quick = cli("apply", "--reuse-apps")
chk("a theme-change apply with nothing about apps changed skips it",
    (quick.returncode, "apps unchanged" in quick.stdout), (0, True))
chk("...leaving every cover as it was, and the same counts", (times(), counts(quick.stdout)), (before, counts(full.stdout)))
art2 = H / ".local/opt/tool/other.png"
Image.new("RGBA", (64, 64), (40, 200, 40, 255)).save(art2)
(apps / "other-tool.desktop").write_text(f"[Desktop Entry]\nName=Other\nIcon={art2}\nExec=true\n")
added = cli("apply", "--reuse-apps")
chk("a new desktop entry brings the app pass back, and its cover",
    ("apps unchanged" in added.stdout, (store / "other-tool.svg").is_file()), (False, True))
chk("...after which a theme change skips it again", "apps unchanged" in cli("apply", "--reuse-apps").stdout, True)
kde_theme = H / ".local/share/icons/Omarchroma"
kde_theme.mkdir(parents=True, exist_ok=True); (kde_theme / "index.theme").write_text("[Icon Theme]\nInherits=Reversal\n")
chk("the Qt/KDE generator rewriting its own icon theme is not an app change",
    "apps unchanged" in cli("apply", "--reuse-apps").stdout, True)
cli("covers", "off")
chk("a changed covers setting runs the full pass", "apps unchanged" in cli("apply", "--reuse-apps").stdout, False)
cli("covers", "on"); cli("apply")
good = stamp_file.read_text()
for label, content in (("garbage", "not json"), ("another stamp", '{"stamp": "0", "counts": {}}'),
                       ("counts that are not counts", json.dumps({**json.loads(good), "counts": {**json.loads(good)["counts"], "skipped": -5}})),
                       ("an extra key", good.replace('"counts": {', '"counts": {"x": 1, '))):
    stamp_file.write_text(content)
    chk(f"a stamp file with {label} costs a full pass", "apps unchanged" in cli("apply", "--reuse-apps").stdout, False)
stamp_file.unlink(); os.mkfifo(stamp_file)
try:
    fifo = subprocess.run([sys.executable, helper, "apply", "--reuse-apps"], capture_output=True, text=True, timeout=60)
    chk("a FIFO in the stamp's place is not waited on", (fifo.returncode, "apps unchanged" in fifo.stdout), (0, False))
except subprocess.TimeoutExpired:
    chk("a FIFO in the stamp's place is not waited on", "hung", "returned")
chk("...and is replaced by the stamp", stamp_file.is_fifo(), False)
(apps / "other-tool.desktop").unlink(); cli("apply")

run = cli("folders", "background")
chk("the sidebar highlight is one key away", ic.sidebar_highlight("tokyo-night") in (places / "folder.svg").read_text(), True)
run = cli("folders", "next")
status = json.loads((H / ".local/state/hyprchroma/icons/status.json").read_text())
chk("next folder color is the accent", (status["mode"], status["face"]), ("accent", "#7aa2f7"))
chk("the panel gets all four colors", sorted(status["modes"]), ["accent", "background", "border", "yaru"])
chk("and the folders follow", "#7aa2f7" in (places / "folder.svg").read_text(), True)
chk("a set that is not installed is refused", cli("set", "yaru").returncode, 3)
chk("the theme's Yaru color is the variant it names", (ic.mode_source("latte", "yaru"), ic.yaru_color("latte")),
    ("#2686e6", "#2686e6"))
chk("a theme naming no Yaru color takes its accent", ic.mode_source("mine", "yaru"), "#a6e3a1")
(stock / "latte/icons.theme").write_text("Yaru-sage-dark\n")
chk("-dark names the same color", ic.yaru_color("latte"), "#7c8c7f")
(stock / "latte/icons.theme").write_text("Yaru-blue\n")
chk("a folder mode that does not exist is refused", cli("folders", "gold").returncode != 0, True)

# A theme switch: the next apply follows the new theme.
(current / "theme.name").write_text("latte\n")
(current / "theme/colors.toml").write_text((stock / "latte/colors.toml").read_text())
cli("apply")
chk("a theme change moves Inherits", "Inherits=Reversal,hicolor" in index.read_text(), True)
chk("and the folders", "#1e66f5" in (places / "folder.svg").read_text(), True)

# -- switching off puts everything back ---------------------------------------
run = cli("revert")
chk("revert succeeds", run.returncode, 0)
chk("the user's own icons.theme is back", (user / "icons.theme").read_text(), "Papirus\n")
chk("the overlay it made is gone", (H / ".config/omarchy/themes/latte").exists(), False)
chk("the staged theme's icons.theme is back", (current / "theme/icons.theme").read_text(), "Yaru-blue\n")
chk("the desktop file names its own artwork again", f"Icon={art}\n" in (apps / "my-tool.desktop").read_text(), True)
chk("the theme and its link are gone",
    ((H / ".icons/Omarchroma-Icons").exists(), os.path.lexists(H / ".local/share/icons/Omarchroma-Icons")), (False, False))
chk("generated folders and covers are gone", (H / ".local/share/hyprchroma/icons").exists(), False)
chk("Reversal itself is left installed", (SHARE / "icons/Reversal/index.theme").is_file(), True)

# -- Adwaita: one variant for light and dark, its folders in the theme's color --
# Adwaita's folder artwork: the front, back, the gradient rim and its two
# light stops, and a place that shares a folder blue without being a folder.
ADW = SHARE / "icons/Adwaita"
(ADW / "scalable/places").mkdir(parents=True)
(ADW / "scalable/devices").mkdir(parents=True)
(ADW / "index.theme").write_text("[Icon Theme]\nName=Adwaita\n")
ADW_FOLDER = ('<svg xmlns="http://www.w3.org/2000/svg"><linearGradient id="a"><stop stop-color="#62a0ea"/>'
              '<stop stop-color="#afd4ff"/><stop stop-color="#c0d5ea"/></linearGradient>'
              '<path fill="#438de6"/><path fill="url(#a)"/><path fill="#a4caee"/></svg>')
(ADW / "scalable/places/folder.svg").write_text(ADW_FOLDER)
(ADW / "scalable/places/folder-music.svg").write_text(ADW_FOLDER.replace("</svg>", '<path fill="#438de6" d="M1"/></svg>'))
(ADW / "scalable/places/user-home.svg").write_text(ADW_FOLDER)
(ADW / "scalable/places/network-workgroup.svg").write_text('<svg><path fill="#62a0ea"/><path fill="#1a5fb4"/></svg>')
(ADW / "scalable/places/user-trash.svg").write_text('<svg><path fill="#deddda"/></svg>')
(ADW / "scalable/devices/computer.svg").write_text("<svg/>")
chk("Adwaita counts as installed once it is there", ic.set_installed("adwaita"), True)
chk("Adwaita has one theme for light and dark, whatever the accent",
    (ic.base_theme_for("tokyo-night", "adwaita"), ic.base_theme_for("latte", "adwaita")), ("Adwaita", "Adwaita"))
roles = ic.relative_roles("#7aa2f7", ic.ADWAITA_ROLES)
chk("Adwaita's front is the theme color exactly, its back darker in the same hue",
    (roles["face"], ic.oklch(roles["tab"])[0] < ic.oklch(roles["face"])[0],
     abs(ic.oklch(roles["tab"])[2] - ic.oklch(roles["face"])[2]) < 15), ("#7aa2f7", True, True))
chk("Adwaita's own blue round-trips to Adwaita's own artwork",
    ic.relative_roles("#a4caee", ic.ADWAITA_ROLES), ic.ADWAITA_ROLES)
vivid = ic.relative_roles("#ff6362", ic.ADWAITA_ROLES)
chk("a vivid face does not push Adwaita's back to a flat primary",
    (ic.oklch(vivid["tab"])[1] - ic.oklch("#ff6362")[1] < 0.03, vivid["tab"] not in ("#ff0000", "#fe0000")), (True, True))
chk("Yaru's steps are unchanged by that: none is more saturated than its face",
    all(ic.oklch(v)[1] <= ic.oklch(ic.ROLES["face"])[1] for v in ic.ROLES.values()), True)

(current / "theme.name").write_text("tokyo-night\n")
(current / "theme/colors.toml").write_text((stock / "tokyo-night/colors.toml").read_text())
chk("Adwaita can be chosen", cli("set", "adwaita").returncode, 0)
cli("folders", "accent")
run = cli("apply")
chk("an Adwaita apply succeeds", (run.returncode, run.stderr.strip()), (0, ""))
chk("...and inherits Adwaita", "Inherits=Adwaita,hicolor" in index.read_text(), True)
adw_folder = (places / "folder.svg").read_text()
chk("Adwaita's folders take the accent as their front",
    ('fill="#7aa2f7"' in adw_folder, any(h in adw_folder for h in ic.ADWAITA_ROLES.values())), (True, False))
chk("its user folders follow too, and keep their emblem's shape",
    ((places / "folder-music.svg").is_file(), (places / "user-home.svg").is_file(),
     'd="M1"' in (places / "folder-music.svg").read_text()), (True, True, True))
chk("a plain folder, asked for by its MIME type (inode-directory, as Dolphin does), is the recolored folder",
    (os.readlink(places / "inode-directory.svg"),
     (H / ".icons/Omarchroma-Icons/places/scalable/inode-directory.svg").resolve() == (places / "folder.svg").resolve()),
    ("folder.svg", True))
chk("a place that only shares a folder blue is left as Adwaita draws it",
    ((places / "network-workgroup.svg").exists(), (places / "user-trash.svg").exists()), (False, False))
status = json.loads((H / ".local/state/hyprchroma/icons/status.json").read_text())
chk("the status names Adwaita, installed, beside the other sets",
    (status["icon_set"], status["base"], status["sets"]["adwaita"]), ("adwaita", "Adwaita", {"label": "Adwaita", "installed": True}))
adw_apps = H / ".icons/Omarchroma-Icons/apps"
generation = next(adw_apps.iterdir())
firefox = generation / "firefox.svg"
chk("Adwaita has no app icons, so an app keeps its own, not Reversal's",
    firefox.is_symlink() and firefox.resolve() == (SHARE / "icons/Reversal/apps/scalable/firefox.svg").resolve(), False)
chk("...and no app is put on Reversal's plate", json.loads((H / ".local/state/hyprchroma/icons/last-apply.json").read_text())["plate"], 0)
for mode in ("background", "border"):
    cli("folders", mode)
    want = ic.sidebar_highlight("tokyo-night") if mode == "background" else ic.border_color("tokyo-night")
    chk(f"the {mode} folder color reaches Adwaita's front", f'fill="{want}"' in (places / "folder.svg").read_text(), True)
# Running GTK apps repaint only when the icon theme's name changes: the nudge
# goes through the theme's own second name, never the base set, whose stock
# folders (blue Adwaita) used to flash at every theme change.
calls = []
ic.gsettings_get, ic.gsettings_set = (lambda: calls[-1] if calls else "Omarchroma-Icons"), calls.append
ic.nudge_gtk()
chk("the GTK nudge goes through the theme's second name and back, never the base set",
    calls, ["Omarchroma-Icons-Alt", "Omarchroma-Icons"])
del ic.gsettings_get, ic.gsettings_set
chk("switching off puts everything back with Adwaita too", (cli("revert").returncode, (H / ".icons/Omarchroma-Icons").exists()), (0, False))
chk("...and leaves Adwaita installed", (ADW / "index.theme").is_file(), True)

# -- Qt: qtengine names the icon theme in its own config -----------------------
# Omarchy 4.6 sets it to Adwaita at every theme change, before its hooks; an
# apply points it back here. qtengine reloads icons only when that name
# changes, so a change Qt apps must see moves it to the theme's second name.
chk("without a qtengine config, none is made", (cli("apply").returncode, (H / ".config/qtengine").exists()), (0, False))
cli("revert")
dotfiles = H / "dotfiles/qtengine"
dotfiles.mkdir(parents=True)
(dotfiles / "config.json").write_text(json.dumps(
    {"theme": {"colorScheme": "~/x.colors", "iconTheme": "Adwaita", "style": "Fusion"}, "misc": {"singleClickActivate": False}}, indent=2) + "\n")
qconf = H / ".config/qtengine/config.json"
qconf.parent.mkdir(parents=True)
qconf.symlink_to(dotfiles / "config.json")
def qt_icon():
    return json.loads(qconf.read_text())["theme"].get("iconTheme")
cli("apply")
chk("an apply points qtengine at the theme", qt_icon(), "Omarchroma-Icons")
chk("...writing through a dotfile manager's link, and nothing else in the file",
    (qconf.is_symlink(), json.loads(qconf.read_text())["theme"]["style"], json.loads(qconf.read_text())["misc"]),
    (True, "Fusion", {"singleClickActivate": False}))
alt = H / ".local/share/icons/Omarchroma-Icons-Alt"
chk("the theme's second name is there for Qt, outside what the app menu scans",
    (os.readlink(alt), (H / ".icons/Omarchroma-Icons-Alt").exists()), ("../../../.icons/Omarchroma-Icons", False))
cli("apply")
chk("an apply that changed nothing leaves the name alone", qt_icon(), "Omarchroma-Icons")
cli("folders", "background")
chk("a folder color change moves Qt to the other name, so Qt apps reload", qt_icon(), "Omarchroma-Icons-Alt")
cli("folders", "accent")
chk("...and the next one back again", qt_icon(), "Omarchroma-Icons")
data = json.loads(qconf.read_text()); data["theme"]["iconTheme"] = "Adwaita"
(dotfiles / "config.json").write_text(json.dumps(data, indent=2))
cli("apply")
chk("Omarchy's reset at a theme change is pointed back by the apply after it", qt_icon(), "Omarchroma-Icons")
cli("revert")
chk("switching off puts back what qtengine named first", qt_icon(), "Adwaita")
chk("...takes the second name away", os.path.lexists(alt), False)
chk("...and leaves the link and the rest of the file as they were",
    (qconf.is_symlink(), json.loads(qconf.read_text())["theme"]["style"]), (True, "Fusion"))
(dotfiles / "config.json").write_text('{"theme": {"style": "Fusion"}}\n')
cli("apply")
chk("a config naming no icon theme is pointed here", qt_icon(), "Omarchroma-Icons")
cli("revert")
chk("...and gets none back", "iconTheme" in json.loads(qconf.read_text())["theme"], False)
for label, text in (("not JSON", "{oops"), ("a theme that is not an object", '{"theme": "Adwaita"}')):
    (dotfiles / "config.json").write_text(text)
    run = cli("apply")
    chk(f"a qtengine config that is {label} is left alone", (run.returncode, (dotfiles / "config.json").read_text()), (0, text))
cli("revert")
(dotfiles / "config.json").write_text('{"theme": {"iconTheme": "Omarchroma-Icons-Alt"}}\n')
backup = H / ".local/state/hyprchroma/icons/icons-theme-backup"
backup.mkdir(parents=True, exist_ok=True)
(backup / "manifest.json").write_text('{"qtengine": "../../etc/x\\nInherits=evil"}')
cli("revert")
chk("a planted record is not put back: Omarchy's Adwaita is", qt_icon(), "Adwaita")

# -- the theme's Yaru color, only for a theme that names one --------------------
# Omarchy 4.6's own themes ship no icons.theme, so they name no Yaru color: a
# saved choice of it shows, and is marked, as the accent there.
(stock / "jungle").mkdir(parents=True)
(stock / "jungle/colors.toml").write_text('accent = "#842e36"\nbackground = "#101914"\nforeground = "#d9e1d4"\nmode = "dark"\n')
(current / "theme.name").write_text("jungle\n")
(current / "theme/colors.toml").write_text((stock / "jungle/colors.toml").read_text())
(current / "theme/icons.theme").unlink(missing_ok=True)
cli("folders", "yaru"); cli("apply")
status = json.loads((H / ".local/state/hyprchroma/icons/status.json").read_text())
chk("on a theme naming no Yaru color, a saved Yaru color shows as the accent",
    (status["mode"], status["face"], status["modes"]["yaru"]["available"], status["modes"]["accent"]["available"]),
    ("accent", "#842e36", False, True))
chk("...while the choice itself is kept", json.loads((H / ".local/state/hyprchroma/icons/settings.json").read_text())["folder_mode"], "yaru")
cli("folders", "border")
seen = []
for _ in range(4):
    cli("folders", "next")
    seen.append(json.loads((H / ".local/state/hyprchroma/icons/status.json").read_text())["mode"])
chk("next goes round the colors this theme has, without the Yaru one", seen, ["background", "accent", "border", "background"])
cli("folders", "yaru")
(current / "theme.name").write_text("tokyo-night\n")
(current / "theme/colors.toml").write_text((stock / "tokyo-night/colors.toml").read_text())
cli("apply")
status = json.loads((H / ".local/state/hyprchroma/icons/status.json").read_text())
chk("a theme that names one takes the Yaru color again", (status["mode"], status["modes"]["yaru"]["available"], status["face"]),
    ("yaru", True, ic.relative_roles("#2686e6", ic.ADWAITA_ROLES)["face"]))
chk("the panel lists and keys only the colors the theme has",
    ("model: root.folderModesHere" in open(REPO + "/Panel.qml").read(),
     'if (key === "4") { if (root.folderModeHere("yaru")) root.setFolderMode("yaru"); return }' in open(REPO + "/Panel.qml").read()),
    (True, True))
cli("revert")

# -- KDE apps: kdeglobals names the icon theme they use --------------------------
# KDE apps call KIconTheme::initTheme(), which outside Plasma ignores qtengine
# and takes kdeglobals' [Icons] Theme, else Breeze. On Omarchy 4.6, where
# Qt/KDE no longer writes it, Icons does: that one key, nothing else.
text = "[General]\nfixed=Mono,10\n\n[Icons]\nTheme=breeze\nOther=1\n\n[KDE]\nSingleClick=false\n"
chk("a key is read from its own group only", (ic.ini_value(text, "Icons", "Theme"), ic.ini_value(text, "KDE", "Theme")), ("breeze", None))
chk("setting it changes that line and no other",
    ic.ini_set(text, "Icons", "Theme", "Omarchroma-Icons"), text.replace("Theme=breeze", "Theme=Omarchroma-Icons"))
chk("a group that is not there is added at the end", ic.ini_set("[General]\na=1\n", "Icons", "Theme", "X"), "[General]\na=1\n\n[Icons]\nTheme=X\n")
chk("a key that is not there goes at the end of its group",
    ic.ini_set("[Icons]\nOther=1\n\n[KDE]\nb=2\n", "Icons", "Theme", "X"), "[Icons]\nOther=1\nTheme=X\n\n[KDE]\nb=2\n")
chk("and taking it out leaves the rest", ic.ini_set(text, "Icons", "Theme", None), text.replace("Theme=breeze\n", ""))
ic.omarchy_themes_qt = lambda: False
chk("before Omarchy 4.6, Qt/KDE writes it and Icons leaves it alone",
    (ic.point_kde({}), (H / ".config/kdeglobals").exists()), (False, False))
del ic.omarchy_themes_qt
# Omarchy 4.6, as a dev checkout under OMARCHY_PATH, whatever this machine runs.
(root / "omarchy/bin").mkdir(parents=True, exist_ok=True)
(root / "omarchy/bin/omarchy-theme-set-qt").write_text("#!/bin/sh\n")
kdeglobals = H / ".config/kdeglobals"
kdeglobals.unlink(missing_ok=True)
cli("apply")
chk("on 4.6 an apply names the theme in a kdeglobals of its own, private to the user",
    (kdeglobals.read_text(), oct(kdeglobals.stat().st_mode & 0o777)), ("[Icons]\nTheme=Omarchroma-Icons\n", "0o600"))
cli("revert")
chk("...which switching off takes away again", kdeglobals.exists(), False)
kdeglobals.write_text(text)
cli("apply")
chk("a kdeglobals of the user's own keeps everything but that line",
    kdeglobals.read_text(), text.replace("Theme=breeze", "Theme=Omarchroma-Icons"))
cli("revert")
chk("...and gets its own theme back", kdeglobals.read_text(), text)

E

# --- end to end: switching the framework on and off through hyprchroma --------
# A home of its own, and no XDG directory inherited: run on its own, outside
# tests/run, this suite once wrote through XDG_STATE_HOME and XDG_CONFIG_HOME
# into the real ones while HOME pointed at a scratch folder.
HOME=$(mktemp -d); export HOME
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME DBUS_SESSION_BUS_ADDRESS
export XDG_RUNTIME_DIR=$HOME/run
mkdir -p -m 700 "$XDG_RUNTIME_DIR"
trap 'rm -rf "$HOME"' EXIT
source "$REPO/tests/lib-omarchy.sh"
seed_omarchy_theme
SHARE=$(mktemp -d)
mkdir -p "$SHARE/icons/Reversal/places/scalable" "$SHARE/icons/Reversal-dark"
printf '[Icon Theme]\nName=Reversal\n' > "$SHARE/icons/Reversal/index.theme"
printf '[Icon Theme]\nName=Reversal-dark\n' > "$SHARE/icons/Reversal-dark/index.theme"
printf '<svg><path fill="#f5aa1e"/><path fill="#ffc841"/></svg>' > "$SHARE/icons/Reversal/places/scalable/folder.svg"
export XDG_DATA_DIRS=$SHARE HYPRCHROMA_ICONS_ISOLATED=1
status_of(){ jq -r ".$1 // \"\"" "$HOME/.local/state/hyprchroma/status.json" 2>/dev/null; }
# Switching off a framework that never ran writes nothing -- the installer's
# "no" to Icons is exactly that.
"$REPO/bin/hyprchroma" --target=icons --set-enabled=false --quiet >/dev/null 2>&1
chk "switching off Icons that never ran writes no icon state" \
  "$([[ -e $HOME/.local/state/hyprchroma/icons || -e $HOME/.icons/Omarchroma-Icons ]] && echo written || echo none)" "none"
"$REPO/bin/hyprchroma" --target=icons --set-enabled=true --quiet >/dev/null 2>&1
chk "switching icons on applies it" "$(status_of icons)" "synchronized"
chk "and builds the icon theme" "$(grep -c '^Inherits=Reversal-dark' "$HOME/.icons/Omarchroma-Icons/index.theme" 2>/dev/null)" "1"
chk "the panel can ask for the icon status" \
  "$("$REPO/bin/hyprchroma" icons status 2>/dev/null | jq -r '.theme')" "Omarchroma-Icons"
"$REPO/bin/hyprchroma" icons folders border >/dev/null 2>&1
chk "the panel's folder choice applies at once while on" \
  "$(jq -r '.mode' "$HOME/.local/state/hyprchroma/icons/status.json")" "border"
"$REPO/bin/hyprchroma" --target=icons --set-enabled=false --quiet >/dev/null 2>&1
chk "switching icons off reverts it" "$([[ -e $HOME/.icons/Omarchroma-Icons ]] && echo present || echo gone)" "gone"
"$REPO/bin/hyprchroma" icons folders accent >/dev/null 2>&1
chk "while off, a folder choice is only saved" \
  "$(jq -r '.folder_mode' "$HOME/.local/state/hyprchroma/icons/settings.json")-$([[ -e $HOME/.icons/Omarchroma-Icons ]] && echo built || echo none)" "accent-none"
rm -rf "$SHARE"

# --- setup offers Reversal whenever Icons is included -------------------------
U=$REPO/bin/hyprchroma-setup
chk "setup offers Reversal whichever set is picked, unless its AUR package is there" \
  "$(grep -A1 '^if \[\[ $want_icons == yes \]\]; then$' "$U" | grep -c '^  offer_reversal$'),$(sed -n '/^offer_reversal()/,/^}$/p' "$U" | grep -c 'if pacman -Qq "$REVERSAL_AUR"')" "1,1"
chk "...ahead of the dependency check, which then sees the set really used" \
  "$(awk '/^  offer_reversal$/{a=NR} /^head2 "Dependencies"/{b=NR} END{print (a && b && a < b) ? "first" : "after"}' "$U")" "first"
chk "without Reversal, Icons uses Yaru where it is installed, else Adwaita" \
  "$(grep -A3 '^  offer_reversal$' "$U" | grep -c 'icon_set=$(fallback_set)'),$(sed -n '/^fallback_set()/p' "$U" | grep -c 'if yaru_installed; then echo yaru; else echo adwaita; fi')" "1,1"
chk "the why comes before the question" \
  "$(sed -n '/^offer_reversal()/,/^}$/p' "$U" | awk '/Why this is asked/{w=NR} /ask "Download and install Reversal/{q=NR} END{print (w && q && w < q) ? "first" : "after"}')" "first"
chk "the panel can run the offer on its own" \
  "$(grep -c '^if \[\[ ${1:-} == --reversal \]\]; then$' "$U"),$(grep -c '"presentation", root.setupScript, "--reversal" ]' "$REPO/Panel.qml")" "1,1"
chk "r, with Reversal not installed, offers the install" \
  "$(sed -n '/function setIconSet(name)/,/^  }/p' "$REPO/Panel.qml" | grep -c 'root.installReversal()')" "1"
chk "y, with Yaru not installed (Omarchy 4.6 removes it), offers its install the same way" \
  "$(sed -n '/function setIconSet(name)/,/^  }/p' "$REPO/Panel.qml" | grep -c 'root.installYaru()'),$(grep -c '"presentation", root.setupScript, "--yaru" ]' "$REPO/Panel.qml"),$(grep -c '^if \[\[ ${1:-} == --yaru \]\]; then$' "$U")" "1,1,1"
chk "d chooses Adwaita, which the set selector and the Icons row both name" \
  "$(grep -c 'if (key === "d") { root.setIconSet("adwaita"); return }' "$REPO/Panel.qml"),$(grep -c '{ value: "adwaita", label: "Adwaita"' "$REPO/Panel.qml"),$(grep -c 'iconSetLabels: ({ reversal: "Reversal", yaru: "Yaru", adwaita: "Adwaita" })' "$REPO/Panel.qml")" "1,1,1"
chk "--yaru installs only Yaru and what it needs, from the official repositories" \
  "$(sed -n '/^if \[\[ ${1:-} == --yaru \]\]; then$/,/^fi$/p' "$U" | grep -c 'for pkg in yaru-icon-theme python-numpy python-pillow; do'),$(sed -n '/^if \[\[ ${1:-} == --yaru \]\]; then$/,/^fi$/p' "$U" | grep -cE 'makepkg|in_sandbox|git ')" "1,0"

# A run, all at once, declining Reversal: the why, then Yaru where it is
# installed and Adwaita where it is not (Omarchy 4.6 removed Yaru). Reversal,
# its package and Yaru are made absent or present, so this machine's own icons
# do not decide it; Omarchy is taken to be from before 4.6, so Qt and KDE asks
# nothing.
probe=$(mktemp -d)
mkdir -p "$probe/bin" && cp -r "$REPO/lib" "$REPO/WHATSNEW.md" "$probe/"
for has_yaru in true false; do
  sed -e 's|pacman -Qq "$REVERSAL_AUR"|false|g' -e 's|-f /usr/share/icons/Reversal/index.theme|-f /nonexistent|' \
      -e "/^yaru_installed() {\$/,/^}\$/c\\yaru_installed() { $has_yaru; }" \
      -e "/^omarchy_themes_qt() {\$/,/^}\$/c\\omarchy_themes_qt() { false; }" \
    "$U" > "$probe/bin/hyprchroma-setup"; chmod +x "$probe/bin/hyprchroma-setup"
  out=$( ( unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME DBUS_SESSION_BUS_ADDRESS
           export HOME=$probe/home; mkdir -p "$HOME"
           printf '\ny\nn\nn\nn\nn\nn\nn\nn\nn\n' | timeout 30 "$probe/bin/hyprchroma-setup" 2>&1 ) | sed 's/\x1b\[[0-9;]*m//g')
  set=Adwaita; [[ $has_yaru == true ]] && set=Yaru
  chk "it says why Reversal is offered, as the default pack ($set)" \
    "$(grep -c 'Reversal is the icon pack Omarchroma offers by default' <<<"$out")" "1"
  chk "and what skipping it means: $set" \
    "$(grep -c "If you do not install it, Icons uses $set, with its folders colored to" <<<"$out")" "1"
  chk "declining it switches Icons to $set" \
    "$(grep -c "Icons uses $set, with folders in your theme's colors" <<<"$out")" "1"
  chk "declining downloads nothing ($set)" \
    "$(sed -n "/^Reversal icons\$/,/Icons uses $set, with folders/p" <<<"$out" | grep -c 'Skipped; nothing was downloaded.')" "1"
done
out=$( ( unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME DBUS_SESSION_BUS_ADDRESS
         export HOME=$probe/home
         printf 'n\n\n' | timeout 30 "$probe/bin/hyprchroma-setup" --reversal 2>&1 ) | sed 's/\x1b\[[0-9;]*m//g')
chk "--reversal asks about Reversal and nothing else" \
  "$(grep -c '^Reversal icons$' <<<"$out"),$(grep -cE '^Frameworks$|Omarchroma setup|I understand' <<<"$out"),$(grep -c 'Skipped; nothing was downloaded.' <<<"$out")" "1,0,1"
rm -rf "$probe"
chk "setup asks first whether to enable every framework" \
  "$(awk '/ask "Enable every framework"/{a=NR} /ask "Include Thunderbird"/{b=NR} END{print (a && b && a < b) ? "first" : "not first"}' "$U")" "first"
chk "...and every framework question answers yes on its own when it does" \
  "$(grep -cE '\[\[ \$all_frameworks == yes \]\] \|\| ask "Include ' "$U")" "7"
chk "...while dependencies are checked the same way either way" \
  "$(grep -c 'all_frameworks' <(sed -n '/^head2 "Dependencies"/,/^head2 "What this installs"/p' "$U"))" "0"


# --- the sync asks for the quick pass only on a theme change ------------------
chk "a theme-change sync lets Icons reuse the app pass" \
  "$(grep -c 'icons_output=$(timeout -k 5 "$ICONS_SECONDS" "$HYPRCHROMA_LIB/hyprchroma-icons" apply --reuse-apps 2>&1)' "$REPO/bin/hyprchroma")" "1"
chk "...while the apply for a changed set of apps, and the panel's, always scan" \
  "$(grep -E 'hyprchroma-icons" (apply|"\$1")' "$REPO/bin/hyprchroma" | grep -vc -- '--reuse-apps')" "2"
# GTK first, where a change is seen; Icons before
# Qt/KDE, which reads the icons.theme Icons points at its own theme.
chk "a sync writes GTK, then Icons, then Qt/KDE" \
  "$(awk '/^if \[\[ \( \$target == "all" \|\| \$target == "gtk" \)/{g=NR} /^if \[\[ \( \$target == "all" \|\| \$target == "icons" \)/{i=NR} /^if \[\[ \( \$target == "all" \|\| \$target == "qt-kde" \) \]\] && target_enabled qt-kde; then$/{q=NR} END{print (g < i && i < q) ? "in order" : "out of order"}' "$REPO/bin/hyprchroma")" "in order"


# --- the hook puts the icon theme back at once ----------------------------------
# Omarchy 4.6 sets GTK's to Adwaita just before the hook; waiting for the sync
# showed stock folders for a moment at every theme change.
H=$REPO/share/hooks/hyprchroma
chk "the hook names Omarchroma-Icons again before it hands the sync off" \
  "$(awk '/^restore_icon_theme$/{r=NR} /^hand_off$/{h=NR} END{print (r && h && r < h) ? "first" : "after"}' "$H")" "first"
chk "...only with Icons on and its theme built, and only when it is not already named" \
  "$(sed -n '/^restore_icon_theme() {/,/^}/p' "$H" | grep -cE "frameworks.icons // false|Omarchroma-Icons/index.theme|== \"'Omarchroma-Icons'\" \]\] && return 0")" "3"

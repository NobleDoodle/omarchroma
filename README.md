# Omarchroma

![Omarchroma showcase banner](preview.png)

**Change your Omarchy theme once and let your desktop follow.**

Omarchroma applies your active palette to GTK 3/4, libadwaita, GNOME settings,
Qt/KDE Frameworks, Dark Reader, Flatpak apps, Thunderbird, Pear Desktop
(YouTube Music), and the browsers Omarchy does not theme itself: Firefox,
Floorp, Zen, LibreWolf, Waterfox and Vivaldi. If you like, it themes your icons
too: Reversal, Yaru or Adwaita in the color nearest your theme's accent, with
folders that take their color from the theme and change with it.

It runs as a standalone user service (`hyprchroma`) with an optional Omarchy
bar widget for convenience.

Theme changes and panel actions do not send routine desktop notifications.
Synchronization errors show at most one notification per desktop session,
shared across the service, hooks and panel actions. Further errors remain in
the logs. The bar icon still takes the theme's alert color, with a count,
while applications are on the previous theme, or the service is waiting to be
installed or updated (press `i` in the panel).
Settings (`s`, then `b`) hides that display. The panel list stays either way.
`--notify` remains accepted for compatibility, but no longer enables routine
popups.

## Install

**With the bar widget:**

```bash
omarchy plugin add https://github.com/NobleDoodle/omarchroma --enable
```

Open the panel and press **i**. A setup terminal shows what is new in this
version and asks whether to proceed, then describes each framework, and asks whether to enable every optional
framework at once or choose them one by one, then whether to restart apps at
theme change, and verifies the dependencies your choices need. Every download
or install says what it fetches and why before it asks, and sudo asks for your
password before anything comes from the AUR. Type `I understand` to build.

Setup uses no AUR helper. It fetches an AUR recipe itself, builds the
package as you in a [bubblewrap](https://github.com/containers/bubblewrap)
sandbox that cannot use sudo (no network once the download is done, no
access to your home folder), checks the result, and only then hands it to
`pacman -U`, which shows it and asks. hyprchroma itself is built the same
way, from the checkout. Reversal is built from the AUR recipe commit and
the upstream source commit reviewed for this release, never the newest, and
is refused unless the package holds only its two icon folders and no
install script. Pear Desktop is themed once you install it; setup does not
install it, since its recipe and release change with every version. When it
is missing, setup names the app and its package, `pear-desktop-bin`, for
reference.

**Standalone (service only):**

```bash
git clone --depth 1 https://github.com/NobleDoodle/omarchroma
cd omarchroma/packaging && makepkg -si
systemctl --user enable --now hyprchromad.service
```

Updating this way, re-run the same three commands. `enable --now` only starts
the service if it was not already running, so on an update it keeps executing
whatever it had already loaded — add `systemctl --user restart hyprchromad.service`
afterward to pick up the new build. The bar widget's setup terminal offers
this restart, and the Omarchy shell's own, automatically.

## Showcase

![Tokyo Night theme synchronized across browser, Files, terminal, and KDE Connect](screenshots/tokyo-night.png)

| Theme | What it shows |
|---|---|
| ![Custom theme synchronized across desktop apps](screenshots/custom-theme.png) | GTK/libadwaita, Qt/KDE surfaces, Dark Reader, and Pear Desktop following a custom palette. |
| ![Nord theme synchronized across desktop apps](screenshots/nord.png) | The same app set following a Nord palette after a theme change. |

## Use

```bash
hyprchroma                        # sync only what changed
hyprchroma --force                # rewrite everything
hyprchroma --target=gtk --force   # gtk | qt-kde | dark-reader | pear | flatpak | browsers | thunderbird | icons
hyprchroma framework remove apps  # hide Additional Apps and revert both
hyprchroma framework restore apps # put the row back, as each switch was
hyprchroma icons folders next     # folder color: background | accent | border | yaru | next
hyprchroma icons set adwaita      # icon set: reversal | yaru | adwaita
hyprchroma icons covers off       # covers for app icons Reversal lacks: on | off
hyprchroma palette --capture      # pin the current palette to a file
hyprchroma restore --stock        # revert everything to stock defaults
hyprchroma restart-stale          # close and relaunch every stale application
hyprchroma --restart-mode=confirm # confirm | off -- see below
```

With the bar widget:

| Input | Action |
|---|---|
| Left click palette icon | Open/close the panel |
| Right click palette icon | Next folder color, while Icons is on |
| `1` – `5` | Toggle a framework |
| `6` | Open Icons |
| `7` | Open or close the Additional Apps drop-down |
| `8`, `9` (while it is open) | Thunderbird, then Pear Desktop (YouTube Music) |
| `i` (in Icons) | Switch Icons on or off |
| `1` – `4` (in Icons) | Folder color: sidebar highlight, accent, window border, the theme's Yaru color |
| `r`, `y`, `d` (in Icons) | Icon set: Reversal, Yaru, Adwaita. With Reversal or Yaru not installed, `r` or `y` offers to install it |
| `c` (in Icons) | Covers for app icons Reversal lacks |
| `a` (in Icons) | Apply again |
| `r` | Refresh every enabled framework |
| `/` | Show apps still using the old theme |
| `Ctrl+Enter` (in that list) | Restart All: lists what will close, then Ctrl+Enter again to go ahead |
| `Ctrl+Enter` (in that review) | Close and relaunch them |
| `d` (in that list or review) | Dismiss: leave them as they are until the next theme change |
| `s` | Settings |
| `?` | About: plugin and service versions, license, and links |
| `i` (in About) | Open a new issue: a bug report, a feature request, or a question |
| `g` (in About) | Open the source on GitHub |
| `b` (in About) | Buy me a coffee |
| `c` (in Settings) | Restart apps at theme change: on (always asks first, Ctrl+Enter to go ahead) / off |
| `b` (in Settings) | Show the bar icon's alert color and count. On unless you turn it off |
| `u` (in Settings) | Uninstall: opens a terminal that asks before each step |
| `1` – `5` (in Settings) | Show an optional framework in the panel, or remove it |
| `i` | Install, update, or start hyprchroma when prompted |
| `Esc` | Go back or close the panel |

* While applications are still showing the previous theme, the icon takes your
  theme's alert color with a small count of how many windows to close; `/`
  lists the applications, with how many windows each has open. Settings can
  hide the icon's color and count. The list in the panel stays.
* When the installed service is older than the plugin, the icon alerts the
  same way, counting the update as one, and the panel's Update button is lit
  in that color until it is run. Hiding the bar display leaves that button.
* Turning a framework off reverts it to its original state.
* Removing one hides it from the panel entirely and reverts it. Settings (`s`)
  lists the optional frameworks, and anything removed, each with a switch and a
  number key that removes it or adds it back.
* KDE apps get your Omarchy theme's icon set too, with KDE's own Breeze filling
  in the many icons it lacks: Omarchroma writes a hidden `Omarchroma` icon theme
  that looks in your theme's set first (its dark variant on a dark theme) and
  then in `breeze-dark` (or `breeze` on a light theme). Without it, the icons a set
  like Yaru lacks fell back to light-background Breeze: dark on a dark window.
  The GTK icon setting is left exactly as Omarchy sets it, unless Icons is on.
* **Icons** is off until you switch it on (`6`, then `i`). Every Omarchy theme
  then points at one icon theme, `Omarchroma-Icons`, that inherits the Reversal or Yaru
  color nearest the theme's accent (its dark variant on a dark theme), or Adwaita,
  which has one variant for light and dark. Folders
  take the theme's sidebar highlight, accent or window border, or the color of
  the Yaru variant the theme itself names (Yaru-blue, Yaru-sage), as you choose
  (the accent to start with), and change with every theme switch. Open GTK apps repaint their icons at once,
  and running KDE apps are told to reload theirs. App icons Reversal lacks can be put on its rounded plate (covers);
  a newly installed app gets its cover at the next window event. With Yaru or
  Adwaita every app keeps its own icon. Yaru ships its folders as images, so
  Omarchroma traces them to vectors once and recolors those; Adwaita's are
  vectors already. Omarchy 4.6 no longer ships Yaru: choosing it (`y`) offers
  to install `yaru-icon-theme` from the official repositories. Switching Icons
  off puts every theme's own `icons.theme` back.
* On Omarchy 4.6, Icons also points Qt apps at the theme, through qtengine's
  `~/.config/qtengine/config.json` (written through a dotfile manager's link,
  and only its `iconTheme`). Omarchy resets that to Adwaita at every theme
  change, before its hooks run; Icons points it back right after. qtengine
  reloads icons only when that name changes, so when the theme's folders or
  base change, Icons swaps it between `Omarchroma-Icons` and its second name,
  `Omarchroma-Icons-Alt`, and running Qt apps repaint without a restart.
  Switching Icons off puts back the name qtengine had.
* KDE apps (Dolphin, Kate, Okular) ignore qtengine's icon theme outside Plasma:
  they take `[Icons] Theme` from `~/.config/kdeglobals`, else Breeze, once at
  start. On Omarchy 4.6 Icons sets that one key to `Omarchroma-Icons` (before
  4.6 the Qt/KDE sync did), and puts back what was there when switched off. A
  KDE app opened before it was set shows Breeze until it is restarted.
* A KDE app such as Dolphin keeps the previous theme's folder colors until it
  is reopened: it redraws its view's icons only when Qt's palette changes,
  which Omarchy does early in a theme change, before Icons has recolored them.
  After a theme change it is listed with the apps to restart, like any app
  still showing the old theme (the panel's restart list, `hyprchroma
  stale-apps`). Files (Nautilus) and other GTK apps repaint on their own.
* GTK is always included. Qt/KDE is too before Omarchy 4.6; from 4.6, where
  Omarchy colors Qt apps itself through qtengine, it is locked off and hidden:
  setup does not offer it, the panel shows no row for it, and
  `hyprchroma --target=qt-kde --set-enabled=true` is refused. An install that
  had it on before the upgrade gets KDE's files put back once, at the next
  sync. Icons still reaches Qt apps. Dark Reader, Flatpak apps, Additional
  browsers, Icons and Additional Apps are optional. Additional Apps holds Thunderbird
  (off until you switch it on), Pear Desktop (YouTube Music) and Vesktop (Discord,
  off until you switch it on). Install the
  Dark Reader browser extension manually for it to theme on the next sync.
* Vesktop (Discord) is themed through its QuickCSS, which it applies at once:
  Omarchroma keeps one block at the top of `~/.config/vesktop/settings/quickCss.css`
  (and the Flatpak's), between two marker lines, on Discord's own color
  variables. Your own QuickCSS stays as it is and, coming after the block, wins.
  Switching it off takes out exactly that block. QuickCSS has to be on in
  Vesktop's settings, as it is unless you turned it off.
* **File manager** (Settings, `f`): Folio, Omarchy's own, or Nautilus. Choosing
  one points everything that opens a file manager at it: folders (the
  `inode/directory` default), Show in folder (a `FileManager1` override in
  `~/.local/share/dbus-1/services`), open and save dialogs (Folio's own portal,
  or GTK's for Nautilus, in `hyprland-portals.conf`), and `SUPER+SHIFT+F` /
  `SUPER+ALT+SHIFT+F` (a marked block in `hypr/bindings.lua`). It keeps
  `filemanager-switch`'s choice file and block, so either can be used.
  Choosing one that is not installed opens its install in a terminal; Folio and
  Nautilus ship the same service file, so pacman is allowed to take over that
  one file. Uninstalling Omarchroma puts the keys back to Omarchy's own and
  leaves the rest of the choice in place. From a terminal:
  `hyprchroma file-manager status|use folio|nautilus`.
* Dark Reader is themed in every browser profile it is installed in, not only
  your default browser: Chromium, Chrome, Brave, Brave Origin, Vivaldi, Helium,
  Firefox, Floorp, Zen, LibreWolf and Waterfox. A browser that is open is themed
  when it closes, since its settings live in the browser's own database.
* Flatpak apps is off until you switch it on: it changes a permission for every
  Flatpak app you have (see below). Each app picks it up on its next launch.
* Additional browsers is off until you switch it on: it writes into your browser
  profiles (see below). Each browser picks it up on its next start. Chromium,
  Chrome, Brave and Helium are not included; Omarchy colors those itself.
  Thunderbird is not one of them. It is under Additional Apps, and it is off
  until you switch it on for the same reason: it writes into mail profiles.
* The applications-to-close list has a Restart All button, and a restart
  setting below it. Nothing ever restarts on its own: every restart goes
  through a confirmation that lists each window it will close, warns you to
  save your work first, and spells out what can go wrong. It only goes ahead
  on **Ctrl+Enter** (or its Restart button); Esc leaves everything as it is.
  **Dismiss** (`d`), in the list and in the confirmation, leaves the apps on
  the old theme and stops counting them, on the bar icon and in the panel,
  until the next theme change lists whatever that leaves behind. Nothing
  closes.
  **Confirm** opens that confirmation by itself after a theme switch that
  leaves apps on the old theme; **Off**, the default, waits for Restart All.
  A global hotkey can open it from anywhere too (bind one to
  `restartStaleApps` in your own bindings.lua, the way the toggles above are
  bound).

  **The risks, plainly:** a restart closes applications, and unsaved changes
  can be lost. An app asked to close may offer to save first, but that is up
  to the app and cannot be guaranteed -- and an app with several windows is
  quit as a whole, without being asked. A reopened app may not bring back
  everything it had open.

  A restart works on every listed application at once, in four steps:

  1. **Close.** An application in the middle of a download or a file copy
     -- writing to a file in your own folders or on a mounted drive -- is
     left alone and reported still open. An application with one window has
     it asked to close, the way its own close button would; one that answers
     with a new window -- a "save changes?" dialog -- is left alone too, and
     one that opens nothing new within 1.5 seconds is told to quit. An
     application with several windows is told to quit as a whole instead, so
     it keeps all of them in its own session (a browser closed one window at
     a time remembers only the last) -- which also means one with unsaved
     work in several windows gets no prompt of its own.
  2. **Settle.** It waits until every process of each application is gone,
     not just the one that owned the window.
  3. **Sync.** A sync runs while they are all closed, for what can only be
     written then: Dark Reader in a browser profile, the additional browsers'
     theming, Qt/KDE, and Pear's config if the app rewrote it on its way out.
  4. **Relaunch.** Each comes back through its own installed launcher where
     one exists (the same systemd scope and wrapper script your launcher
     uses), in your session's environment. An app with no launcher is
     started again from its own program, unless it runs in a sandbox
     (Flatpak and the like): then it is left open rather than closed.
  5. **Place.** Reopened windows open out of sight and are moved straight
     to the workspace their originals were on -- matched by title, else in
     order -- without taking focus from where you are. One that comes back
     with fewer windows than it had (a file manager restores none) has the
     rest opened through its own "new window" action.

  It is best-effort: a relaunch that exits again on its own -- most often an
  application deferring to another copy of itself -- is reported failed, not
  claimed as done, and is not retried. Steam is never listed: it draws its
  own interface regardless of any theme, so there would be nothing to
  restart it for. Nor is anything Omarchy re-themes live on its own when the
  theme changes, such as terminals and the shell. VS Code is listed: Omarchy
  writes its settings, but an open editor keeps its old colors until restarted.

## Palette Sources

**Omarchy:** The daemon installs `theme-set` and `font-set` hooks. Omarchy's own
resolver answers, so derived shades match what Omarchy computes.

**Standalone (plain Hyprland, Quickshell, etc.):**

```bash
hyprchroma palette --template > ~/.config/hyprchroma/palette.toml
$EDITOR ~/.config/hyprchroma/palette.toml
hyprchroma --force
```

Requires twenty named `#rrggbb` keys (`mode` is inferred from the background).
This file overrides Omarchy if present. Use `palette --capture` to save the
active palette and `palette --source` to verify the active source.

## Requirements

Requires a palette source (Omarchy or the TOML file). Without one, the daemon
stops and changes nothing.

| Dependency | Needed for | If missing |
|---|---|---|
| `hyprland` | Event stream | Restarts until Hyprland appears |
| `jq`, `python3` | JSON I/O | Required |
| `adw-gtk-theme` | GTK 3 applications | GTK 3 apps keep system defaults |
| `python-plyvel` | Dark Reader in Chromium | Chromium browsers are skipped |
| [Dark Reader](https://chromewebstore.google.com/detail/dark-reader/eimadpbcbfnmbkopoojfekhnkhdbieeh) | Browser page theming | Web pages won't be themed |
| [Pear Desktop](https://aur.archlinux.org/packages/pear-desktop-bin) | YouTube Music theming | Install it yourself; it is themed once present |
| Thunderbird | Mail window theming | Not offered; off until switched on |
| `flatpak` | Flatpak app theming | Not offered |
| `yaru-icon-theme` | Icons with Yaru | Shipped with Omarchy before 4.6; setup, or Icons then `y`, offers to install it |
| `adwaita-icon-theme` | Icons with Adwaita | Comes with GTK |
| [Reversal](https://aur.archlinux.org/packages/reversal-icon-theme-git) | Icons with Reversal, the default pack | Setup offers to build it from the AUR (or later: Icons, then `r`) at the recipe and source commits reviewed for this release; without it, Icons uses Yaru where it is installed, else Adwaita |
| `python-pillow` | Icons: app covers and Yaru folders | Setup offers to install it |
| `python-numpy` | Icons: Yaru folders | Setup offers to install it with Yaru |
| `bubblewrap` | Setup's build sandbox | Part of Omarchy; setup installs it before building an AUR package without it |
| Firefox, Floorp, Zen, LibreWolf, Waterfox or Vivaldi | Additional browsers | Not offered |

## What it changes

The daemon runs rootless, modifying only files in your home directory (only
pacman installation requires sudo).

* **GTK:** Injects a single `@import` line at the top of `gtk.css` to load
  generated colors from `hyprchroma.css`. Custom overrides remain intact.
* **KDE:** Edits `kdeglobals` in place, touching only the color sections
  Omarchroma manages. Switching it off takes those back out and puts your own
  values for them back; the rest of the file stays as it is.
* **Hooks:** a theme-set or font-set hook of your own that is already named
  `hyprchroma` is moved to `~/.local/state/hyprchroma/replaced-hooks/`, not
  overwritten.
* **Flatpak apps** (only when switched on): adds four read-only grants to your
  user's global Flatpak override, so every Flatpak app can read the theme files
  above, and keeps `GTK_THEME` out of the sandbox. Nothing of hyprchroma's own
  state is granted. Switching it off removes exactly those entries and leaves
  the rest of your overrides as they were.
* **Thunderbird** (only when switched on, under Additional Apps): colors the
  toolbars, folder list and message list. Each profile gets its own
  `chrome/hyprchroma.css`, one `@import` line at the top of `userChrome.css`,
  and one line in `user.js` that lets Thunderbird load it. A `userChrome.css`
  or `user.js` that is a link is left alone. Switching it off removes exactly
  what it added. Thunderbird reads the sheet the next time it starts.
* **Additional browsers** (only when switched on): colors the tabs, toolbar and
  menus of every supported browser with a profile. Each Firefox-family profile
  gets its own `chrome/hyprchroma.css`, one `@import` line at the top of
  `userChrome.css`, and one line in `user.js` that lets the browser load it.
  Vivaldi gets a custom theme named Omarchy, selected, and written only while
  Vivaldi is closed. A `userChrome.css`, `user.js` or `Preferences` that is a
  link (dotfiles, arkenfox) is left alone. Switching it off removes exactly what
  it added, byte for byte, and puts your own Vivaldi theme back.

* **Icons** (only when switched on): writes `icons.theme` in each Omarchy
  theme's folder under `~/.config/omarchy/themes` (a stock theme gets a folder
  holding only that file), builds the `Omarchroma-Icons` icon theme in `~/.icons` with a
  link to it in `~/.local/share/icons`, and sets GTK's icon theme. Each theme's
  own `icons.theme` is saved first and put back when Icons is switched off.
  With covers on, a desktop file of your own whose `Icon=` is a full path is
  changed to name its cover, with its original kept on an
  `X-Omarchroma-Original-Icon=` line, and changed back on switch-off. A full
  path is used only for app artwork: under `/usr`, `/opt`, Flatpak's and
  Snap's folders, or, in your home, `~/.local/share`, `~/.local/opt`,
  `~/.icons`, `~/Applications` and Omarchy's plugin folder. It must be an
  image file of at most 4 MiB. Pictures, documents, downloads and other
  programs' folders are never copied into the icon theme. Such an entry keeps
  its own icon. Covers are readable by you only. Reversal's sage color is
  built from its green one when the color variants are installed.

Generated output is never included in backups.

```text
~/.config/gtk-{3,4}.0/hyprchroma.css   generated colors
~/.config/gtk-{3,4}.0/gtk.css          one @import line, nothing else
~/.config/kdeglobals                   only the color sections
~/.config/*rc                          only [UiSettings] ColorScheme
~/.config/YouTube Music/hyprchroma.css
~/.local/share/color-schemes/Hyprchroma.colors
~/.local/{share,state}/hyprchroma/
~/.config/omarchy/hooks/{theme-set,font-set}.d/hyprchroma
~/.local/share/flatpak/overrides/global  Flatpak apps only, when switched on:
    xdg-config/gtk-3.0:ro  xdg-config/gtk-4.0:ro  xdg-config/kdeglobals:ro
    xdg-data/color-schemes:ro  and GTK_THEME unset
<Thunderbird profile>/chrome/hyprchroma.css  Thunderbird only, when switched on
<browser profile>/chrome/hyprchroma.css  Additional browsers only, when switched on
<browser profile>/chrome/userChrome.css  one @import line, nothing else
<browser profile>/user.js                one preference line, nothing else
<Vivaldi profile>/Preferences            the Omarchy theme, selected
~/.config/omarchy/themes/*/icons.theme   Icons only: "Omarchroma-Icons"
~/.icons/Omarchroma-Icons, ~/.local/share/icons/Omarchroma-Icons  Icons only
~/.local/share/hyprchroma/icons/         Icons only: folders and covers
```

## Global Keybindings

Omarchroma does not edit your Hyprland config. Bind your own keys in
`~/.config/hypr/bindings.lua`:

```lua
local om = "omarchy-shell io.github.nobledoodle.omarchroma"

o.bind("SUPER + ALT + G", "Omarchroma: toggle GTK", om .. " toggleGtk")
o.bind("SUPER + ALT + K", "Omarchroma: toggle Qt/KDE", om .. " toggleQtKde")
o.bind("SUPER + ALT + D", "Omarchroma: toggle Dark Reader", om .. " toggleDarkReader")
o.bind("SUPER + ALT + P", "Omarchroma: toggle Pear Desktop", om .. " togglePear")
o.bind("SUPER + ALT + T", "Omarchroma: toggle Thunderbird", om .. " toggleThunderbird")
o.bind("SUPER + ALT + F", "Omarchroma: toggle Flatpak apps", om .. " toggleFlatpak")
o.bind("SUPER + ALT + B", "Omarchroma: toggle additional browsers", om .. " toggleBrowsers")
o.bind("SUPER + ALT + I", "Omarchroma: toggle icons", om .. " toggleIcons")
o.bind("SUPER + ALT + O", "Omarchroma: next folder color", om .. " nextFolderColor")
o.bind("SUPER + ALT + R", "Omarchroma: refresh", om .. " refresh")
o.bind("SUPER + ALT + A", "Omarchroma: restart stale applications", om .. " restartStaleApps")
```

These drive the bar widget. If running standalone, map to `hyprchroma --force`
instead.

## Remove

Open the panel, press `s` for Settings, then `u` (or click **Uninstall
Omarchroma...**). A terminal walks through each step, says what it changes,
and asks first. Return at step 2 puts your apps' theming and icons back; at
every other step it means no:

1. Stop and disable `hyprchromad.service`.
2. Put your apps' theming and icons back, from the snapshot taken before
   Omarchroma or to Omarchy's defaults. Every theme returns to its own icons.
3. Remove the two theme hooks it added.
4. Remove the `hyprchroma` package (sudo).
5. Remove Reversal, if setup installed it (sudo).
6. Remove helper packages setup installed that nothing else needs (sudo).
7. Delete Omarchroma's settings and snapshots.
8. Remove the panel itself.

Saying yes to 4 to 7 after leaving step 2 puts theming and icons back first,
so nothing is left pointing at what was removed. Only steps that apply are
shown. By hand, the same thing:

```bash
hyprchroma restore --stock        # Do this first (or use --captured)
systemctl --user disable --now hyprchromad.service
sudo pacman -R hyprchroma
omarchy plugin remove io.github.nobledoodle.omarchroma
```

## Contributors

- [Ryan Mulligan](https://github.com/ryantm): quieter notifications, with errors limited to one popup per session ([#6](https://github.com/NobleDoodle/omarchroma/pull/6)).

Thanks also to [@Crucialjun](https://github.com/Crucialjun) ([#4](https://github.com/NobleDoodle/omarchroma/issues/4)) and [@BlueElectivire](https://github.com/BlueElectivire) ([#5](https://github.com/NobleDoodle/omarchroma/issues/5)) for reports that led to fixes.

## Security

Please report security problems privately through
[private vulnerability reporting](https://github.com/NobleDoodle/omarchroma/security/advisories/new),
not as a public issue. See [SECURITY.md](SECURITY.md) for what to include and
what is in scope.

## License

[MIT](LICENSE)

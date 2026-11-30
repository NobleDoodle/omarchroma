import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "io.github.nobledoodle.omarchroma"

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item
    ? panelLoader.item.popoutSwitchClosing === true : false

  // Windows still on the previous theme, plus a service update waiting to be
  // installed. The icon takes the theme's urgent color and a raised count.
  // Settings can hide that display; the panel list stays either way. Windows
  // rather than applications, since that is what there is to close: two
  // Vivaldi windows are two, and Vivaldi changes after the second.
  readonly property bool barAlert: setting("barAlert", true) !== false
  readonly property int staleCount: panelLoader.item && panelLoader.item.staleWindowCount
    ? panelLoader.item.staleWindowCount : 0
  // A service older than this plugin is one more thing to deal with, and says
  // so the same way: the icon in the urgent color, counting it as one. The
  // panel's Update button, lit in the same color, is what clears it.
  readonly property bool updatePending: panelLoader.item ? panelLoader.item.outdated === true : false
  // Not installed at all counts as one too, cleared by the panel's Install.
  readonly property bool installPending: panelLoader.item ? panelLoader.item.installPending === true : false
  readonly property int alertCount: root.barAlert
    ? root.staleCount + (root.updatePending || root.installPending ? 1 : 0) : 0

  function open() { if (panelLoader.item) panelLoader.item.open() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function toggle() { if (panelLoader.item) panelLoader.item.toggle() }
  function togglePanel() { root.toggle() }
  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  // Driving the panel's own functions rather than shelling out again keeps one
  // implementation of "what does toggling this mean": the panel holds the
  // current state, guards against a run already in progress, and reloads
  // settings when the run finishes. The panel is loaded eagerly, so these work
  // whether or not it has ever been opened.
  function toggleFramework(target) {
    var panel = panelLoader.item
    if (!panel) return
    panel.setTargetEnabled(target, !panel.targetEnabled(target))
  }

  function nextFolderColor() {
    var panel = panelLoader.item
    if (panel && panel.targetEnabled("icons")) panel.nextFolderMode()
  }

  function refreshEnabled() {
    if (panelLoader.item) panelLoader.item.refresh("all")
  }

  function injectPanel() {
    var panel = panelLoader.item
    if (!panel) return
    if ("hostWidget" in panel) panel.hostWidget = root
    if ("anchorItem" in panel) panel.anchorItem = button
    if ("bar" in panel) panel.bar = root.bar
    if ("settings" in panel) panel.settings = root.settings
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  IpcHandler {
    target: "io.github.nobledoodle.omarchroma"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    // Named for what it does. This opened the panel while being called
    // "refresh", which reads as "synchronize now" over IPC -- that is the
    // service's sync method, not this one.
    function openPanel(): void { root.open() }

    // Bind these to keys in your own bindings.lua; the plugin ships the
    // capability and never writes a binding itself. The bar shows the count
    // when Settings has that display on; the panel is always there either way.
    function toggleGtk(): void { root.toggleFramework("gtk") }
    function toggleQtKde(): void { root.toggleFramework("qt-kde") }
    function toggleDarkReader(): void { root.toggleFramework("dark-reader") }
    function togglePear(): void { root.toggleFramework("pear") }
    function toggleThunderbird(): void { root.toggleFramework("thunderbird") }
    function toggleVesktop(): void { root.toggleFramework("vesktop") }
    function toggleFlatpak(): void { root.toggleFramework("flatpak") }
    function toggleBrowsers(): void { root.toggleFramework("browsers") }
    function toggleIcons(): void { root.toggleFramework("icons") }
    function nextFolderColor(): void { root.nextFolderColor() }
    function refresh(): void { root.refreshEnabled() }
    // Opens the same confirmation the guide's own "Restart All" button leads
    // to, for a key of your own in bindings.lua. Opens the panel too: unlike a
    // toggle, this has something to show.
    function restartStaleApps(): void {
      var panel = panelLoader.item
      if (!panel) return
      panel.confirmRestartOpen = true
      // Asked afresh, not trusted from status.json: opened right after a
      // sync records the list, the file's change notice can land a moment
      // after this.
      panel.refreshStaleApps()
      root.open()
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\udb80\udfd8"
    active: root.alertCount > 0
    tooltipText: root.opened ? "Close Omarchroma"
      : root.alertCount === 0 ? "Open Omarchroma"
      : "Open Omarchroma: "
        + (root.installPending ? "1 install pending (press i)"
            : root.updatePending ? "1 service update pending" : "")
        + ((root.updatePending || root.installPending) && root.staleCount > 0 ? ", and " : "")
        + (root.staleCount > 0
            ? panelLoader.item.windowsPhrase(root.staleCount) + " to close for the new theme" : "")
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.LeftButton) root.togglePanel()
      // Right click cycles where folders take their color, without opening
      // the panel -- only while Icons is on, so it never changes anything else.
      else if (buttonCode === Qt.RightButton) root.nextFolderColor()
    }
  }

  // Raised to the icon's top right, like an exponent, in the same urgent color.
  Text {
    id: staleBadge
    visible: root.alertCount > 0
    text: root.alertCount > 9 ? "9+" : String(root.alertCount)
    color: button.activeColor
    font.family: button.fontFamily
    font.pixelSize: Math.max(7, Math.round(Style.bar.iconFont * 0.62))
    font.bold: true
    renderType: Text.NativeRendering  // as the shell draws the glyph beside it
    x: Math.round(button.x + (button.width + Style.bar.iconCanvas) / 2 - implicitWidth * 0.3)
    y: Math.round(button.y + (button.height - Style.bar.iconCanvas) / 2 - implicitHeight * 0.35)
    z: 2
  }
}

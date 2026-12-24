import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import qs.Commons as Commons

// Модули бара HEX — строка статуса tmux: « hex  1:www 2:code* 3:chat-   ~/dotfiles — nvim   ⇅ 1.2M │ cpu 12% │ 10.0.0.5».
// Цвета и шрифт — роли профиля из hex.json темы (HxPal). Между показателями справа — черта «│», она часть модуля:
// спрятался модуль — нет и черты (settings.sep: false — без неё).
// settings.slim: true — упрощённая строка tmux (раскладка hex-tmux): у столов только номера, имя программы — у текущего,
// без заливки; часы без даты. Рисуется здесь и в профиле «minimal», вместо значков HxCalm.
// settings.kind:
//   session — « hex » на акценте; наведение — профиль, хост, ядро, время работы; клик — Super+M, правый — лаунчер;
//   windows — столы как окна tmux: номер:программа, метки «*» текущий, «-» прошлый, «Z» во весь экран, «!» зовёт;
//             клик — стол, колесо — соседний;
//   title   — заголовок окна, проступает расшифровкой; клик — обзор столов;
//   media   — «> трек - артист»; клик — плеер, правый — пауза;
// Клик по net, vpn, vol, battery, tray, msg, clock открывает под модулем его панель (HxPop.qml).
//   net     — «⇅ 1.2M» приём и отдача вместе; наведение — порознь и интерфейс; клик — сети Wi-Fi, правый — Super+M;
//   stats   — «cpu 12% mem 34%», от 90 % — тревога; клик — btop;
//   ip      — адрес в локальной сети, без сети — «offline»; клик — скопировать;
//   vpn     — город выхода или «exposed» (omarchy-wired-vpn); VPN нет — модуля нет; клик — Tailscale и v2rayN;
//   vol     — «vol 30%» / «mute»; колесо — громкость, клик — программы и устройства, правый — без звука;
//   battery — «bat 32%» / «chg 32%»; клик — расход и профиль питания, правый — Super+M;
//   tray    — «tray 3»; клик — значки и их меню, правый — Super+M;
//   msg     — «msg 5» / «dnd 5» — уведомлений в истории; клик — список, правый — не беспокоить;
//   clock   — «23:41 22-Dec»; наведение — календарь; клик — календарь с выбором дня, правый — меню выключения.
Item {
  id: root
  property var bar: null
  property string moduleName: ""
  property var settings: ({})
  readonly property string kind: String(settings && settings.kind || "clock")
  readonly property int across: bar && bar.barSize ? bar.barSize : 24
  readonly property bool narrow: Screen.width > 0 && Screen.width < 1700
  readonly property bool sep: ["session", "windows", "title"].indexOf(kind) === -1 && !(settings && settings.sep === false)

  HxPal { id: pal }
  readonly property var palette_: pal
  component T: Text {
    color: pal.fg
    font.family: pal.font; font.pixelSize: pal.size
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    height: root.across
  }
  TextMetrics { id: ch; font.family: pal.font; font.pixelSize: pal.size; text: "0" }
  readonly property real cw: ch.advanceWidth

  // профиль «minimal»: рисует HxCalm, свой вид ниже спрятан
  readonly property bool slim: !!(settings && settings.slim)
  readonly property bool calm: pal.look.variant === "minimal" && !slim
  Loader { id: calmLoader; active: root.calm; sourceComponent: HxCalm { m: root; pal: root.palette_ } }
  implicitHeight: across
  implicitWidth: !shown ? 0 : calm ? (calmLoader.item ? calmLoader.item.implicitWidth : 0) : kind === "windows" ? winRow.implicitWidth + cw : kind === "session" ? tag.width
    : kind === "title" ? titleText.implicitWidth + cw * 2 : partRow.x + partRow.implicitWidth + cw
  visible: shown

  function run(a) { Quickshell.execDetached(a) }
  function widgets(fn, arg) { run(arg === undefined ? ["omarchy-shell", "widgets", fn] : ["omarchy-shell", "widgets", fn, arg]) }
  function goWorkspace(w) { run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ workspace = '" + w + "' }))"]) }
  function cut(s, n) { return s.length > n ? s.slice(0, n - 1) + "…" : s }
  function rate(b) { return b >= 10485760 ? Math.round(b / 1048576) + "M" : b >= 1048576 ? (b / 1048576).toFixed(1) + "M" : b >= 1024 ? Math.round(b / 1024) + "K" : "0K" }

  // ── окна: класс и заголовок → имя, как tmux зовёт окно по программе ──
  function appClass(t) {
    return String((t && t.wayland && t.wayland.appId) || (t && t.lastIpcObject && t.lastIpcObject.class) || "")
  }
  readonly property var terminals: ["kitty", "ghostty", "alacritty", "foot", "wezterm"]
  function brief(cls) { return cls.split(".").pop().toLowerCase().replace(/-(browser|desktop|bin|stable)$/, "") }
  function winName(t) {
    var name = brief(appClass(t))
    if (terminals.indexOf(name) === -1) return cut(name || "?", 10)
    // в терминале — программа из его заголовка («nvim main.py»); путь или «~» — просто оболочка
    var m = /^([a-z][\w.+-]*)(\s|$)/.exec(String(t.title || ""))
    return m ? cut(m[1], 10) : "sh"
  }

  // ── session ──
  Rectangle {
    id: tag
    visible: root.kind === "session" && !root.calm
    width: tagText.implicitWidth + root.cw * 2; height: root.across
    color: hov.hovered ? pal.bright : pal.accent
    T { id: tagText; x: root.cw; text: "hex"; color: pal.bg; font.bold: true }
  }

  // ── windows ──
  property int lastWs: -1
  property int nowWs: -1
  readonly property int focusedWs: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : -1
  onFocusedWsChanged: if (focusedWs !== nowWs) { lastWs = nowWs; nowWs = focusedWs }
  Row {
    id: winRow
    visible: root.kind === "windows" && !root.calm
    x: root.cw
    Repeater {
      model: root.kind !== "windows" || root.calm ? []
        : Hyprland.workspaces.values.filter(w => w.id > 0).sort((a, b) => a.id - b.id)
      delegate: Rectangle {
        id: cell
        required property var modelData
        readonly property bool lit: modelData.id === root.focusedWs
        readonly property var wins: modelData.toplevels ? modelData.toplevels.values : []
        // имя — по окну в фокусе, иначе по первому
        readonly property var top_: wins.find(t => t.activated) || wins[0] || null
        readonly property string flags: (lit ? "*" : modelData.id === root.lastWs ? "-" : "")
          + (modelData.hasFullscreen ? "Z" : "") + (modelData.urgent ? "!" : "")
        width: cellText.implicitWidth + root.cw; height: root.across
        color: cellHov.hovered && (root.slim || !lit) ? pal.line : lit && !root.slim ? pal.fg : "transparent"
        HxDecode {
          id: cellText
          pal: root.palette_
          key: cell.lit
          calm: !cell.lit
          height: root.across
          x: root.cw / 2
          value: root.slim ? cell.modelData.id + (cell.lit ? ":" + (cell.top_ ? root.winName(cell.top_) : "~") + "*" : "") + (cell.modelData.urgent ? "!" : "")
            : cell.modelData.id + ":" + (cell.top_ ? root.winName(cell.top_) : "~")
            + (cell.wins.length > 1 ? "+" + (cell.wins.length - 1) : "") + cell.flags
          color: cell.lit ? (root.slim ? pal.accent : pal.bg) : cell.modelData.urgent ? pal.alert : cellHov.hovered ? pal.fg : pal.dim
          font.bold: cell.lit
        }
        HoverHandler { id: cellHov; cursorShape: Qt.PointingHandCursor }
        function triggerPress(button) { root.goWorkspace(cell.modelData.id) }
        property BarClick click: BarClick { bar: root.bar; target: cell }
      }
    }
  }

  // ── title ──
  readonly property var win: {
    var t = Hyprland.activeToplevel
    return t && t.workspace && t.workspace.id === focusedWs ? t : null
  }
  readonly property string titleLine: {
    if (kind !== "title" || !win) return ""
    var title = String(win.title || "").trim(), app = brief(appClass(win))
    // «Страница — Mozilla Firefox»: имя программы в конце меняется на короткое
    var bare = title.replace(/\s+[—–-]\s+[^—–-]*$/, m => m.toLowerCase().indexOf(app) !== -1 ? "" : m)
    var max = Math.min(Number(settings && settings.max) || 64, room), tail = " — " + app
    if (!bare || bare.toLowerCase() === app) return app.length <= max ? app : ""
    // мало места: сначала короче заголовок, потом одна программа, потом ничего
    return max >= tail.length + 8 ? cut(bare, max - tail.length) + tail : app.length <= max ? app : ""
  }
  // Сколько знаков помещается между заголовком и правой секцией: её ширина меняется, а бар соседей не раздвигает.
  property int room: 64
  property Item leftList: null
  property Item rightList: null
  function findLists() {
    for (var p = root; p && p.parent; p = p.parent) {
      var kids = p.parent.children
      for (var i = 0; i < kids.length; i++)
        if (kids[i] !== p && kids[i].region === "right" && kids[i].entries !== undefined) { leftList = p; rightList = kids[i]; return }
    }
  }
  function measure() {
    if (kind !== "title" || typeof findLists !== "function") return   // модуль уже разбирают
    if (!rightList) findLists()
    if (rightList && cw > 0) room = Math.max(0, Math.floor((rightList.x - root.mapToItem(rightList.parent, 0, 0).x) / cw) - 3)
  }
  Connections { target: root.leftList; function onWidthChanged() { Qt.callLater(root.measure) } }
  Connections { target: root.rightList; function onXChanged() { Qt.callLater(root.measure) } }
  onCwChanged: Qt.callLater(measure)
  onBarChanged: Qt.callLater(measure)
  HxDecode {
    id: titleText
    pal: root.palette_
    key: root.win ? root.win.address : ""
    visible: root.kind === "title" && !root.calm
    x: root.cw
    clip: true
    height: root.across
    value: root.titleLine
    color: hov.hovered ? pal.fg : pal.dim
  }

  // ── показатели справа ──
  property real cpu: 0
  property real mem: 0
  property real temp: 0
  property real down: 0
  property real up: 0
  property string dev: ""
  property var prevCpu: null
  property var prevNet: null
  FileView {
    id: statFile; path: root.kind === "stats" ? "/proc/stat" : ""; printErrors: false; blockLoading: true
    onLoaded: {
      var f = text().split("\n", 1)[0].trim().split(/\s+/), total = 0
      for (var i = 1; i <= 8 && i < f.length; i++) total += Number(f[i])
      var idle = Number(f[4]) + Number(f[5]), p = root.prevCpu
      if (p && total > p.total) root.cpu = Math.max(0, Math.min(1, 1 - (idle - p.idle) / (total - p.total)))
      root.prevCpu = { total: total, idle: idle }
    }
  }
  FileView {
    id: memFile; path: root.kind === "stats" ? "/proc/meminfo" : ""; printErrors: false; blockLoading: true
    onLoaded: {
      var t = text(), g = k => { var m = new RegExp(k + ":\\s+(\\d+)").exec(t); return m ? Number(m[1]) : 0 }
      if (g("MemTotal") > 0) root.mem = 1 - g("MemAvailable") / g("MemTotal")
    }
  }
  FileView {
    id: netFile; path: root.kind === "net" ? "/proc/net/dev" : ""; printErrors: false; blockLoading: true
    onLoaded: {
      var best = null, now = Date.now(), p = root.prevNet
      text().split("\n").slice(2).forEach(l => {
        // только настоящие интерфейсы: туннели VPN посчитали бы тот же трафик второй раз
        var m = l.trim().split(/[:\s]+/)
        if (m.length < 10 || !/^(en|eth|wl|ww|usb)/.test(m[0])) return
        var rx = Number(m[1]), tx = Number(m[9])
        if (!best || rx + tx > best.rx + best.tx) best = { name: m[0], rx: rx, tx: tx, t: now }
      })
      if (best && p && p.name === best.name && now > p.t) {
        root.down = Math.max(0, (best.rx - p.rx) / (now - p.t) * 1000)
        root.up = Math.max(0, (best.tx - p.tx) / (now - p.t) * 1000)
      }
      root.dev = best ? best.name : ""
      root.prevNet = best
    }
  }
  Timer {
    interval: 2000; repeat: true; triggeredOnStart: true
    running: root.kind === "stats" || root.kind === "net"
    onTriggered: if (root.kind === "net") netFile.reload(); else { statFile.reload(); memFile.reload() }
  }

  // ip, vpn, msg — короткие команды; повтор — по probeEvery
  property string ip: ""
  property var vpn: ({})
  property int msgs: 0
  property bool dnd: false
  property string sysinfo: ""
  readonly property var probeCmd: ({
    ip: "ip -4 -o addr show scope global 2>/dev/null | awk '$2 ~ /^(en|eth|wl|ww|usb)/ {split($4, a, \"/\"); print a[1]; exit}'",
    vpn: "command -v omarchy-wired-vpn >/dev/null && omarchy-wired-vpn",
    msg: "ls ~/.local/state/omarchy/notifications/history 2>/dev/null | wc -l; jq -r '.dnd // .doNotDisturb // false' ~/.local/state/omarchy/notifications.json 2>/dev/null || echo false",
    session: "printf 'host    %s\\nkernel  %s\\nuptime  %s' \"$(cat /etc/hostname)\" \"$(uname -r)\" \"$(uptime -p | sed 's/^up //')\""
  })[kind] || ""
  readonly property int probeEvery: ({ ip: 10000, vpn: 15000, msg: 5000, session: 60000 })[kind] || 60000
  Process {
    id: probe
    command: ["bash", "-c", root.probeCmd]
    stdout: StdioCollector {
      onStreamFinished: {
        var s = text.trim()
        if (root.kind === "ip") root.ip = s
        else if (root.kind === "session") root.sysinfo = s
        else if (root.kind === "msg") { var l = s.split("\n"); root.msgs = Number(l[0]) || 0; root.dnd = l[1] === "true" }
        else if (root.kind === "vpn") { try { root.vpn = JSON.parse(s) } catch (e) { root.vpn = {} } }
      }
    }
  }
  function pollSoon() { again.restart() }
  function poll() { if (probeCmd !== "" && !probe.running) probe.running = true }
  Timer { interval: root.probeEvery; repeat: true; running: root.probeCmd !== ""; triggeredOnStart: true; onTriggered: root.poll() }
  Timer { id: again; interval: 600; onTriggered: root.poll() }

  PwObjectTracker { objects: root.kind === "vol" && Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : [] }
  readonly property var audio: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
  readonly property var player: {
    var all = Mpris.players.values
    return all.find(p => p.isPlaying) || all[0] || null
  }
  readonly property string song: player ? [player.trackTitle, player.trackArtist].filter(x => !!x).join(" - ") : ""
  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: !!battery && battery.isLaptopBattery
  readonly property bool charging: hasBattery && battery.state === UPowerDeviceState.Charging
  readonly property bool vpnUp: !!((vpn.v2rayn && vpn.v2rayn.up) || (vpn.tailscale && vpn.tailscale.up))

  property date now: new Date()
  Timer {
    interval: 1000; repeat: true; running: root.kind === "clock"; triggeredOnStart: true
    onTriggered: { var d = new Date(); if (d.getMinutes() !== root.now.getMinutes() || d.getHours() !== root.now.getHours()) root.now = d }
  }

  readonly property bool shown: kind === "media" ? song !== "" : kind === "battery" ? hasBattery
    : kind === "tray" ? SystemTray.items.values.length > 0 : kind === "vpn" ? vpnUp : kind === "title" ? titleLine !== "" : true

  // куски показателя: [подпись тускло, значение, цвет значения]
  function hot(v) { return v >= 0.9 ? pal.alert : pal.fg }
  function pct(v) { return String(Math.round(v * 100)).padStart(2, " ") + "%" }
  readonly property var parts: {
    switch (kind) {
      case "media": return [[player && player.isPlaying ? ">" : "=", cut(song, narrow ? 20 : 40), pal.accent2]]
      case "net": return [["⇅", rate(down + up).padStart(4, " "), dev === "" ? pal.alert : pal.fg]]
      case "stats": return [["cpu", pct(cpu), hot(cpu)], ["mem", pct(mem), hot(mem)]]
      case "ip": return [["", ip || "offline", ip ? pal.accent : pal.alert]]
      case "vpn": return [["vpn", vpn.active ? String(vpn.place || vpn.country || vpn.label || vpn.active).toLowerCase() : "exposed", vpn.active ? pal.okay : pal.alert]]
      case "vol": return audio && audio.muted ? [["mute", "", pal.dim]] : [["vol", audio ? pct(audio.volume) : "--", pal.fg]]
      case "battery": return [[charging ? "chg" : "bat", pct(battery.percentage), charging ? pal.okay : battery.percentage < 0.15 ? pal.alert : pal.fg]]
      case "tray": return [["tray", String(SystemTray.items.values.length), pal.fg]]
      case "msg": return [[dnd ? "dnd" : "msg", String(msgs), dnd ? pal.warn : pal.fg]]
      case "clock": return [["", Qt.formatTime(now, "HH:mm"), pal.bright]].concat(slim ? [] : [[Qt.locale("en_US").toString(now, "dd-MMM"), "", pal.dim]])
    }
    return []
  }
  Rectangle {
    visible: root.parts.length > 0 && hov.hovered && !root.calm
    x: partRow.x - root.cw / 2; width: partRow.implicitWidth + root.cw; height: root.across
    color: pal.line
  }
  T { visible: !root.calm && root.sep && root.parts.length > 0; text: "│"; color: pal.line }
  Row {
    id: partRow
    visible: root.parts.length > 0 && !root.calm
    x: root.sep ? root.cw * 2 : root.cw
    spacing: root.cw
    Repeater {
      model: root.parts
      delegate: Row {
        id: part
        required property var modelData
        spacing: root.cw
        T { visible: text !== ""; text: part.modelData[0]; color: pal.dim }
        // числа тикают постоянно — расшифровываются только имена и адреса
        T { visible: !word.visible && text !== ""; text: part.modelData[1]; color: part.modelData[2]; font.bold: root.kind === "clock" }
        HxDecode {
          id: word
          pal: root.palette_
          visible: ["media", "ip", "vpn"].indexOf(root.kind) !== -1
          height: root.across
          value: visible && !root.calm ? part.modelData[1] : ""; color: part.modelData[2]
        }
      }
    }
  }

  // ── подсказка ──
  property int month: 0
  function calendar() {
    var d = new Date(now.getFullYear(), now.getMonth() + month, 1), en = Qt.locale("en_US")
    var head = en.toString(d, "MMMM yyyy"), first = (d.getDay() + 6) % 7
    var days = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate()
    var lines = [" ".repeat(Math.floor((20 - head.length) / 2)) + head, "Mo Tu We Th Fr Sa Su"], row = "   ".repeat(first)
    for (var i = 1; i <= days; i++) {
      row += String(i).padStart(2, " ") + " "
      if ((first + i) % 7 === 0 || i === days) { lines.push(row.replace(/\s+$/, "")); row = "" }
    }
    return lines.join("\n")
  }
  // подсказка центрирует строки — добиваем пробелами до одной ширины, иначе столбцы разъезжаются
  function block(s) {
    var l = s.split("\n"), w = Math.max.apply(null, l.map(x => x.length))
    return l.map(x => x.padEnd(w, "\u00a0")).join("\n")
  }
  function tip() {
    switch (kind) {
      case "session": return "profile " + pal.profile + "\n" + sysinfo
      case "title": return win ? String(win.title || "") : ""
      case "media": return song
      case "net": return (dev || "no link") + "\nrx " + rate(down) + "/s\ntx " + rate(up) + "/s"
      case "ip": return ip ? "click: copy" : ""
      case "vpn": return [vpn.v2rayn && vpn.v2rayn.up ? "v2rayN     " + (vpn.v2rayn.name || "up") : "",
        vpn.tailscale && vpn.tailscale.up ? "tailscale  " + (vpn.tailscale.exit ? vpn.tailscale.city || vpn.tailscale.name : "up, no exit node") : ""].filter(x => x).join("\n")
      case "tray": return SystemTray.items.values.map(i => i.title || i.id).join("\n")
      case "clock": return calendar()
    }
    return ""
  }
  // бар держит подсказку, пока у её цели tooltipHovered
  readonly property bool tooltipHovered: hov.hovered
  HoverHandler {
    id: hov
    enabled: root.kind !== "windows"
    cursorShape: Qt.PointingHandCursor
  }
  onTooltipHoveredChanged: {
    if (!bar) return
    var s = tooltipHovered && !popOpen ? block(tip()) : ""
    if (s !== "") bar.showTooltip(root, s)
    else { month = 0; bar.hideTooltip(root) }
  }
  WheelHandler {
    enabled: ["windows", "vol", "clock"].indexOf(root.kind) !== -1
    onWheel: e => {
      var d = e.angleDelta.y > 0 ? 1 : -1
      if (root.kind === "windows") root.goWorkspace(d > 0 ? "e-1" : "e+1")
      else if (root.kind === "vol") { if (root.audio) root.audio.volume = Math.max(0, Math.min(1.5, root.audio.volume + d * 0.05)) }
      else { root.month -= d; if (root.bar && !root.popOpen) root.bar.showTooltip(root, root.block(root.calendar())) }
    }
  }

  // ── панель ── создаётся при первом клике и остаётся; бар закрывает её через close(), когда открывается чужая
  property bool popOpen: false
  property bool popFused: false   // фон и рамку панели рисует облик окон райса (ставит PopSkin.qml)
  readonly property var popGrip: ({ pal: pal, height: pal.size + 8 })   // ручка панели — «::» в её заголовке (Bar.qml, popTabComponent)
  function close() { popOpen = false }
  function togglePop() { popLoader.active = true; popOpen = !popOpen; if (popOpen && bar) bar.hideTooltip(root) }
  onShownChanged: if (!shown) popOpen = false
  Loader {
    id: popLoader
    active: false
    sourceComponent: HxPop { module: root; pal: root.palette_ }
  }

  function triggerPress(button) {
    var right = button === Qt.RightButton
    if (!right && ["net", "vpn", "vol", "battery", "tray", "msg", "clock"].indexOf(kind) !== -1) { togglePop(); return }
    switch (kind) {
      case "session": right ? run(["omarchy-menu", "toggle", "apps"]) : widgets("toggleSettings"); break
      case "title": widgets("toggleOverview"); break
      case "media": if (right && player) player.togglePlaying(); else widgets("togglePlayer"); break
      case "net": case "vpn": widgets("openSettingsSection", "wifi"); break
      case "stats": run(["omarchy-launch-or-focus-tui", "btop"]); break
      case "ip": if (ip) { run(["wl-copy", ip]); run(["notify-send", "-t", "2000", "hex", "ip copied"]) } break
      case "vol": if (audio) audio.muted = !audio.muted; break
      case "battery": widgets("openSettingsSection", "power"); break
      case "tray": widgets("openSettingsSection", "tray"); break
      case "msg": run(["omarchy-shell", "notifications", "toggleDnd"]); again.restart(); break
      case "clock": widgets("togglePower"); break
    }
  }
  property BarClick click: BarClick { bar: root.bar; target: root.kind === "windows" ? null : root }
}

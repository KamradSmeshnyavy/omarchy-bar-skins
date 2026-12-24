import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import qs.Commons as Commons
import qs.Ui

// Панели модулей бара HEX: клик по показателю открывает под ним список, как всплывающее окно tmux.
//   tray    — значки трея: Enter / клик — открыть программу, → / правый — её меню (с вложенными), средний — второе действие;
//   msg     — «не беспокоить» и последние уведомления: Enter — весь текст, → / правый — к окну программы;
//   battery — заряд, расход, здоровье, порог зарядки, профиль TLP или выбор профиля (power-profiles-daemon);
//   clock   — календарь: стрелки — дни и недели, [ ] — месяцы, t — сегодня, Enter — скопировать дату;
//   vol     — громкость, микрофон, программы, устройства;
//   net     — Wi-Fi: сети рядом, подключение (и с паролем), отключение;
//   vpn     — Tailscale и v2rayN.
// Содержимое — массив строк rows ({ k: вид, t: слева, v: справа, … }), одна разметка и одна клавиатура на все виды:
//   head | item | gauge | text | cal | input;  act() — Enter / клик, more() — → / правый, adj(±1) — ← →, put(0…1) — клик по шкале.
// Окно — стоковый KeyboardPanel (клик мимо, Esc, переключение между модулями, язычок для перетаскивания).
Item {
  id: pop
  required property Item module   // HxModule: kind, bar, popOpen, ip, dev, down, up, vpn, msgs, dnd…
  required property var pal
  readonly property string kind: module.kind
  readonly property bool shown: module.popOpen
  readonly property real cw: module.cw
  readonly property int rh: pal.size + 8
  readonly property int cols: ({ tray: 40, msg: 66, battery: 50, clock: 32, vol: 56, net: 50, vpn: 46 })[kind] || 44

  property int sel: 0
  property string armed: ""   // строка, ждущая второго Enter (очистка истории)
  function close() { module.popOpen = false }
  function run(a) { Quickshell.execDetached(a) }
  function section(name) { close(); module.widgets("openSettingsSection", name) }
  function cut(s, n) { s = String(s || "").replace(/\s+/g, " ").trim(); return s.length > n ? s.slice(0, n - 1) + "…" : s }

  // панель открылась — надписи проступают из шестнадцатеричных цифр (HxPal.scramble); одна доля на все строки
  property real reveal: 1
  function veil(s) { return reveal < 1 ? pal.scramble(String(s), reveal) : String(s) }
  Timer { interval: 33; repeat: true; running: pop.reveal < 1; onTriggered: pop.reveal = Math.min(1, pop.reveal + 0.1) }

  onShownChanged: {
    if (shown && pal.decode !== "off") reveal = 0
    if (shown) { armed = ""; open_ = -1; asking = ""; day = new Date(); trayItem = null; dropStack(); sel = -1; reload(); Qt.callLater(resel) }
    else asking = ""
  }
  Component.onCompleted: if (shown) { reload(); Qt.callLater(resel) }
  // строки пришли или исчезли — выбор остаётся на живой строке; сам он никогда не встаёт на «не беспокоить»
  function resel() { if (!live(sel)) sel = firstSel() }
  onRowsChanged: Qt.callLater(resel)
  function reload() { if (kind === "msg") msgProc.running = true; else if (kind === "battery") powerProc.running = true }

  // ── tray ──
  property var trayItem: null
  property var stack: []      // [{ opener, title }] — открытые вложенные меню
  property bool settling: false
  Timer { id: settle; interval: 250; onTriggered: pop.settling = false }
  QsMenuOpener { id: rootMenu; menu: pop.trayItem ? pop.trayItem.menu : null }
  Component { id: subMenu; QsMenuOpener {} }
  // смена уровня пересоздаёт строки под курсором — четверть секунды клики не считаются
  function hush() { settling = true; settle.restart(); sel = -1; flick.contentY = 0; Qt.callLater(resel) }
  function dropStack() { var s = stack; stack = []; for (var i = s.length - 1; i >= 0; i--) s[i].opener.destroy() }
  function openMenu(it) { if (!it.menu) return; dropStack(); trayItem = it; hush() }
  function back() {
    if (kind !== "tray" || !trayItem) return false
    if (stack.length === 0) trayItem = null
    else { var s = stack.slice(), last = s.pop(); stack = s; last.opener.destroy() }
    hush()
    return true
  }
  function enter(entry) {
    var o = subMenu.createObject(pop, { menu: entry })
    if (o) { stack = stack.concat([{ opener: o, title: String(entry.text || "") }]); hush() }
  }
  function trayRows() {
    if (!trayItem) return SystemTray.items.values.map(it => ({
      k: "item", t: cut(it.title || it.tooltipTitle || it.id, 28), icon: String(it.icon || ""), v: it.hasMenu ? "menu ›" : "",
      c: it.status === Status.NeedsAttention ? pal.alert : it.status === Status.Passive ? pal.dim : pal.fg,
      act: () => { if (it.onlyMenu) openMenu(it); else { it.activate(); close() } },
      more: () => openMenu(it), mid: () => { it.secondaryActivate(); close() }, wheel: d => it.scroll(d, false)
    }))
    var list = (stack.length ? stack[stack.length - 1].opener : rootMenu).children, out = []
    var all = list && list.values ? list.values : []
    all.forEach(e => {
      // первая строка многих меню — имя самой программы
      if (!stack.length && !out.length && e.hasChildren && String(e.text).toLowerCase() === String(trayItem.title || trayItem.id).toLowerCase()) return
      if (e.isSeparator) { if (out.length && out[out.length - 1].k !== "rule") out.push({ k: "rule" }); return }
      out.push({
        k: "item", t: cut(String(e.text || "").replace(/_(?=\S)/, ""), 34), icon: String(e.icon || ""), v: e.hasChildren ? "›" : "",
        on: e.buttonType === QsMenuButtonType.None ? undefined : e.checkState === Qt.Checked, radio: e.buttonType === QsMenuButtonType.RadioButton,
        off: !e.enabled,
        act: () => { if (e.hasChildren) enter(e); else { e.triggered(); close() } }, more: e.hasChildren ? () => enter(e) : null
      })
    })
    return out.length ? out : [{ k: "text", t: "empty menu", c: pal.dim }]
  }

  // ── msg ──
  property var msgs: []
  property int open_: -1
  Process {
    id: msgProc
    command: ["bash", "-c", "cd ~/.local/state/omarchy/notifications/history 2>/dev/null || exit 0; command ls -t -- *.json 2>/dev/null | head -n 40 | xargs -r -d '\\n' jq -c '{app, summary, body, timestamp, urgency}' 2>/dev/null"]
    stdout: StdioCollector {
      onStreamFinished: {
        var out = []
        text.split("\n").forEach(l => { if (l) try { out.push(JSON.parse(l)) } catch (e) {} })
        pop.msgs = out.sort((a, b) => Number(b.timestamp) - Number(a.timestamp))
      }
    }
  }
  function winOf(app) {
    var a = String(app || "").toLowerCase().replace(/[^a-z0-9а-я]/g, "")
    return a === "" ? null : Hyprland.toplevels.values.find(t => {
      var c = module.appClass(t).toLowerCase().replace(/[^a-z0-9а-я]/g, "")
      return c !== "" && (c.indexOf(a) !== -1 || a.indexOf(c) !== -1)
    }) || null
  }
  function jump(app) {
    var w = winOf(app)
    if (!w) return
    close()
    target = "hl.dispatch(hl.dsp.focus({ window = 'address:0x" + String(w.address).replace(/^0x/, "") + "' }))"
    leap.restart()
  }
  // к окну — когда панель уже отдала клавиатуру, иначе фокус вернётся к прежнему
  property string target: ""
  Timer { id: leap; interval: 160; onTriggered: pop.run(["hyprctl", "eval", pop.target]) }
  function msgRows() {
    var out = [{ k: "item", t: "do not disturb", on: module.dnd, act: () => { module.dnd = !module.dnd; run(["omarchy-shell", "notifications", "toggleDnd"]); module.pollSoon() } },
      { k: "head", t: "log", v: String(module.msgs) }]
    var today = new Date().toDateString()
    msgs.forEach((n, i) => {
      var d = new Date(Number(n.timestamp)), w = winOf(n.app)
      out.push({
        k: "item", t: (n.urgency >= 2 ? "[!] " : n.urgency < 1 ? "[*] " : "[+] ") + Qt.formatDateTime(d, d.toDateString() === today ? "HH:mm" : "dd.MM") + " "
          + cut((n.app ? n.app + ": " : "") + (n.summary || n.body), 46),
        c: n.urgency >= 2 ? pal.alert : n.urgency < 1 ? pal.dim : pal.fg, v: w ? "›" : "",
        act: () => { open_ = open_ === i ? -1 : i }, more: w ? () => jump(n.app) : null
      })
      if (open_ === i) out.push({ k: "text", t: [n.summary, String(n.body || "").replace(/<[^>]+>/g, "")].filter(x => x).join("\n"), c: pal.dim, pad: 4 })
    })
    if (!msgs.length) out.push({ k: "text", t: "nothing logged", c: pal.dim })
    else out.push({ k: "rule" }, { k: "item", t: armed === "clear" ? "clear the whole log? enter again" : "clear log", c: armed === "clear" ? pal.alert : pal.dim, act: () => {
      if (armed !== "clear") { armed = "clear"; return }
      armed = ""; msgs = []; sel = 0; run(["omarchy-shell", "notifications", "clear"]); module.pollSoon()
    } })
    return out
  }

  // ── battery ──
  // Профиль питания выбирается, только если работает power-profiles-daemon: с TLP он замаскирован, а PowerProfiles
  // всё равно отвечает «balanced». Тогда вместо выбора — что сейчас делает сам TLP (менять его профиль может только root).
  property bool ppd: false
  property string tlp: ""
  property string limit: ""
  Process {
    id: powerProc
    command: ["bash", "-c", "systemctl is-active -q power-profiles-daemon && echo 1 || echo 0; head -n1 /run/tlp/last_pwr 2>/dev/null || echo; "
      + "for b in /sys/class/power_supply/BAT*; do echo \"$(<$b/charge_control_start_threshold) $(<$b/charge_control_end_threshold)\"; break; done 2>/dev/null"]
    stdout: StdioCollector {
      onStreamFinished: {
        var l = text.split("\n"), m = /^([0-2]) /.exec(l[1] || ""), t = /^(\d+) (\d+)$/.exec(l[2] || "")
        pop.ppd = l[0] === "1"
        pop.tlp = m ? ["performance", "balanced", "power-saver"][Number(m[1])] : ""
        pop.limit = t && Number(t[2]) < 100 ? t[1] + "-" + t[2] + "%" : ""
      }
    }
  }
  function span(s) { var m = Math.round(s / 60); return m < 1 ? "" : Math.floor(m / 60) + ":" + String(m % 60).padStart(2, "0") }
  function batteryRows() {
    var b = UPower.displayDevice, ch = module.charging, left = span(ch ? b.timeToFull : b.timeToEmpty)
    // здоровье знает само устройство, а не сводка displayDevice
    var cell = UPower.devices.values.find(d => d.isLaptopBattery && d.healthSupported)
    var out = [{ k: "gauge", t: ch ? "charging" : UPower.onBattery ? "on battery" : "plugged in", val: b.percentage, c: b.percentage < 0.15 && UPower.onBattery ? pal.alert : ch ? pal.okay : pal.accent, still: true }]
    if (left) out.push({ k: "text", t: ch ? "full in" : "left", v: left })
    if (Math.abs(b.changeRate) > 0.05) out.push({ k: "text", t: ch ? "charge" : "draw", v: Math.abs(b.changeRate).toFixed(1) + " W" })
    out.push({ k: "text", t: "energy", v: b.energy.toFixed(1) + " / " + b.energyCapacity.toFixed(1) + " Wh" })
    if (cell) out.push({ k: "text", t: "health", v: Math.round(cell.healthPercentage) + "%" })
    if (limit) out.push({ k: "text", t: "charge limit", v: limit })
    if (tlp) out.push({ k: "text", t: "tlp profile", v: tlp })
    if (ppd) out.push({ k: "head", t: "power profile" })
    if (ppd) [["power-saver", PowerProfile.PowerSaver], ["balanced", PowerProfile.Balanced], ["performance", PowerProfile.Performance]].forEach(p => {
      if (p[1] === PowerProfile.Performance && !PowerProfiles.hasPerformanceProfile) return
      out.push({ k: "item", t: p[0], radio: true, on: PowerProfiles.profile === p[1], act: () => run(["omarchy-powerprofiles-set", UPower.onBattery ? "battery" : "ac", p[0]]) })
    })
    out.push({ k: "rule" }, { k: "item", t: "power menu…", c: pal.dim, act: () => { close(); module.widgets("togglePower") } },
      { k: "item", t: "power settings…", c: pal.dim, act: () => section("power") })
    return out
  }

  // ── clock ──
  property date day: new Date()
  function shift(n) { day = new Date(day.getFullYear(), day.getMonth(), day.getDate() + n) }
  function turn(n) {
    var last = new Date(day.getFullYear(), day.getMonth() + n + 1, 0).getDate()
    day = new Date(day.getFullYear(), day.getMonth() + n, Math.min(day.getDate(), last))
  }
  function iso(d) { return Qt.formatDate(d, "yyyy-MM-dd") }
  function week(d) {   // неделя ISO 8601: по четвергу
    var t = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 3 - (d.getDay() + 6) % 7), f = new Date(t.getFullYear(), 0, 4)
    return 1 + Math.round(((t - f) / 86400000 - 3 + (f.getDay() + 6) % 7) / 7)
  }
  function away(d) {
    var a = new Date(); a = new Date(a.getFullYear(), a.getMonth(), a.getDate())
    var n = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - a) / 86400000)
    return n === 0 ? "today" : n === 1 ? "tomorrow" : n === -1 ? "yesterday" : n > 0 ? "in " + n + " days" : -n + " days ago"
  }
  function copyDay() { run(["wl-copy", iso(day)]); run(["notify-send", "-t", "2000", "hex", iso(day) + " copied"]) }
  function clockRows() {
    return [{ k: "cal", act: copyDay, adj: shift }, { k: "rule" },
      { k: "text", t: Qt.locale("en_US").toString(day, "ddd d MMM yyyy"), v: away(day), c: pal.fg },
      { k: "text", t: "week " + week(day), v: "day " + Math.round((Date.UTC(day.getFullYear(), day.getMonth(), day.getDate()) - Date.UTC(day.getFullYear(), 0, 0)) / 86400000) },
      { k: "rule" }, { k: "item", t: "copy " + iso(day), act: copyDay }, { k: "item", t: "calendar settings…", c: pal.dim, act: () => section("calendar") }]
  }

  // ── vol ──
  readonly property var nodes: kind === "vol" && shown ? Pipewire.nodes.values.filter(n => n.audio && !/quickshell/.test(n.name)) : []
  PwObjectTracker { objects: pop.nodes }
  // «Core Ultra 200V Series Processors HD Audio Speaker» → «Speaker»: имя карты у всех выходов одно
  function nodeName(n) {
    var s = String(n.description || n.nickname || n.name)
    return cut(s.replace(/^.*\b(HD Audio|Audio Controller)\s+(?=\S)/, ""), 44)
  }
  function level(name, n, sym) {
    return { k: "gauge", t: name, val: n.audio.volume, c: n.audio.muted ? pal.dim : pal.accent, v: n.audio.muted ? "mute" : "",
      act: () => { n.audio.muted = !n.audio.muted }, put: x => { n.audio.muted = false; n.audio.volume = x },
      adj: d => { n.audio.volume = Math.max(0, Math.min(1, n.audio.volume + d * 0.05)) } }
  }
  function volRows() {
    var o = Pipewire.defaultAudioSink, i = Pipewire.defaultAudioSource, out = []
    if (o && o.audio) out.push(level("output", o))
    if (i && i.audio) out.push(level("mic", i))
    var apps = nodes.filter(n => n.isStream && n.isSink)
    if (apps.length) out.push({ k: "head", t: "apps" })
    apps.forEach(n => out.push(level(cut((n.properties && n.properties["application.name"]) || n.description || n.name, 14).toLowerCase(), n)))
    var outs = nodes.filter(n => !n.isStream && n.isSink), ins = nodes.filter(n => !n.isStream && !n.isSink)
    if (outs.length) out.push({ k: "head", t: "output device" })
    outs.forEach(n => out.push({ k: "item", t: nodeName(n), radio: true, on: n === o, act: () => { Pipewire.preferredDefaultAudioSink = n } }))
    if (ins.length) out.push({ k: "head", t: "input device" })
    ins.forEach(n => out.push({ k: "item", t: nodeName(n), radio: true, on: n === i, act: () => { Pipewire.preferredDefaultAudioSource = n } }))
    out.push({ k: "rule" }, { k: "item", t: "audio settings…", c: pal.dim, act: () => section("audio") })
    return out
  }

  // ── net ──
  readonly property var wifi: kind === "net" ? Networking.devices.values.find(d => d.type === DeviceType.Wifi) || null : null
  // поиск сетей идёт, только пока панель открыта
  Binding { target: pop.wifi; when: pop.wifi !== null && pop.shown; property: "scannerEnabled"; value: true; restoreMode: Binding.RestoreValue }
  property string asking: ""   // сеть, для которой вводится пароль
  property string failed: ""
  Connections { target: pop; function onAskingChanged() { if (pop.asking === "" && pop.shown) keys.forceActiveFocus() } }
  function join(n) {
    failed = ""
    if (n.connected) { if (armed === "drop") { armed = ""; n.disconnect() } else armed = "drop" }   // разрыв связи — вторым нажатием
    else if (n.known || n.security === WifiSecurityType.Open || n.security === WifiSecurityType.Owe) n.connect()
    else asking = asking === n.name ? "" : n.name
  }
  Connections {
    target: pop.wifi ? pop.wifi.networks.values.find(n => n.stateChanging) || null : null
    ignoreUnknownSignals: true
    function onConnectionFailed(reason) { pop.failed = target.name }
  }
  function netRows() {
    var out = [{ k: "text", t: module.dev || "no link", v: "rx " + module.rate(module.down) + "/s  tx " + module.rate(module.up) + "/s", c: pal.fg }]
    if (!wifi) return out.concat([{ k: "text", t: "no wi-fi adapter", c: pal.dim }])
    out.push({ k: "item", t: "wi-fi", on: Networking.wifiEnabled, act: () => { Networking.wifiEnabled = !Networking.wifiEnabled } })
    if (Networking.wifiEnabled) {
      var nets = wifi.networks.values.filter(n => n.name).sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength) || a.name.localeCompare(b.name)).slice(0, 14)
      out.push({ k: "head", t: "networks", v: nets.length ? "" : "scanning…" })
      nets.forEach(n => {
        var lvl = Math.max(n.connected ? 1 : 0, Math.min(4, Math.ceil(n.signalStrength * 4)))
        var free = n.security === WifiSecurityType.Open || n.security === WifiSecurityType.Owe
        out.push({ k: "item", radio: true, on: n.connected, t: cut(n.name, 24),
          v: n.connected && armed === "drop" ? "disconnect? enter again" : (n.stateChanging ? "…" : failed === n.name ? "failed" : n.known ? "saved" : free ? "open" : "lock") + "  [" + "#".repeat(lvl) + "-".repeat(4 - lvl) + "]",
          c: failed === n.name ? pal.alert : n.connected ? pal.bright : n.known ? pal.fg : pal.dim, act: () => join(n) })
        if (asking === n.name && !n.connected) out.push({ k: "input", t: "psk:", send: s => { asking = ""; if (s.length >= 8) n.connectWithPsk(s) } })
      })
    }
    out.push({ k: "rule" }, { k: "item", t: "bluetooth…", c: pal.dim, act: () => section("bt") }, { k: "item", t: "network settings…", c: pal.dim, act: () => section("wifi") })
    return out
  }

  // ── vpn ──
  function vpnRows() {
    var v = module.vpn || {}, ts = v.tailscale, x = v.v2rayn, out = []
    out.push({ k: "text", t: "exit", v: v.active ? String(v.place || v.country || v.label || v.active) : "exposed", c: v.active ? pal.okay : pal.alert })
    if (ts) out.push({ k: "item", t: "tailscale", on: !!ts.up, v: ts.exit ? cut(ts.city || ts.name, 20) : ts.up ? "no exit node" : "",
      act: () => { run(["omarchy-wired-vpn", "tailscale"]); module.pollSoon() } })
    if (x) {
      var icon = SystemTray.items.values.find(i => /v2rayn/i.test(i.id + i.title))
      out.push({ k: "item", t: "v2rayN", on: !!x.up, v: x.up ? cut(x.name || "up", 24) : "", c: icon ? pal.fg : pal.dim, act: () => { if (icon) { icon.activate(); close() } } })
    }
    out.push({ k: "rule" }, { k: "item", t: "network settings…", c: pal.dim, act: () => section("wifi") })
    return out
  }

  // ── общее ──
  readonly property var rows: !shown && !panel.visible ? [] : kind === "tray" ? trayRows() : kind === "msg" ? msgRows() : kind === "battery" ? batteryRows()
    : kind === "clock" ? clockRows() : kind === "vol" ? volRows() : kind === "net" ? netRows() : kind === "vpn" ? vpnRows() : []
  readonly property string title: kind === "tray" && trayItem ? [cut(trayItem.title || trayItem.id, 24)].concat(stack.map(s => s.title)).join(" › ")
    : ({ msg: "messages", vol: "audio", net: "network", clock: "calendar" })[kind] || kind
  readonly property string hint: kind === "tray" ? (trayItem ? "enter run  ← back" : "enter open  → menu") : kind === "msg" ? "enter read  → window  d dnd"
    : kind === "clock" ? "[ ] month  t today" : kind === "vol" ? "← → level  enter mute" : "enter select"
  function live(i) { var r = rows[i]; return !!r && !r.off && !r.still && (r.k === "item" || r.k === "gauge" || r.k === "cal") }
  function firstSel() { for (var i = kind === "msg" ? 2 : kind === "net" ? 3 : 0; i < rows.length; i++) if (live(i)) return i; return -1 }
  function step(d) { for (var i = sel + d; i >= 0 && i < rows.length; i += d) if (live(i)) { sel = i; show(i); return } }
  function show(i) {
    var it = list.itemAt(i)
    if (it) flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), it.y < flick.contentY ? it.y : it.y + it.height > flick.contentY + flick.height ? it.y + it.height - flick.height : flick.contentY))
  }
  function fire(i, what) {
    var r = rows[i]
    if (!r || r.off || settling) return
    if (i !== sel || what !== "act") armed = ""
    if (r[what]) r[what]()
  }

  component T: Text {
    color: pop.pal.fg
    font.family: pop.pal.font; font.pixelSize: pop.pal.size
    textFormat: Text.PlainText
    height: pop.rh; verticalAlignment: Text.AlignVCenter
  }

  KeyboardPanel {
    id: panel
    anchorItem: pop.module
    owner: pop.module
    bar: pop.module.bar
    open: pop.shown
    gap: 0; margin: 0; padding: 0
    borderSpec: ({ color: "transparent", widths: ({ top: 0, right: 0, bottom: 0, left: 0 }), gradient: null })
    contentWidth: fittedContentWidth(pop.cols * pop.cw + pop.cw * 2)
    contentHeight: fittedContentHeight(body.implicitHeight + pop.rh * 2 + 10, 620)
    focusTarget: keys

    Rectangle {
      anchors.fill: parent
      // заливку, контур и стык с баром рисует облик окон (PopSkin.qml)
      readonly property bool fused: pop.module.popFused
      color: fused ? "transparent" : pop.pal.bg
      border { width: fused ? 0 : 1; color: pop.pal.accent }
      // верх — продолжение строки статуса
      Rectangle { visible: !parent.fused; x: 1; y: 0; width: parent.width - 2; height: 1; color: pop.pal.accent }

      PanelKeyCatcher {
        id: keys
        anchors.fill: parent
        blocked: pop.asking !== ""
        onCloseRequested: pop.close()
        onTabRequested: d => pop.step(d)
        onMoveRequested: (dx, dy) => {
          var r = pop.rows[pop.sel]
          if (r && r.k === "cal") { pop.shift(dx + dy * 7); return }
          if (dy) pop.step(dy)
          else if (r && r.adj) r.adj(dx)
          else if (dx < 0) pop.back()
          else pop.fire(pop.sel, "more")
        }
        onActivateRequested: pop.fire(pop.sel, "act")
        onTextKey: (s, mods) => {
          if (pop.kind === "clock") { if (s === "[") pop.turn(-1); else if (s === "]") pop.turn(1); else if (s === "t") pop.day = new Date() }
          else if (pop.kind === "msg" && s === "d") pop.fire(0, "act")
          else if (pop.kind === "vol" && s === "m") pop.fire(0, "act")
        }

        // заголовок: « tray ──────── 3 »
        Rectangle {
          id: headBar
          x: 1; y: 1; width: parent.width - 2; height: pop.rh
          color: pop.pal.panel
          T { x: pop.cw; width: parent.width - pop.cw * 2; elide: Text.ElideRight; text: pop.veil((pop.trayItem ? "‹ " : "") + pop.title); color: pop.pal.accent; font.bold: true }
          HoverHandler { cursorShape: pop.trayItem ? Qt.PointingHandCursor : Qt.ArrowCursor }
          TapHandler { onTapped: pop.back() }
        }

        Flickable {
          id: flick
          x: 1; y: headBar.y + headBar.height + 4
          width: parent.width - 2
          height: parent.height - pop.rh * 2 - 10
          contentHeight: body.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          interactive: contentHeight > height

          Column {
            id: body
            width: flick.width
            Repeater {
              id: list
              // число строк, а не сам массив: строки обновляются на месте и не пересоздаются под мышью
              model: pop.rows.length
              delegate: Item {
                id: row
                required property int index
                readonly property var r: pop.rows[index] || ({ k: "" })
                readonly property bool lit: index === pop.sel && pop.live(index) && r.k !== "cal"
                readonly property color ink: lit ? pop.pal.bg : r.off ? pop.pal.dim : r.c || (r.k === "text" ? pop.pal.dim : pop.pal.fg)
                width: body.width
                implicitHeight: r.k === "rule" ? 9 : r.k === "cal" ? pop.rh * 8 : r.k === "text" && !r.v ? Math.max(pop.rh, para.implicitHeight + 6) : pop.rh
                height: implicitHeight

                Rectangle { anchors.fill: parent; visible: row.lit; color: pop.pal.accent }
                Rectangle { visible: row.r.k === "rule"; x: pop.cw; width: parent.width - pop.cw * 2; y: 4; height: 1; color: pop.pal.line }

                // знак выбора, значок, подпись, значение
                Row {
                  visible: row.r.k !== "cal" && row.r.k !== "rule" && !para.visible
                  x: pop.cw
                  T { visible: text !== ""; text: row.r.k === "head" ? "── " : row.r.on === undefined ? "" : (row.r.radio ? (row.r.on ? "(*) " : "( ) ") : row.r.on ? "[x] " : "[ ] ")
                      color: row.r.k === "head" ? pop.pal.line : row.lit ? pop.pal.bg : row.r.on ? pop.pal.okay : pop.pal.dim }
                  Item {
                    visible: !!row.r.icon
                    width: pop.cw * 3; height: pop.rh
                    Image {
                      anchors.verticalCenter: parent.verticalCenter
                      width: 16; height: 16; fillMode: Image.PreserveAspectFit
                      sourceSize: Qt.size(16 * Screen.devicePixelRatio, 16 * Screen.devicePixelRatio)
                      source: row.r.icon || ""
                    }
                  }
                  T { text: row.r.k === "gauge" ? String(row.r.t || "").padEnd(14, " ").slice(0, 14) + " " : pop.veil(row.r.t || ""); color: row.r.k === "head" ? pop.pal.accent2 : row.ink }
                  T {
                    id: scale
                    readonly property int n: 24
                    readonly property int full: Math.round(Math.max(0, Math.min(1, Number(row.r.val) || 0)) * n)
                    visible: row.r.k === "gauge"
                    text: visible ? "[" + "#".repeat(full) + "-".repeat(n - full) + "]" : ""
                    color: row.ink
                  }
                  TextInput {
                    id: psk
                    visible: row.r.k === "input"
                    leftPadding: pop.cw
                    width: pop.cw * 34; height: pop.rh; verticalAlignment: TextInput.AlignVCenter
                    font.family: pop.pal.font; font.pixelSize: pop.pal.size
                    color: pop.pal.bright; selectionColor: pop.pal.accent
                    echoMode: TextInput.Password; clip: true
                    onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
                    Component.onCompleted: if (visible) forceActiveFocus()
                    Keys.onEscapePressed: pop.asking = ""
                    onAccepted: if (row.r.send) row.r.send(text)
                  }
                }
                T {
                  visible: !para.visible && text !== ""
                  anchors { right: parent.right; rightMargin: pop.cw }
                  text: row.r.k === "gauge" ? row.r.v || Math.round((Number(row.r.val) || 0) * 100) + "%" : pop.veil(row.r.v || "")
                  color: row.lit ? pop.pal.bg : row.r.k === "text" ? (row.r.c || pop.pal.fg) : pop.pal.dim
                }
                Text {
                  id: para
                  visible: row.r.k === "text" && !row.r.v
                  x: pop.cw * (1 + (row.r.pad || 0)); y: 3
                  width: parent.width - x - pop.cw
                  text: visible ? pop.veil(row.r.t || "") : ""
                  textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 12; elide: Text.ElideRight
                  color: row.ink; font.family: pop.pal.font; font.pixelSize: pop.pal.size
                }

                MouseArea {
                  id: hit
                  anchors.fill: parent
                  enabled: pop.live(row.index) && row.r.k !== "cal"
                  hoverEnabled: true
                  acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                  cursorShape: Qt.PointingHandCursor
                  property bool dragging: false
                  function ratio(x) { return (x - scale.mapToItem(row, 0, 0).x - pop.cw) / (scale.n * pop.cw) }
                  onPositionChanged: m => { if (dragging) row.r.put(Math.max(0, Math.min(1, ratio(m.x)))); else pop.sel = row.index }
                  onPressed: m => {
                    var k = row.r.put ? ratio(m.x) : -1
                    dragging = m.button === Qt.LeftButton && k >= -0.04 && k <= 1.04
                    if (dragging) row.r.put(Math.max(0, Math.min(1, k)))
                  }
                  onReleased: Qt.callLater(function() { hit.dragging = false })
                  onClicked: m => {
                    if (dragging) return
                    pop.sel = row.index
                    pop.fire(row.index, m.button === Qt.RightButton ? "more" : m.button === Qt.MiddleButton ? "mid" : "act")
                  }
                  onWheel: w => {
                    var d = w.angleDelta.y
                    if (row.r.adj) row.r.adj(d > 0 ? 1 : -1)
                    else if (row.r.wheel) row.r.wheel(d)
                    else w.accepted = false
                  }
                }

                // календарь
                Loader {
                  active: row.r.k === "cal"
                  x: (row.width - width) / 2
                  sourceComponent: Column {
                    readonly property date first: new Date(pop.day.getFullYear(), pop.day.getMonth(), 1)
                    Item {
                      width: pop.cw * 28; height: pop.rh
                      T { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.locale("en_US").toString(pop.day, "MMMM yyyy"); color: pop.pal.bright; font.bold: true }
                      Repeater {
                        model: 2
                        T {
                          id: turner
                          required property int index
                          x: index ? parent.width - width : 0; width: pop.cw * 3
                          horizontalAlignment: Text.AlignHCenter
                          text: index ? ">" : "<"; color: turnHov.hovered ? pop.pal.accent : pop.pal.dim
                          HoverHandler { id: turnHov; cursorShape: Qt.PointingHandCursor }
                          TapHandler { onTapped: pop.turn(turner.index ? 1 : -1) }
                        }
                      }
                    }
                    Grid {
                      columns: 7
                      Repeater {
                        model: 49
                        delegate: Rectangle {
                          id: cell
                          required property int index
                          readonly property bool name_: index < 7
                          readonly property date d: new Date(first.getFullYear(), first.getMonth(), 1 - (first.getDay() + 6) % 7 + index - 7)
                          readonly property bool mine: d.getMonth() === pop.day.getMonth()
                          readonly property bool picked: !name_ && pop.iso(d) === pop.iso(pop.day)
                          readonly property bool today: !name_ && pop.iso(d) === pop.iso(new Date())
                          width: pop.cw * 4; height: pop.rh
                          color: picked ? pop.pal.accent : cellHov.hovered && !name_ ? pop.pal.line : "transparent"
                          T {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: cell.name_ ? ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"][cell.index] : String(cell.d.getDate()).padStart(2, " ") + (cell.today ? "*" : "")
                            color: cell.picked ? pop.pal.bg : cell.name_ ? pop.pal.accent2 : cell.today ? pop.pal.accent : !cell.mine ? pop.pal.line : cell.index % 7 > 4 ? pop.pal.dim : pop.pal.fg
                            font.bold: cell.today
                          }
                          HoverHandler { id: cellHov }
                          TapHandler { enabled: !cell.name_; onTapped: pop.day = cell.d }
                        }
                      }
                    }
                  }
                  WheelHandler { onWheel: e => pop.turn(e.angleDelta.y > 0 ? -1 : 1) }
                }
              }
            }
          }
        }

        T {
          x: pop.cw + 1; y: parent.height - pop.rh - 2
          text: pop.hint + "  esc close"
          color: pop.pal.dim
        }
      }
    }
  }
}

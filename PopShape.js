.pragma library
// Контур «бар (остров, модуль) + окно» одной линией. Считается в осях бара: u — вдоль него, v — от края экрана в глубь;
// к нужной стороне экрана точки переводит point(). Углы трёх видов: soft — дуга, sq — прямой, px — лесенка.

function axes(e, r) {
  if (e === "bottom") return { u0: r.x, u1: r.x + r.width, v0: -(r.y + r.height), v1: -r.y }
  if (e === "left") return { u0: r.y, u1: r.y + r.height, v0: r.x, v1: r.x + r.width }
  if (e === "right") return { u0: r.y, u1: r.y + r.height, v0: -(r.x + r.width), v1: -r.x }
  return { u0: r.x, u1: r.x + r.width, v0: r.y, v1: r.y + r.height }
}
function point(e, u, v) {
  if (e === "bottom") return [u, -v]
  if (e === "left") return [v, u]
  if (e === "right") return [-v, u]
  return [u, v]
}
function n(x) { return Math.round(x * 100) / 100 }
function xy(e, p) { var q = point(e, p[0], p[1]); return n(q[0]) + " " + n(q[1]) }
function dir(a, b) { var x = b[0] - a[0], y = b[1] - a[1], l = Math.abs(x) + Math.abs(y); return l > 0 ? [x / l, y / l] : [0, 0] }

// угол v со скруглением r: из точки на входящей стороне в точку на исходящей
function corner(e, kind, prev, v, next, r) {
  if (!(r > 0.2) || kind === "sq") return "L" + xy(e, v)
  var i = dir(prev, v), o = dir(v, next)
  var a = [v[0] - i[0] * r, v[1] - i[1] * r], b = [v[0] + o[0] * r, v[1] + o[1] * r]
  if (kind === "px") {
    var s = "L" + xy(e, a), k = Math.max(1, Math.round(r / 3)), h = r / k, p = a
    for (var j = 0; j < k; j++) {
      p = [p[0] + o[0] * h, p[1] + o[1] * h]; s += "L" + xy(e, p)
      p = [p[0] + i[0] * h, p[1] + i[1] * h]; s += "L" + xy(e, p)
    }
    return s
  }
  var c = 0.5523 * r
  return "L" + xy(e, a) + "C" + xy(e, [a[0] + i[0] * c, a[1] + i[1] * c]) + " " + xy(e, [b[0] - o[0] * c, b[1] - o[1] * c]) + " " + xy(e, b)
}
// ломаная: pts — [u, v, r]; closed — замкнутая
function line(e, kind, pts, closed) {
  if (closed) {
    var m = pts.length, f = pts[0], l = pts[m - 1], mid = [(f[0] + l[0]) / 2, (f[1] + l[1]) / 2], s = "M" + xy(e, mid)
    for (var i = 0; i < m; i++) s += corner(e, kind, i ? pts[i - 1] : mid, pts[i], i < m - 1 ? pts[i + 1] : mid, pts[i][2])
    return s + "Z"
  }
  var t = "M" + xy(e, pts[0])
  for (var j = 1; j < pts.length - 1; j++) t += corner(e, kind, pts[j - 1], pts[j], pts[j + 1], pts[j][2])
  return t + "L" + xy(e, pts[pts.length - 1])
}

// h — прямоугольник, из которого растёт окно (null — окно само по себе), hr — его скругление; c — карточка;
// st: { kind, r, j, bw } — вид углов, скругление окна, радиус стыка, толщина контура.
// Возвращает: line — контур; fill — заливка целиком; neck — только стык, до карточки; patch — углы и линия контура
// у того, из чего окно растёт (закрасить: контур там размыкается).
function build(e, h, hr, c, st) {
  var C = axes(e, c), b = st.bw / 2, out = { line: "", fill: "", neck: "", patch: "" }
  var c0 = C.u0 + b, c1 = C.u1 - b, far = C.v1 - b
  var R = Math.max(0, Math.min(st.r, (c1 - c0) / 2, (far - C.v0) / 2))
  if (!h) {
    out.line = line(e, st.kind, [[c0, C.v0 + b, R], [c1, C.v0 + b, R], [c1, far, R], [c0, far, R]], true)
    out.fill = out.line
    return out
  }
  var H = axes(e, h), base = H.v1 - b, near = Math.max(C.v0 + b, base)
  // одна сторона: s = −1 — начало, 1 — конец
  function side(s) {
    var hu = s < 0 ? H.u0 + b : H.u1 - b, cu = s < 0 ? c0 : c1, d = s * (cu - hu)
    // карточка почти вровень с краем — тянем стенку к нему
    if (d < 0.5 && -d < hr + 2) return { start: [hu, base - hr], pts: [[hu, far, R]], neck: [[hu, near, 0]], corner: s, hu: hu, cu: hu }
    if (d >= 0.5) {
      var jj = Math.max(0, Math.min(st.j, d / 2, near - base)), rr = Math.min(R, d / 2)
      return { start: [hu, base - hr], pts: [[hu, near, jj], [cu, near, rr], [cu, far, R]], neck: [[hu, near, jj], [hu + s * jj, near, 0]], corner: s, hu: hu, cu: cu }
    }
    var j = Math.max(0, Math.min(st.j, -d - hr, far - base - R))
    return { start: [cu + s * j, base], pts: [[cu, base, j], [cu, far, R]], neck: [[cu, base, Math.min(j, Math.max(0, near - base))], [cu, near, 0]], corner: 0, hu: hu, cu: cu }
  }
  var lo = side(-1), hi = side(1)
  var pts = [lo.start].concat(lo.pts, hi.pts.slice().reverse(), [hi.start])
  out.line = line(e, st.kind, pts, false)
  // верх заливки — по кромке (у углов острова — от начала скругления, их закрывает patch)
  function top(q) { return q.corner ? [[q.hu, base]] : [[q.start[0], base - b - 0.5], [q.start[0], base]] }
  function body(a, z) {
    var l = top(lo).concat(a), r = top(hi).concat(z)
    var all = l.concat(r.slice().reverse()), s = "M" + xy(e, all[0])
    for (var i = 1; i < all.length; i++) s += corner(e, st.kind, all[i - 1], all[i], all[(i + 1) % all.length], all[i][2] || 0)
    return s + "Z"
  }
  out.fill = body(lo.pts, hi.pts)
  out.neck = near - base > 0.3 ? body(lo.neck, hi.neck) : ""
  // линия контура у кромки в проёме и серпики его скруглённых углов
  var p0 = lo.corner ? H.u0 + hr : lo.start[0], p1 = hi.corner ? H.u1 - hr : hi.start[0], up = H.v1 - st.bw - 0.5
  if (p1 > p0) out.patch += "M" + xy(e, [p0, up]) + "L" + xy(e, [p1, up]) + "L" + xy(e, [p1, H.v1 + 0.5]) + "L" + xy(e, [p0, H.v1 + 0.5]) + "Z"
  function sickle(s) {
    var u = s < 0 ? H.u0 + b : H.u1 - b, q = Math.max(0, hr - st.bw - 0.5), k = 0.5523 * q
    var a = [u - s * (b + 0.5), H.v1 - hr], z = [(s < 0 ? H.u0 : H.u1) - s * hr, up]
    return "M" + xy(e, [u, H.v1 - hr]) + "L" + xy(e, [u, H.v1 + 0.5]) + "L" + xy(e, [z[0], H.v1 + 0.5]) + "L" + xy(e, z)
      + "C" + xy(e, [z[0] + s * k, z[1]]) + " " + xy(e, [a[0], a[1] + k]) + " " + xy(e, a) + "Z"
  }
  if (hr > 0.5) { if (lo.corner) out.patch += sickle(-1); if (hi.corner) out.patch += sickle(1) }
  return out
}

// Куда поставить окно вдоль бара: want — начало по центру кнопки, len — длина, h — из чего растёт, over — может ли
// выступать за его края (острова и модули) или должно поместиться (сплошной и парящий бар).
function place(want, len, h0, h1, hr, st, over, size) {
  var lim = 6, a = want
  if (!over) {
    var m0 = h0 + hr + st.j + 2, m1 = h1 - hr - st.j - 2 - len
    if (m1 >= m0) return Math.round(Math.max(m0, Math.min(m1, a)))
    return Math.round((h0 + h1 - len) / 2)
  }
  a = Math.max(lim, Math.min(size - lim - len, a))
  var snap = st.r + st.j + 16
  if (Math.abs(a + len - h1) < snap) a = h1 - len
  else if (Math.abs(a - h0) < snap) a = h0
  return Math.round(Math.max(lim, Math.min(size - lim - len, a)))
}

/*
 * Saltpine Cove - World Build Map viewer
 * ---------------------------------------------------------------------------
 * Standalone, dependency-free interactive map for docs/world-map.html.
 * Reads window.WORLD_MAP_DATA (docs/world-map-data.js) and renders it to a
 * HiDPI canvas with pan/zoom, layer toggles, feature search, a build tracker,
 * and a locally-persisted Studio checklist.
 */
(function () {
  'use strict';

  var DATA = window.WORLD_MAP_DATA;
  if (!DATA) {
    var stageEl = document.getElementById('map-stage');
    if (stageEl) {
      var err = document.createElement('div');
      err.className = 'map-error';
      err.textContent = 'Map data could not be loaded. Check that docs/world-map-data.js sits next to this page.';
      stageEl.appendChild(err);
    }
    return;
  }

  /* ====================================================================== *
   * Constants & tiny helpers
   * ====================================================================== */

  var TAU = Math.PI * 2;
  var UI_FONT = '"Segoe UI", system-ui, -apple-system, "Helvetica Neue", Arial, sans-serif';
  var DISPLAY_FONT = 'Georgia, "Times New Roman", Times, serif';
  var MONO_FONT = 'Consolas, "SFMono-Regular", Menlo, Monaco, "Courier New", monospace';

  var META = DATA.meta || {};
  var BOUNDS = META.bounds || { minX: -720, maxX: 720, minZ: -720, maxZ: 720 };
  var EXTENT = typeof META.extent === 'number' ? META.extent : 680;
  var BASEPLATE = typeof META.baseplate === 'number' ? META.baseplate : 1400;
  var SHORE_Z = typeof META.coastShoreZ === 'number' ? META.coastShoreZ : -95;
  var WATER_Z = typeof META.waterEdgeZ === 'number' ? META.waterEdgeZ : -163;
  var BOUNDS_W = BOUNDS.maxX - BOUNDS.minX;
  var BOUNDS_H = BOUNDS.maxZ - BOUNDS.minZ;

  function $(sel, root) { return (root || document).querySelector(sel); }
  function clear(node) { while (node && node.firstChild) node.removeChild(node.firstChild); }
  function el(tag, cls, text) {
    var n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text != null) n.textContent = text;
    return n;
  }
  function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }
  function pad2(n) { return n < 10 ? '0' + n : String(n); }
  function fmt(n) { return String(Math.round(n)); }
  function svgNum(n) { return Math.round(n * 100) / 100; }

  function parseHex(hex) {
    if (!hex || hex.charAt(0) !== '#') return null;
    var h = hex.slice(1);
    if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
    if (h.length !== 6) return null;
    var n = parseInt(h, 16);
    if (isNaN(n)) return null;
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
  }

  function rgba(hex, a) {
    var c = parseHex(hex);
    if (!c) return hex;
    return 'rgba(' + c[0] + ',' + c[1] + ',' + c[2] + ',' + a + ')';
  }

  function shade(hex, amt) {
    var c = parseHex(hex);
    if (!c) return hex;
    var target = amt < 0 ? 0 : 255;
    var p = Math.abs(amt);
    return 'rgb(' + c.map(function (v) {
      return Math.round(v + (target - v) * p);
    }).join(',') + ')';
  }

  function hashString(str) {
    var h = 2166136261;
    for (var i = 0; i < str.length; i++) {
      h ^= str.charCodeAt(i);
      h = Math.imul(h, 16777619);
    }
    return h >>> 0;
  }

  function mulberry32(a) {
    return function () {
      a |= 0;
      a = (a + 0x6D2B79F5) | 0;
      var t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  function pointInRect(r, x, z, pad) {
    pad = pad || 0;
    return x >= r.minX - pad && x <= r.maxX + pad && z >= r.minZ - pad && z <= r.maxZ + pad;
  }

  function rectsOverlap(a, b, gap) {
    gap = gap || 0;
    return a.x < b.x + b.w + gap && a.x + a.w + gap > b.x &&
      a.y < b.y + b.h + gap && a.y + a.h + gap > b.y;
  }

  /* ====================================================================== *
   * Feature model
   * ====================================================================== */

  var features = [];
  var featureById = {};
  var layerById = {};
  var layerOrder = {};

  (DATA.layers || []).forEach(function (l, i) {
    layerById[l.id] = l;
    layerOrder[l.id] = i;
  });

  function addFeature(type, data, layer) {
    if (!data || !data.id || featureById[data.id]) return;
    var f = {
      id: data.id,
      type: type,
      data: data,
      layer: layer || null,
      name: data.name || (data.label && data.label.text) || data.id,
      kind: data.kind || type,
      status: data.status || null,
      summary: data.summary || '',
      details: Array.isArray(data.details) ? data.details : []
    };
    features.push(f);
    featureById[f.id] = f;
  }

  (DATA.areas || []).forEach(function (a) { addFeature('area', a, a.layer); });
  (DATA.paths || []).forEach(function (p) { addFeature('path', p, p.layer); });
  (DATA.peaks || []).forEach(function (p) { addFeature('peak', p, 'mountains'); });
  (DATA.exclusions || []).forEach(function (e) { addFeature('exclusion', e, 'planning'); });
  (DATA.oceanBarriers || []).forEach(function (b) { addFeature('barrier', b, 'expansion'); });
  (DATA.markers || []).forEach(function (m) { addFeature('marker', m, m.layer); });

  function layerColor(id) { return layerById[id] ? layerById[id].color : '#8fa383'; }
  function layerLabel(id) { return layerById[id] ? layerById[id].label : (id || 'feature'); }
  function statusColor(status) {
    var s = status && DATA.statusColors && DATA.statusColors[status];
    return s ? s.color : '#7b877d';
  }
  function statusLabel(status) {
    var s = status && DATA.statusColors && DATA.statusColors[status];
    return s ? s.label : (status || '');
  }
  function statusSoft(status) {
    var s = status && DATA.statusColors && DATA.statusColors[status];
    return s ? s.soft : '#f0ece0';
  }

  function rootLayerIndex(id) { return typeof layerOrder[id] === 'number' ? layerOrder[id] : -1; }

  function areaBBox(a) {
    if (a.shape === 'rect' && a.rect) return { minX: a.rect.minX, maxX: a.rect.maxX, minZ: a.rect.minZ, maxZ: a.rect.maxZ };
    if (a.shape === 'circle' && a.circle) {
      var r = a.circle.r || 0;
      return { minX: a.circle.cx - r, maxX: a.circle.cx + r, minZ: a.circle.cz - r, maxZ: a.circle.cz + r };
    }
    if (a.shape === 'polygon' && a.points && a.points.length) {
      var minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
      a.points.forEach(function (p) {
        if (p[0] < minX) minX = p[0];
        if (p[0] > maxX) maxX = p[0];
        if (p[1] < minZ) minZ = p[1];
        if (p[1] > maxZ) maxZ = p[1];
      });
      return { minX: minX, maxX: maxX, minZ: minZ, maxZ: maxZ };
    }
    return { minX: 0, maxX: 0, minZ: 0, maxZ: 0 };
  }

  function polygonCentroid(points) {
    var x = 0, z = 0;
    points.forEach(function (p) { x += p[0]; z += p[1]; });
    return { x: x / points.length, z: z / points.length };
  }

  function areaCenter(a) {
    if (a.label && typeof a.label.x === 'number' && typeof a.label.z === 'number') {
      return { x: a.label.x, z: a.label.z };
    }
    var b = areaBBox(a);
    if (a.shape === 'polygon' && a.points && a.points.length) return polygonCentroid(a.points);
    return { x: (b.minX + b.maxX) / 2, z: (b.minZ + b.maxZ) / 2 };
  }

  function pointInArea(a, x, z) {
    if (a.shape === 'rect' && a.rect) return pointInRect(a.rect, x, z);
    if (a.shape === 'circle' && a.circle) {
      var dx = x - a.circle.cx, dz = z - a.circle.cz;
      return dx * dx + dz * dz <= a.circle.r * a.circle.r;
    }
    if (a.shape === 'polygon' && a.points) {
      var pts = a.points;
      var inside = false;
      for (var i = 0, j = pts.length - 1; i < pts.length; j = i++) {
        var xi = pts[i][0], zi = pts[i][1], xj = pts[j][0], zj = pts[j][1];
        if (((zi > z) !== (zj > z)) && (x < (xj - xi) * (z - zi) / (zj - zi) + xi)) inside = !inside;
      }
      return inside;
    }
    return false;
  }

  function polylineBBox(points) {
    var minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
    (points || []).forEach(function (p) {
      minX = Math.min(minX, p[0]); maxX = Math.max(maxX, p[0]);
      minZ = Math.min(minZ, p[1]); maxZ = Math.max(maxZ, p[1]);
    });
    if (!isFinite(minX)) return { minX: 0, maxX: 0, minZ: 0, maxZ: 0 };
    return { minX: minX, maxX: maxX, minZ: minZ, maxZ: maxZ };
  }

  function polylineMid(points) {
    if (!points || !points.length) return { x: 0, z: 0 };
    if (points.length === 1) return { x: points[0][0], z: points[0][1] };
    var total = 0, lengths = [];
    for (var i = 1; i < points.length; i++) {
      var l = Math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]);
      lengths.push(l);
      total += l;
    }
    var target = total / 2, acc = 0;
    for (var k = 0; k < lengths.length; k++) {
      if (acc + lengths[k] >= target) {
        var t = lengths[k] ? (target - acc) / lengths[k] : 0;
        var p0 = points[k], p1 = points[k + 1];
        return { x: p0[0] + (p1[0] - p0[0]) * t, z: p0[1] + (p1[1] - p0[1]) * t };
      }
      acc += lengths[k];
    }
    var last = points[points.length - 1];
    return { x: last[0], z: last[1] };
  }

  function featurePoint(f) {
    var d = f.data;
    if (f.type === 'area' || f.type === 'exclusion') {
      if (f.type === 'exclusion') {
        return { x: (d.rect.minX + d.rect.maxX) / 2, z: (d.rect.minZ + d.rect.maxZ) / 2 };
      }
      return areaCenter(d);
    }
    if (f.type === 'peak' || f.type === 'marker') return { x: d.x, z: d.z };
    if (f.type === 'path' || f.type === 'barrier') return polylineMid(d.points);
    return { x: 0, z: 0 };
  }

  function featureSpan(f) {
    var d = f.data, b;
    if (f.type === 'area') {
      b = areaBBox(d);
      return { x: (b.minX + b.maxX) / 2, z: (b.minZ + b.maxZ) / 2, w: b.maxX - b.minX, h: b.maxZ - b.minZ };
    }
    if (f.type === 'exclusion') {
      b = d.rect;
      return { x: (b.minX + b.maxX) / 2, z: (b.minZ + b.maxZ) / 2, w: b.maxX - b.minX, h: b.maxZ - b.minZ };
    }
    if (f.type === 'peak') {
      return { x: d.x, z: d.z, w: d.width || 40, h: d.depth || 30 };
    }
    if (f.type === 'marker') {
      return { x: d.x, z: d.z, w: 0, h: 0 };
    }
    if (f.type === 'path' || f.type === 'barrier') {
      b = polylineBBox(d.points);
      return { x: (b.minX + b.maxX) / 2, z: (b.minZ + b.maxZ) / 2, w: b.maxX - b.minX, h: b.maxZ - b.minZ };
    }
    return { x: 0, z: 0, w: 0, h: 0 };
  }

  function featureSearchText(f) {
    if (f._search) return f._search;
    var parts = [f.id, f.name, f.kind, f.layer, layerLabel(f.layer), f.summary].concat(f.details);
    if (f.data.label) parts.push(f.data.label.text, f.data.label.sub);
    if (f.data.destination) {
      var dest = f.data.destination;
      parts.push(dest.id, dest.Icon, dest.DisplayName, dest.Subtitle, dest.Order);
    }
    if (f.data.rect) parts.push('rect');
    f._search = parts.filter(Boolean).join(' ').toLowerCase();
    return f._search;
  }

  /* ====================================================================== *
   * State & persistence
   * ====================================================================== */

  var STORE_KEY = 'saltpine-world-map-v1';
  var CHECKS_KEY = 'saltpine-world-map-checks-v1';

  var state = {
    layers: {},
    selectedId: null,
    hoverId: null,
    search: '',
    tab: 'explore',
    checks: [],
    expanded: {}
  };

  (DATA.layers || []).forEach(function (l) { state.layers[l.id] = !!l.default; });

  (function loadSavedState() {
    try {
      var raw = localStorage.getItem(STORE_KEY);
      if (raw) {
        var saved = JSON.parse(raw);
        if (saved && saved.v === 1 && saved.layers) {
          (DATA.layers || []).forEach(function (l) {
            if (typeof saved.layers[l.id] === 'boolean') state.layers[l.id] = saved.layers[l.id];
          });
        }
      }
    } catch (e) { /* file:// storage can be blocked */ }

    try {
      var rawChecks = localStorage.getItem(CHECKS_KEY);
      if (rawChecks) {
        var c = JSON.parse(rawChecks);
        if (c && c.v === 1 && Array.isArray(c.checked)) state.checks = c.checked;
      }
    } catch (e) { /* ignore */ }
  })();

  var checkTotal = (DATA.build && Array.isArray(DATA.build.studioChecks)) ? DATA.build.studioChecks.length : 0;
  while (state.checks.length < checkTotal) state.checks.push(false);
  state.checks.length = checkTotal;

  function saveLayers() {
    try { localStorage.setItem(STORE_KEY, JSON.stringify({ v: 1, layers: state.layers })); } catch (e) { /* ignore */ }
  }
  function saveChecks() {
    try { localStorage.setItem(CHECKS_KEY, JSON.stringify({ v: 1, checked: state.checks })); } catch (e) { /* ignore */ }
  }

  function layerOn(id) { return !!state.layers[id]; }

  /* ====================================================================== *
   * View / canvas
   * ====================================================================== */

  var stage = $('#map-stage');
  var canvas = $('#world-map');
  var ctx = canvas ? canvas.getContext('2d') : null;
  var tooltipEl = $('#map-tooltip');
  var coordsEl = $('#map-coords');
  var zoomReadout = $('#zoom-readout');

  var view = { cx: 0, cz: 0, scale: 1, fit: 1 };
  var cssW = 0, cssH = 0, dpr = 1;
  var initialized = false;
  var rafId = 0;
  var lastPointer = null;
  var labels = [];
  var treeCache = {};
  var peaksSorted = [];
  var markersSorted = [];

  function computeFit() {
    var pad = cssW < 640 ? 18 : 34;
    var w = Math.max(1, cssW - pad * 2);
    var h = Math.max(1, cssH - pad * 2);
    return Math.min(w / BOUNDS_W, h / BOUNDS_H);
  }

  function clampView() {
    view.scale = clamp(view.scale, view.fit * 0.8, view.fit * 12);
    view.cx = clamp(view.cx, BOUNDS.minX, BOUNDS.maxX);
    view.cz = clamp(view.cz, BOUNDS.minZ, BOUNDS.maxZ);
  }

  function sx(x) { return (x - view.cx) * view.scale + cssW / 2; }
  function sy(z) { return (z - view.cz) * view.scale + cssH / 2; }
  function screenToWorld(px, py) {
    return { x: (px - cssW / 2) / view.scale + view.cx, z: (py - cssH / 2) / view.scale + view.cz };
  }

  function inView(x, y, margin) {
    margin = margin || 0;
    return x >= -margin && x <= cssW + margin && y >= -margin && y <= cssH + margin;
  }

  function updateZoomReadout() {
    if (!zoomReadout) return;
    var pct = view.fit ? (view.scale / view.fit) * 100 : 100;
    zoomReadout.textContent = Math.round(pct) + '%';
  }

  function requestRender() {
    if (rafId) return;
    rafId = requestAnimationFrame(function () { rafId = 0; drawMap(); });
  }

  function resizeCanvas() {
    if (!stage || !canvas || !ctx) return;
    var rect = stage.getBoundingClientRect();
    cssW = Math.max(1, Math.round(rect.width));
    cssH = Math.max(1, Math.round(rect.height));
    dpr = Math.min(window.devicePixelRatio || 1, 2.5);
    canvas.width = Math.round(cssW * dpr);
    canvas.height = Math.round(cssH * dpr);
    var oldFit = view.fit;
    view.fit = computeFit();
    if (!initialized) {
      view.scale = view.fit;
      view.cx = 0;
      view.cz = 0;
      initialized = true;
    } else {
      var z = oldFit > 0 ? view.scale / oldFit : 1;
      view.scale = view.fit * z;
    }
    clampView();
    updateZoomReadout();
    requestRender();
  }

  /* ====================================================================== *
   * Main draw
   * ====================================================================== */

  function drawMap() {
    if (!ctx || !cssW || !cssH) return;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, cssW, cssH);
    labels = [];

    drawBase();
    drawGrid();

    (DATA.areas || []).forEach(function (a) {
      if (layerOn(a.layer)) drawArea(a);
    });

    (DATA.paths || []).forEach(function (p) {
      if (layerOn(p.layer)) drawPath(p);
    });

    if (layerOn('mountains')) peaksSorted.forEach(drawPeak);

    if (layerOn('planning')) (DATA.exclusions || []).forEach(drawExclusion);

    if (layerOn('expansion')) {
      (DATA.oceanBarriers || []).forEach(drawBarrier);
      drawPierGap();
    }

    drawMarkers();
    drawSelection();
    drawHover();
    flushLabels();
    drawCompass();
    drawScaleBar();
  }

  /* ====================================================================== *
   * Base terrain
   * ====================================================================== */

  var oceanWaves = (function () {
    var rng = mulberry32(90210);
    var arr = [];
    for (var i = 0; i < 300; i++) {
      arr.push({
        x: -700 + rng() * 1400,
        z: -700 + rng() * 605,
        r: 4 + rng() * 11,
        a: 0.06 + rng() * 0.15
      });
    }
    return arr;
  })();

  var landSpecks = (function () {
    var rng = mulberry32(44117);
    var arr = [];
    for (var i = 0; i < 1500; i++) {
      arr.push({
        x: -EXTENT + rng() * EXTENT * 2,
        z: SHORE_Z + rng() * (680 - SHORE_Z),
        r: 0.6 + rng() * 1.4,
        a: 0.04 + rng() * 0.09
      });
    }
    return arr;
  })();

  function drawBase() {
    var halfPlate = BASEPLATE / 2;
    ctx.fillStyle = '#f7f1e2';
    ctx.fillRect(0, 0, cssW, cssH);

    var left = sx(-halfPlate), right = sx(halfPlate);
    var top = sy(-halfPlate), shoreY = sy(SHORE_Z);

    // Ocean body: deep at the map edge, bright shelf near the coast.
    var g = ctx.createLinearGradient(0, top, 0, shoreY);
    g.addColorStop(0, '#285d67');
    g.addColorStop(0.35, '#34747b');
    g.addColorStop(0.68, '#4f9196');
    g.addColorStop(0.88, '#7eb6b0');
    g.addColorStop(1, '#aed3c7');
    ctx.fillStyle = g;
    ctx.fillRect(left, top, right - left, shoreY - top);

    ctx.save();
    ctx.beginPath();
    ctx.rect(left, top, right - left, shoreY - top);
    ctx.clip();

    // Shelf bands.
    var bands = [-700, -610, -500, -390, -285, -205, SHORE_Z];
    for (var i = 0; i < bands.length - 1; i++) {
      var z0 = bands[i], z1 = bands[i + 1];
      ctx.fillStyle = i % 2 ? 'rgba(255,255,255,0.035)' : 'rgba(9,52,62,0.035)';
      ctx.fillRect(left, sy(z0), right - left, (z1 - z0) * view.scale);
      ctx.strokeStyle = 'rgba(255,255,255,0.10)';
      ctx.lineWidth = 1;
      ctx.setLineDash([4, 7]);
      ctx.beginPath();
      ctx.moveTo(left, sy(z1));
      ctx.lineTo(right, sy(z1));
      ctx.stroke();
      ctx.setLineDash([]);
    }

    // Stylised waves.
    ctx.lineWidth = 1.1;
    ctx.lineCap = 'round';
    for (var w = 0; w < oceanWaves.length; w++) {
      var wv = oceanWaves[w];
      var wx = sx(wv.x), wy = sy(wv.z);
      if (!inView(wx, wy, 20)) continue;
      var wr = Math.max(2, wv.r * view.scale);
      ctx.strokeStyle = 'rgba(255,253,244,' + wv.a + ')';
      ctx.beginPath();
      ctx.moveTo(wx - wr, wy);
      ctx.quadraticCurveTo(wx - wr / 2, wy - wr * 0.45, wx, wy);
      ctx.quadraticCurveTo(wx + wr / 2, wy + wr * 0.45, wx + wr, wy);
      ctx.stroke();
    }
    ctx.restore();

    // Land mass.
    var landX0 = sx(-EXTENT), landX1 = sx(EXTENT);
    var landY0 = sy(SHORE_Z), landY1 = sy(EXTENT);
    var lg = ctx.createLinearGradient(0, landY0, 0, landY1);
    lg.addColorStop(0, '#e7ebd3');
    lg.addColorStop(0.45, '#dfe5c8');
    lg.addColorStop(1, '#d5dec0');
    ctx.fillStyle = lg;
    ctx.fillRect(landX0, landY0, landX1 - landX0, landY1 - landY0);

    // Land texture specks.
    for (var s = 0; s < landSpecks.length; s++) {
      var sp = landSpecks[s];
      var px = sx(sp.x), py = sy(sp.z);
      if (!inView(px, py, 4)) continue;
      ctx.fillStyle = 'rgba(78,98,68,' + sp.a + ')';
      ctx.beginPath();
      ctx.arc(px, py, Math.max(0.5, sp.r * view.scale), 0, TAU);
      ctx.fill();
    }

    // Coast edge where terrain meets the sea.
    ctx.strokeStyle = 'rgba(124,144,110,0.55)';
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.moveTo(landX0, landY0);
    ctx.lineTo(landX1, landY0);
    ctx.stroke();
    ctx.strokeStyle = 'rgba(255,253,244,0.5)';
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(landX0, landY0 + 1.5);
    ctx.lineTo(landX1, landY0 + 1.5);
    ctx.stroke();

    // Shoreline foam at the beach waterline.
    drawFoam(WATER_Z, -EXTENT, EXTENT, 0.42);

    // Baseplate edge (dashed) and terrain extent guides.
    ctx.save();
    ctx.strokeStyle = 'rgba(94,110,90,0.34)';
    ctx.lineWidth = 1;
    ctx.setLineDash([5, 5]);
    ctx.strokeRect(sx(-halfPlate), sy(-halfPlate), halfPlate * 2 * view.scale, halfPlate * 2 * view.scale);
    ctx.restore();

    ctx.save();
    ctx.strokeStyle = 'rgba(94,110,90,0.18)';
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(sx(-EXTENT), sy(SHORE_Z));
    ctx.lineTo(sx(-EXTENT), sy(EXTENT));
    ctx.lineTo(sx(EXTENT), sy(EXTENT));
    ctx.lineTo(sx(EXTENT), sy(SHORE_Z));
    ctx.stroke();
    ctx.restore();
  }

  function drawFoam(z, x0, x1, alpha) {
    var y = sy(z);
    if (y < -30 || y > cssH + 30) return;
    ctx.save();
    ctx.strokeStyle = 'rgba(255,253,244,' + alpha + ')';
    ctx.lineWidth = Math.max(1, 1.5 * Math.sqrt(Math.max(0.2, view.scale / view.fit)));
    ctx.lineCap = 'round';
    ctx.beginPath();
    var step = 22;
    for (var x = x0; x < x1; x += step) {
      var ax = sx(x), bx = sx(x + step);
      if (bx < -20 || ax > cssW + 20) continue;
      var mid = (ax + bx) / 2;
      ctx.moveTo(ax, y);
      ctx.quadraticCurveTo(mid, y - Math.max(2, 4 * view.scale), bx, y);
    }
    ctx.stroke();
    ctx.restore();
  }

  function drawGrid() {
    var zf = view.fit ? view.scale / view.fit : 1;
    if (zf < 1.35) return;
    var step = zf >= 4 ? 50 : 100;
    ctx.save();
    ctx.strokeStyle = 'rgba(36,58,50,0.055)';
    ctx.lineWidth = 1;
    var x, z;
    for (x = Math.ceil(BOUNDS.minX / step) * step; x <= BOUNDS.maxX; x += step) {
      var px = sx(x);
      if (px < 0 || px > cssW) continue;
      ctx.beginPath();
      ctx.moveTo(px, Math.max(0, sy(BOUNDS.minZ)));
      ctx.lineTo(px, Math.min(cssH, sy(BOUNDS.maxZ)));
      ctx.stroke();
    }
    for (z = Math.ceil(BOUNDS.minZ / step) * step; z <= BOUNDS.maxZ; z += step) {
      var py = sy(z);
      if (py < 0 || py > cssH) continue;
      ctx.beginPath();
      ctx.moveTo(Math.max(0, sx(BOUNDS.minX)), py);
      ctx.lineTo(Math.min(cssW, sx(BOUNDS.maxX)), py);
      ctx.stroke();
    }

    if (zf >= 2.3) {
      ctx.font = '9px ' + MONO_FONT;
      ctx.fillStyle = 'rgba(75,95,85,0.6)';
      ctx.textAlign = 'left';
      ctx.textBaseline = 'top';
      for (x = Math.ceil(BOUNDS.minX / step) * step; x <= BOUNDS.maxX; x += step) {
        var tx = sx(x);
        if (tx < 18 || tx > cssW - 18) continue;
        ctx.fillText(String(x), tx + 2, 3);
      }
      for (z = Math.ceil(BOUNDS.minZ / step) * step; z <= BOUNDS.maxZ; z += step) {
        var tz = sy(z);
        if (tz < 14 || tz > cssH - 14) continue;
        ctx.fillText(String(z), 4, tz + 2);
      }
    }
    ctx.restore();
  }

  /* ====================================================================== *
   * Generic canvas helpers
   * ====================================================================== */

  function roundRectPath(x, y, w, h, r) {
    r = Math.max(0, Math.min(r, Math.abs(w) / 2, Math.abs(h) / 2));
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.lineTo(x + w - r, y);
    ctx.quadraticCurveTo(x + w, y, x + w, y + r);
    ctx.lineTo(x + w, y + h - r);
    ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
    ctx.lineTo(x + r, y + h);
    ctx.quadraticCurveTo(x, y + h, x, y + h - r);
    ctx.lineTo(x, y + r);
    ctx.quadraticCurveTo(x, y, x + r, y);
    ctx.closePath();
  }

  function traceScreenPoints(pts) {
    ctx.beginPath();
    for (var i = 0; i < pts.length; i++) {
      if (i === 0) ctx.moveTo(pts[i][0], pts[i][1]);
      else ctx.lineTo(pts[i][0], pts[i][1]);
    }
  }

  function detailStroke(a, fallback) {
    return a.stroke && a.stroke !== 'none' ? a.stroke : fallback;
  }

  function traceArea(a) {
    if (a.shape === 'rect' && a.rect) {
      var r = a.rect;
      var x = sx(r.minX), y = sy(r.minZ);
      var w = (r.maxX - r.minX) * view.scale, h = (r.maxZ - r.minZ) * view.scale;
      var radius = Math.min(12, 2.5 + 3.5 * view.scale);
      if (a.kind === 'lot') radius = Math.min(8, 2 + 2 * view.scale);
      roundRectPath(x, y, w, h, radius);
    } else if (a.shape === 'polygon' && a.points) {
      ctx.beginPath();
      a.points.forEach(function (p, i) {
        if (i === 0) ctx.moveTo(sx(p[0]), sy(p[1]));
        else ctx.lineTo(sx(p[0]), sy(p[1]));
      });
      ctx.closePath();
    } else if (a.shape === 'circle' && a.circle) {
      ctx.beginPath();
      ctx.arc(sx(a.circle.cx), sy(a.circle.cz), Math.max(0.5, a.circle.r * view.scale), 0, TAU);
    } else {
      ctx.beginPath();
      ctx.rect(0, 0, 0, 0);
    }
  }

  function drawWipOverlay(a) {
    var st = a.status;
    if (st !== 'wip' && st !== 'planned') return;
    var color = statusColor(st);
    if (a.pattern !== 'forest' && a.kind !== 'ridge') {
      ctx.save();
      traceArea(a);
      ctx.clip();
      var b = areaBBox(a);
      var x0 = sx(b.minX), y0 = sy(b.minZ), x1 = sx(b.maxX), y1 = sy(b.maxZ);
      ctx.strokeStyle = rgba(color, 0.13);
      ctx.lineWidth = 1;
      var span = (y1 - y0) + (x1 - x0);
      for (var d = -span; d < x1 - x0 + span; d += 16) {
        ctx.beginPath();
        ctx.moveTo(x0 + d, y1);
        ctx.lineTo(x0 + d + (y1 - y0), y0);
        ctx.stroke();
      }
      ctx.restore();
    }
    ctx.save();
    traceArea(a);
    ctx.setLineDash([7, 5]);
    ctx.strokeStyle = rgba(color, 0.62);
    ctx.lineWidth = 1.3;
    ctx.stroke();
    ctx.restore();
  }

  /* ====================================================================== *
   * Areas
   * ====================================================================== */

  function drawArea(a) {
    if (a.pattern === 'forest') drawForest(a);
    else if (a.kind === 'ridge') drawRidge(a);
    else if (a.kind === 'pier') drawPier(a);
    else if (a.kind === 'orchard') drawOrchard(a);
    else if (a.kind === 'lot') drawLot(a);
    else if (a.kind === 'beach') drawBeach(a);
    else if (a.kind === 'clearing') drawClearing(a);
    else drawGenericArea(a);

    drawWipOverlay(a);
    queueAreaLabel(a);
  }

  function drawGenericArea(a) {
    traceArea(a);
    var alpha = a.kind === 'district' ? 0.72 : a.kind === 'plaza' ? 0.86 : a.kind === 'land-zone' ? 0.8 : 0.82;
    if (a.fill) {
      ctx.fillStyle = rgba(a.fill, alpha);
      ctx.fill();
    }
    if (a.stroke && a.stroke !== 'none') {
      ctx.strokeStyle = a.stroke;
      ctx.lineWidth = 1.2;
      ctx.stroke();
    }
    if (a.kind === 'district' || a.kind === 'plaza') {
      ctx.save();
      traceArea(a);
      ctx.clip();
      ctx.strokeStyle = rgba(a.stroke || '#8b9a72', 0.22);
      ctx.lineWidth = 1;
      ctx.setLineDash([3, 5]);
      var b = areaBBox(a);
      ctx.strokeRect(sx(b.minX) + 5, sy(b.minZ) + 5, (b.maxX - b.minX) * view.scale - 10, (b.maxZ - b.minZ) * view.scale - 10);
      ctx.restore();
    }
  }

  function drawLot(a) {
    traceArea(a);
    ctx.fillStyle = rgba(a.fill || '#f6efdc', 0.94);
    ctx.fill();
    if (a.stroke !== 'none') {
      ctx.strokeStyle = a.stroke || '#a99a7a';
      ctx.lineWidth = 1.1;
      ctx.stroke();
    }

    var r = a.rect;
    if (r) {
      var inset = 12 * view.scale;
      var x = sx(r.minX) + inset, y = sy(r.minZ) + inset;
      var w = (r.maxX - r.minX) * view.scale - inset * 2;
      var h = (r.maxZ - r.minZ) * view.scale - inset * 2;
      if (w > 6 && h > 6) {
        roundRectPath(x, y, w, h, 3);
        ctx.setLineDash([3, 4]);
        ctx.strokeStyle = rgba(detailStroke(a, '#a99a7a'), 0.45);
        ctx.lineWidth = 1;
        ctx.stroke();
        ctx.setLineDash([]);
      }
    }
  }

  function drawOrchard(a) {
    traceArea(a);
    ctx.fillStyle = rgba(a.fill || '#dbe6b2', 0.86);
    ctx.fill();
    if (a.stroke !== 'none') {
      ctx.strokeStyle = a.stroke || '#7e9759';
      ctx.lineWidth = 1.2;
      ctx.stroke();
    }

    var b = areaBBox(a);
    var cols = 4, rows = 3;
    var padX = (b.maxX - b.minX) * 0.16;
    var padZ = (b.maxZ - b.minZ) * 0.18;
    var colors = ['#cf8f8f', '#98ad7b', '#c7a46a'];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        var wx = b.minX + padX + (c + 0.5) * ((b.maxX - b.minX) - padX * 2) / cols;
        var wz = b.minZ + padZ + (r + 0.5) * ((b.maxZ - b.minZ) - padZ * 2) / rows;
        var px = sx(wx), py = sy(wz);
        var rad = Math.max(1.2, 3.2 * view.scale);
        ctx.fillStyle = colors[(r + c) % colors.length];
        ctx.globalAlpha = 0.85;
        ctx.beginPath();
        ctx.arc(px, py, rad, 0, TAU);
        ctx.fill();
        ctx.globalAlpha = 1;
      }
    }
  }

  function drawPier(a) {
    var r = a.rect;
    if (!r) return;
    var x = sx(r.minX), y = sy(r.minZ);
    var w = (r.maxX - r.minX) * view.scale;
    var h = (r.maxZ - r.minZ) * view.scale;
    roundRectPath(x, y, w, h, Math.min(3, Math.max(1, w * 0.18)));
    ctx.fillStyle = a.fill || '#b98a5a';
    ctx.fill();
    var pStroke = detailStroke(a, shade(a.fill || '#b98a5a', -0.24));
    if (a.stroke !== 'none') {
      ctx.strokeStyle = a.stroke || '#76533a';
      ctx.lineWidth = 1.1;
      ctx.stroke();
    }

    ctx.save();
    roundRectPath(x, y, w, h, Math.min(3, Math.max(1, w * 0.18)));
    ctx.clip();
    ctx.strokeStyle = rgba(pStroke, 0.38);
    ctx.lineWidth = 1;
    for (var z = r.minZ + 5; z < r.maxZ; z += 7) {
      var yy = sy(z);
      ctx.beginPath();
      ctx.moveTo(x, yy);
      ctx.lineTo(x + w, yy);
      ctx.stroke();
    }
    ctx.fillStyle = 'rgba(248,232,202,0.22)';
    ctx.fillRect(x + w * 0.28, y, w * 0.44, h);
    ctx.restore();

    ctx.strokeStyle = rgba(pStroke, 0.9);
    ctx.lineWidth = Math.max(1, 1.2 * view.scale);
    ctx.beginPath();
    ctx.moveTo(x + 1, y);
    ctx.lineTo(x + 1, y + h);
    ctx.moveTo(x + w - 1, y);
    ctx.lineTo(x + w - 1, y + h);
    ctx.stroke();

    ctx.fillStyle = 'rgba(255,235,180,0.9)';
    for (var lz = r.minZ + 8; lz < r.maxZ; lz += 16) {
      var ly = sy(lz);
      ctx.beginPath();
      ctx.arc(x + 1, ly, Math.max(1, 1.8 * view.scale), 0, TAU);
      ctx.arc(x + w - 1, ly, Math.max(1, 1.8 * view.scale), 0, TAU);
      ctx.fill();
    }
  }

  function drawBeach(a) {
    traceArea(a);
    ctx.fillStyle = rgba(a.fill || '#f2dfb2', 0.96);
    ctx.fill();

    var b = areaBBox(a);
    ctx.save();
    traceArea(a);
    ctx.clip();

    var rng = mulberry32(hashString(a.id));
    for (var i = 0; i < 110; i++) {
      var wx = b.minX + rng() * (b.maxX - b.minX);
      var wz = b.minZ + rng() * (b.maxZ - b.minZ);
      var px = sx(wx), py = sy(wz);
      if (!inView(px, py, 4)) continue;
      ctx.fillStyle = i % 3 === 0 ? 'rgba(255,250,232,0.5)' : 'rgba(170,136,88,0.18)';
      ctx.beginPath();
      ctx.arc(px, py, Math.max(0.6, (0.7 + rng() * 1.3) * view.scale), 0, TAU);
      ctx.fill();
    }

    var wetY0 = sy(WATER_Z), wetY1 = sy(WATER_Z + 9);
    var wg = ctx.createLinearGradient(0, wetY0, 0, wetY1);
    wg.addColorStop(0, 'rgba(186,150,99,0.34)');
    wg.addColorStop(1, 'rgba(186,150,99,0)');
    ctx.fillStyle = wg;
    ctx.fillRect(sx(b.minX), wetY0, (b.maxX - b.minX) * view.scale, wetY1 - wetY0);

    drawFoam(WATER_Z, b.minX, b.maxX, 0.9);
    drawFoam(WATER_Z + 2.2, b.minX + 8, b.maxX - 8, 0.35);
    ctx.restore();

    traceArea(a);
    if (a.stroke !== 'none') {
      ctx.strokeStyle = a.stroke || '#c8a56c';
      ctx.lineWidth = 1.1;
      ctx.stroke();
    }
  }

  function drawClearing(a) {
    traceArea(a);
    ctx.fillStyle = rgba(a.fill || '#e7dfc1', 0.94);
    ctx.fill();
    if (a.stroke !== 'none') {
      ctx.strokeStyle = a.stroke || '#a9a27e';
      ctx.lineWidth = 1.2;
      ctx.setLineDash([5, 4]);
      ctx.stroke();
      ctx.setLineDash([]);
    }

    if (a.circle) {
      var cx = sx(a.circle.cx), cy = sy(a.circle.cz);
      var r = a.circle.r * view.scale;
      ctx.strokeStyle = rgba(detailStroke(a, '#a9a27e'), 0.35);
      ctx.beginPath();
      ctx.arc(cx, cy, r * 0.66, 0, TAU);
      ctx.stroke();
    }
  }

  function drawRidge(a) {
    traceArea(a);
    ctx.fillStyle = rgba(a.fill || '#8d8b83', 0.3);
    ctx.fill();

    var b = areaBBox(a);
    var x0 = sx(b.minX), y0 = sy(b.minZ), x1 = sx(b.maxX), y1 = sy(b.maxZ);

    ctx.save();
    traceArea(a);
    ctx.clip();

    // Faint stone hatching.
    var ridgeStroke = detailStroke(a, shade(a.fill || '#8d8b83', -0.2));
    ctx.strokeStyle = rgba(ridgeStroke, 0.14);
    ctx.lineWidth = 1;
    var span = (y1 - y0) + (x1 - x0);
    for (var d = -span; d < x1 - x0 + span; d += 15) {
      ctx.beginPath();
      ctx.moveTo(x0 + d, y1);
      ctx.lineTo(x0 + d + (y1 - y0), y0);
      ctx.stroke();
    }

    // A jagged ridge spine down the long axis of the band.
    var vertical = (b.maxZ - b.minZ) > (b.maxX - b.minX);
    ctx.strokeStyle = rgba(ridgeStroke, 0.5);
    ctx.lineWidth = Math.max(1, 1.2 * view.scale);
    ctx.beginPath();
    if (vertical) {
      var mx = (x0 + x1) / 2;
      var stepZ = Math.max(10, 26 * view.scale);
      var side = 1;
      for (var zz = y0; zz <= y1; zz += stepZ) {
        var xx = mx + side * Math.min((x1 - x0) * 0.26, 9 * view.scale);
        if (zz === y0) ctx.moveTo(xx, zz);
        else ctx.lineTo(xx, zz);
        side *= -1;
      }
    } else {
      var my = (y0 + y1) / 2;
      var stepX = Math.max(10, 26 * view.scale);
      var sideX = 1;
      for (var xx2 = x0; xx2 <= x1; xx2 += stepX) {
        var yy2 = my + sideX * Math.min((y1 - y0) * 0.26, 9 * view.scale);
        if (xx2 === x0) ctx.moveTo(xx2, yy2);
        else ctx.lineTo(xx2, yy2);
        sideX *= -1;
      }
    }
    ctx.stroke();
    ctx.restore();

    traceArea(a);
    if (a.stroke !== 'none') {
      ctx.strokeStyle = rgba(a.stroke || '#5f5d57', 0.85);
      ctx.lineWidth = 1.2;
      ctx.setLineDash([6, 4]);
      ctx.stroke();
      ctx.setLineDash([]);
    }
  }

  /* ---------------------------------------------------------- forest cover */

  var SPECIES = [
    { type: 'broad', color: '#5c8a5e', size: 1.0, weight: 3 },
    { type: 'tall', color: '#48764f', size: 1.16, weight: 2 },
    { type: 'wide', color: '#6d9a68', size: 1.32, weight: 1.6 },
    { type: 'pine', color: '#3f6b4d', size: 1.02, weight: 2 },
    { type: 'birch', color: '#9db07c', size: 0.85, weight: 1.5 },
    { type: 'cherry', color: '#d3a2a4', size: 0.9, weight: 1 },
    { type: 'maple', color: '#b98a4f', size: 0.95, weight: 1 },
    { type: 'dead', color: '#8a7f6a', size: 0.8, weight: 0.6 },
    { type: 'bush', color: '#6f9160', size: 0.55, weight: 1.5 },
    { type: 'fern', color: '#7fa06a', size: 0.45, weight: 1.3 }
  ];
  var SPECIES_TOTAL = SPECIES.reduce(function (sum, s) { return sum + s.weight; }, 0);

  function pickSpecies(rng) {
    var r = rng() * SPECIES_TOTAL;
    for (var i = 0; i < SPECIES.length; i++) {
      r -= SPECIES[i].weight;
      if (r <= 0) return SPECIES[i];
    }
    return SPECIES[0];
  }

  function isForestBlocked(x, z, forestLayerIndex) {
    if (z < SHORE_Z) return true;
    for (var i = 0; i < (DATA.areas || []).length; i++) {
      var a = DATA.areas[i];
      if (!a || a.pattern === 'forest') continue;
      var li = rootLayerIndex(a.layer);
      var isLater = li > forestLayerIndex;
      var isClearing = a.kind === 'clearing';
      if (!isLater && !isClearing) continue;
      if (a.kind === 'ridge' || a.kind === 'beach' || a.kind === 'pier' || a.kind === 'plaza' ||
          a.kind === 'orchard' || a.kind === 'land-zone' || a.kind === 'district' || a.kind === 'lot' ||
          a.kind === 'clearing' || a.layer === 'water' || a.layer === 'districts' || a.layer === 'mountains') {
        if (pointInArea(a, x, z)) return true;
      }
    }
    for (var c = 0; c < (DATA.areas || []).length; c++) {
      var ca = DATA.areas[c];
      if (ca.kind !== 'clearing' || !ca.circle) continue;
      var dx = x - ca.circle.cx, dz = z - ca.circle.cz;
      var rr = ca.circle.r + 7;
      if (dx * dx + dz * dz < rr * rr) return true;
    }
    for (var e = 0; e < (DATA.exclusions || []).length; e++) {
      if (pointInRect(DATA.exclusions[e].rect, x, z, 8)) return true;
    }
    return false;
  }

  function getForestTrees(a) {
    if (treeCache[a.id]) return treeCache[a.id];
    var rng = mulberry32(hashString(a.id));
    var b = areaBBox(a);
    var li = rootLayerIndex(a.layer);
    var trees = [];
    var cell = 20;
    for (var z = b.minZ; z < b.maxZ; z += cell) {
      for (var x = b.minX; x < b.maxX; x += cell) {
        var px = x + (rng() - 0.5) * cell * 0.94;
        var pz = z + (rng() - 0.5) * cell * 0.94;
        if (!pointInArea(a, px, pz)) continue;
        if (isForestBlocked(px, pz, li)) continue;
        var sp = pickSpecies(rng);
        trees.push({
          x: px,
          z: pz,
          r: (1.6 + rng() * 2.4) * sp.size,
          color: sp.color,
          type: sp.type,
          lean: (rng() - 0.5) * 0.6
        });
      }
    }
    treeCache[a.id] = trees;
    return trees;
  }

  function drawForest(a) {
    traceArea(a);
    ctx.fillStyle = rgba(a.fill || '#58825f', 0.2);
    ctx.fill();

    var trees = getForestTrees(a);
    for (var i = 0; i < trees.length; i++) {
      var t = trees[i];
      var px = sx(t.x), py = sy(t.z);
      if (!inView(px, py, 8)) continue;
      var r = Math.max(0.65, t.r * view.scale);
      ctx.fillStyle = t.color;
      ctx.globalAlpha = 0.82;
      if (t.type === 'pine') {
        ctx.beginPath();
        ctx.moveTo(px, py - r * 1.5);
        ctx.lineTo(px - r * 0.8, py + r * 0.8);
        ctx.lineTo(px + r * 0.8, py + r * 0.8);
        ctx.closePath();
        ctx.fill();
      } else if (t.type === 'birch') {
        ctx.beginPath();
        ctx.ellipse(px, py, r * 0.62, r * 1.15, t.lean, 0, TAU);
        ctx.fill();
      } else if (t.type === 'bush') {
        ctx.beginPath();
        ctx.arc(px, py, r * 0.8, 0, TAU);
        ctx.fill();
      } else if (t.type === 'fern') {
        ctx.strokeStyle = t.color;
        ctx.lineWidth = Math.max(0.6, r * 0.34);
        ctx.beginPath();
        for (var k = 0; k < 3; k++) {
          var ang = -Math.PI / 2 + (k - 1) * 0.7 + t.lean;
          ctx.moveTo(px, py);
          ctx.lineTo(px + Math.cos(ang) * r * 1.3, py + Math.sin(ang) * r * 1.3);
        }
        ctx.stroke();
      } else if (t.type === 'dead') {
        ctx.strokeStyle = t.color;
        ctx.lineWidth = Math.max(0.7, r * 0.32);
        ctx.beginPath();
        ctx.moveTo(px, py + r);
        ctx.lineTo(px, py - r);
        ctx.moveTo(px, py - r * 0.2);
        ctx.lineTo(px + r * 0.8, py - r * 0.9);
        ctx.stroke();
      } else {
        ctx.beginPath();
        ctx.arc(px, py, r, 0, TAU);
        ctx.fill();
        if (t.type === 'cherry' && r > 2) {
          ctx.fillStyle = 'rgba(255,235,240,0.55)';
          ctx.beginPath();
          ctx.arc(px - r * 0.25, py - r * 0.3, r * 0.35, 0, TAU);
          ctx.fill();
        }
      }
      ctx.globalAlpha = 1;
    }

    if (a.stroke && a.stroke !== 'none') {
      traceArea(a);
      ctx.strokeStyle = rgba(a.stroke, 0.42);
      ctx.lineWidth = 1;
      ctx.stroke();
    }
  }

  /* ====================================================================== *
   * Paths
   * ====================================================================== */

  function pathScreenPoints(p) {
    return (p.points || []).map(function (pt) { return [sx(pt[0]), sy(pt[1])]; });
  }

  function drawPath(p) {
    var pts = pathScreenPoints(p);
    if (pts.length < 2) return;
    var w = Math.max((p.width || 4) * view.scale, p.kind === 'trail' ? 1.8 : p.kind === 'farm' ? 1.4 : 2.2);
    var hovered = state.hoverId === p.id;

    ctx.save();
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';

    if (hovered) {
      ctx.strokeStyle = rgba('#c1903e', 0.35);
      ctx.lineWidth = w + 8;
      traceScreenPoints(pts);
      ctx.stroke();
    }

    if (p.kind === 'road' || p.kind === 'lane') {
      ctx.strokeStyle = shade(p.color || '#e6c98f', -0.24);
      ctx.lineWidth = w + Math.max(1.2, 1.3 * view.scale);
      traceScreenPoints(pts);
      ctx.stroke();
    }

    ctx.strokeStyle = p.color || '#e6c98f';
    ctx.lineWidth = w;
    if (p.dash) {
      ctx.setLineDash(p.dash.map(function (d) { return Math.max(2, d * view.scale); }));
    } else if (p.status === 'wip') {
      ctx.setLineDash([Math.max(4, 6 * view.scale), Math.max(3, 4 * view.scale)]);
    }
    traceScreenPoints(pts);
    ctx.stroke();
    ctx.setLineDash([]);

    if ((p.kind === 'road' || p.kind === 'lane') && w > 3) {
      ctx.strokeStyle = 'rgba(255,248,230,0.42)';
      ctx.lineWidth = Math.max(1, w * 0.3);
      traceScreenPoints(pts);
      ctx.stroke();
    }
    ctx.restore();
  }

  /* ====================================================================== *
   * Peaks
   * ====================================================================== */

  var PEAK_PALETTES = {
    main: ['#b7a382', '#c5b391', '#d1c1a0', '#ddceaf', '#e7dabf', '#efe6d1'],
    satellite: ['#94a785', '#a2b391', '#b0c09e', '#bdcbaa', '#c9d5b7'],
    foothill: ['#a8ae94', '#b7bca3'],
    border: ['#767d89', '#828995', '#8e95a0', '#9aa0aa']
  };

  function drawPeak(p) {
    var cx = sx(p.x), cz = sy(p.z);
    var rx = Math.max(1.5, (p.width || 40) / 2 * view.scale);
    var rz = Math.max(1.2, (p.depth || 30) / 2 * view.scale);
    if (!inView(cx, cz, Math.max(rx, rz) + 30)) return;

    var tiers = Math.max(1, p.tiers || 3);
    var pal = PEAK_PALETTES[p.kind] || PEAK_PALETTES.satellite;
    var isBorder = p.kind === 'border';
    var hovered = state.hoverId === p.id;

    ctx.save();
    if (isBorder) ctx.globalAlpha = 0.78;

    for (var i = 0; i < tiers; i++) {
      var f = 1 - (i / (tiers + 1.6)) * 0.7;
      var erx = Math.max(1, rx * f);
      var erz = Math.max(0.8, rz * f);
      ctx.beginPath();
      ctx.ellipse(cx, cz, erx, erz, 0, 0, TAU);
      ctx.fillStyle = pal[Math.min(pal.length - 1, Math.round(i / Math.max(1, tiers - 1) * (pal.length - 1)))];
      ctx.fill();
      ctx.strokeStyle = rgba('#2f3d35', isBorder ? 0.16 : 0.14);
      ctx.lineWidth = 1;
      ctx.stroke();
    }

    // Summit light.
    var topF = 1 - ((tiers - 1) / (tiers + 1.6)) * 0.7;
    ctx.beginPath();
    ctx.ellipse(cx - rx * topF * 0.16, cz - rz * topF * 0.18, Math.max(1, rx * topF * 0.2), Math.max(0.8, rz * topF * 0.2), 0, 0, TAU);
    ctx.fillStyle = 'rgba(255,250,232,0.5)';
    ctx.fill();

    // Little pines on the lower terraces.
    if (!isBorder && view.scale > view.fit * 1.05) {
      var seed = hashString(p.id);
      var rng = mulberry32(seed);
      ctx.fillStyle = 'rgba(67,107,77,0.78)';
      for (var t = 0; t < 5; t++) {
        var ang = rng() * TAU;
        var rr = 0.55 + rng() * 0.22;
        var tx = cx + Math.cos(ang) * rx * rr;
        var tz = cz + Math.sin(ang) * rz * rr;
        var ts = Math.max(1.6, 3.4 * Math.sqrt(view.scale / view.fit));
        ctx.beginPath();
        ctx.moveTo(tx, tz - ts * 1.4);
        ctx.lineTo(tx - ts * 0.7, tz + ts * 0.7);
        ctx.lineTo(tx + ts * 0.7, tz + ts * 0.7);
        ctx.closePath();
        ctx.fill();
      }
    }

    if (isBorder || p.status === 'wip' || p.status === 'planned') {
      ctx.beginPath();
      ctx.ellipse(cx, cz, rx, rz, 0, 0, TAU);
      ctx.setLineDash([6, 5]);
      ctx.strokeStyle = rgba(statusColor(p.status || 'wip'), 0.7);
      ctx.lineWidth = 1.2;
      ctx.stroke();
      ctx.setLineDash([]);
    }

    if (hovered) {
      ctx.beginPath();
      ctx.ellipse(cx, cz, rx + 3, rz + 3, 0, 0, TAU);
      ctx.strokeStyle = rgba('#c1903e', 0.85);
      ctx.lineWidth = 2;
      ctx.stroke();
    }
    ctx.restore();

    if (p.label) queuePeakLabel(p, cx, cz, rz);
  }

  /* ====================================================================== *
   * Exclusions
   * ====================================================================== */

  function drawExclusion(ex) {
    var r = ex.rect;
    if (!r) return;
    var x = sx(r.minX), y = sy(r.minZ);
    var w = (r.maxX - r.minX) * view.scale;
    var h = (r.maxZ - r.minZ) * view.scale;
    var hovered = state.hoverId === ex.id;

    ctx.save();
    ctx.fillStyle = rgba('#8f7bb3', hovered ? 0.1 : 0.045);
    ctx.fillRect(x, y, w, h);
    ctx.strokeStyle = rgba('#8f7bb3', hovered ? 0.95 : 0.7);
    ctx.lineWidth = hovered ? 2 : 1.3;
    ctx.setLineDash([7, 5]);
    ctx.strokeRect(x, y, w, h);
    ctx.setLineDash([]);

    // Corner ticks.
    var tick = Math.min(10, Math.max(4, Math.min(w, h) * 0.15));
    ctx.strokeStyle = rgba('#8f7bb3', 0.9);
    ctx.lineWidth = 1.3;
    ctx.beginPath();
    ctx.moveTo(x, y + tick); ctx.lineTo(x, y); ctx.lineTo(x + tick, y);
    ctx.moveTo(x + w - tick, y); ctx.lineTo(x + w, y); ctx.lineTo(x + w, y + tick);
    ctx.moveTo(x + w, y + h - tick); ctx.lineTo(x + w, y + h); ctx.lineTo(x + w - tick, y + h);
    ctx.moveTo(x + tick, y + h); ctx.lineTo(x, y + h); ctx.lineTo(x, y + h - tick);
    ctx.stroke();
    ctx.restore();

    if (w > 78 && h > 30) {
      labels.push({
        type: 'exclusion',
        priority: state.selectedId === ex.id ? 100 : 14,
        x: x + 6,
        y: y + 10,
        text: ex.name || ex.id,
        sub: '',
        size: 8.8,
        subSize: 8,
        color: '#6d5d91',
        subColor: '#7b877d',
        align: 'left',
        weight: '600',
        chip: null,
        featureId: ex.id
      });
    }
  }

  /* ====================================================================== *
   * Ocean barriers
   * ====================================================================== */

  function drawBarrier(b) {
    var pts = (b.points || []).map(function (p) { return [sx(p[0]), sy(p[1])]; });
    if (pts.length < 2) return;
    var hovered = state.hoverId === b.id;

    ctx.save();
    ctx.lineCap = 'round';
    ctx.strokeStyle = hovered ? '#d4614c' : rgba('#c2604f', 0.86);
    ctx.lineWidth = hovered ? 3 : 1.8;
    ctx.setLineDash([9, 6]);
    traceScreenPoints(pts);
    ctx.stroke();
    ctx.setLineDash([]);

    // Invisible-wall ticks.
    ctx.strokeStyle = rgba('#c2604f', hovered ? 0.95 : 0.7);
    ctx.lineWidth = 1.2;
    for (var i = 1; i < pts.length; i++) {
      var x1 = pts[i - 1][0], y1 = pts[i - 1][1], x2 = pts[i][0], y2 = pts[i][1];
      var len = Math.hypot(x2 - x1, y2 - y1);
      if (len < 1) continue;
      var nx = -(y2 - y1) / len, ny = (x2 - x1) / len;
      var stepPx = 28;
      for (var d = 6; d < len; d += stepPx) {
        var t = d / len;
        var px = x1 + (x2 - x1) * t;
        var py = y1 + (y2 - y1) * t;
        ctx.beginPath();
        ctx.moveTo(px - nx * 3.4, py - ny * 3.4);
        ctx.lineTo(px + nx * 3.4, py + ny * 3.4);
        ctx.stroke();
      }
    }

    // Schematic note on the outer limits.
    if (/outer/.test(b.id)) {
      var mid = polylineMid(b.points);
      var mx = sx(mid.x), my = sy(mid.z);
      if (inView(mx, my, 80)) {
        ctx.save();
        ctx.font = '8.5px ' + MONO_FONT;
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.lineJoin = 'round';
        var txt = 'ocean limit (schematic)';
        ctx.strokeStyle = 'rgba(250,246,235,0.9)';
        ctx.lineWidth = 3;
        ctx.strokeText(txt, mx, my - 7);
        ctx.fillStyle = 'rgba(138,74,63,0.9)';
        ctx.fillText(txt, mx, my - 7);
        ctx.restore();
      }
    }
    ctx.restore();
  }

  function shoreGap() {
    var westX = -Infinity, eastX = Infinity, gapZ = null;
    (DATA.oceanBarriers || []).forEach(function (b) {
      if (!/shore/i.test(b.id)) return;
      (b.points || []).forEach(function (p) {
        if (p[0] <= 0) westX = Math.max(westX, p[0]);
        else eastX = Math.min(eastX, p[0]);
        gapZ = p[1];
      });
    });
    if (!isFinite(westX) || !isFinite(eastX) || gapZ == null) return null;
    return { west: westX, east: eastX, z: gapZ };
  }

  function drawPierGap() {
    var gap = shoreGap();
    if (!gap) return;
    var y = sy(gap.z);
    var actualX1 = sx(gap.west), actualX2 = sx(gap.east);
    var mid = (actualX1 + actualX2) / 2;
    var half = Math.max((actualX2 - actualX1) / 2, 16);
    var x1 = mid - half, x2 = mid + half;
    if (!inView(mid, y, 80)) return;

    ctx.save();
    ctx.strokeStyle = 'rgba(194,96,79,0.95)';
    ctx.fillStyle = 'rgba(194,96,79,0.95)';
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.moveTo(x1, y); ctx.lineTo(x2, y);
    ctx.moveTo(x1, y - 5); ctx.lineTo(x1, y + 5);
    ctx.moveTo(x2, y - 5); ctx.lineTo(x2, y + 5);
    ctx.stroke();
    // Inward arrowheads.
    ctx.beginPath();
    ctx.moveTo(x1 + 6, y - 3); ctx.lineTo(x1, y); ctx.lineTo(x1 + 6, y + 3);
    ctx.moveTo(x2 - 6, y - 3); ctx.lineTo(x2, y); ctx.lineTo(x2 - 6, y + 3);
    ctx.fill();

    var label = 'pier gap · ' + svgNum(gap.east - gap.west) + ' studs';
    ctx.font = '600 9px ' + MONO_FONT;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'bottom';
    ctx.lineJoin = 'round';
    ctx.strokeStyle = 'rgba(250,246,235,0.94)';
    ctx.lineWidth = 3.2;
    ctx.strokeText(label, mid, y - 9);
    ctx.fillStyle = '#8a4a3f';
    ctx.fillText(label, mid, y - 9);
    ctx.restore();
  }

  /* ====================================================================== *
   * Markers
   * ====================================================================== */

  var MARKER_PRIORITY = { forage: 0, poi: 1, expansion: 2, travel: 3 };

  function markerPriority(m) {
    return typeof MARKER_PRIORITY[m.layer] === 'number' ? MARKER_PRIORITY[m.layer] : 1;
  }

  function markerRadius(m) {
    var base;
    switch (m.kind) {
      case 'travel': base = 12; break;
      case 'grove': base = 11; break;
      case 'bike': base = 10.5; break;
      case 'shop': base = 10; break;
      case 'service': base = 10; break;
      case 'landmark': base = 9.5; break;
      case 'dock': base = 9.5; break;
      case 'sign': base = 8; break;
      case 'forage': base = 6.5; break;
      default: base = 9;
    }
    var zf = view.fit ? view.scale / view.fit : 1;
    if (cssW < 560) base *= 0.82;
    return base * clamp(Math.pow(zf, 0.12), 1, 1.3);
  }

  function markerIconKey(m) {
    if (m.kind === 'travel') return (m.destination && m.destination.Icon) || 'pin';
    if (m.kind === 'shop') return 'shop';
    if (m.kind === 'sign') return 'sign';
    if (m.kind === 'landmark') return 'landmark';
    if (m.kind === 'service') return 'service';
    if (m.kind === 'dock') return 'dock';
    if (m.kind === 'grove') return 'grove';
    if (m.kind === 'bike') return 'bike';
    if (m.kind === 'forage') return 'forage';
    return 'pin';
  }

  function markerBadgeFill(m) {
    switch (m.kind) {
      case 'travel': return '#f3e2b8';
      case 'grove': return '#f7e9bd';
      case 'bike': return '#f6e6d8';
      case 'service': return '#e8f0ea';
      case 'dock': return '#e9eef0';
      case 'landmark': return '#eef1e2';
      case 'shop': return '#f7efdc';
      case 'sign': return '#f2ecdc';
      case 'forage': return '#e9f0df';
      default: return '#f7efdc';
    }
  }

  function drawMarkers() {
    markersSorted.forEach(function (m) {
      if (layerOn(m.layer)) drawMarker(m);
    });
  }

  function drawMarker(m) {
    var p = { x: sx(m.x), y: sy(m.z) };
    var r = markerRadius(m);
    if (!inView(p.x, p.y, r + 40)) return;
    var st = DATA.statusColors && DATA.statusColors[m.status];
    var ring = st ? st.color : '#4f8a5b';
    var fill = markerBadgeFill(m);
    var hovered = state.hoverId === m.id;
    var iconKey = markerIconKey(m);

    ctx.save();
    ctx.translate(p.x, p.y);

    if (m.kind === 'grove') {
      var glow = ctx.createRadialGradient(0, 0, r * 0.5, 0, 0, r * 3.4);
      glow.addColorStop(0, 'rgba(212,166,68,0.34)');
      glow.addColorStop(1, 'rgba(212,166,68,0)');
      ctx.fillStyle = glow;
      ctx.beginPath();
      ctx.arc(0, 0, r * 3.4, 0, TAU);
      ctx.fill();
    }

    ctx.fillStyle = 'rgba(36,58,50,0.16)';
    ctx.beginPath();
    ctx.ellipse(0, r * 0.9, r * 0.66, r * 0.28, 0, 0, TAU);
    ctx.fill();

    // Pin tail.
    ctx.fillStyle = fill;
    ctx.beginPath();
    ctx.moveTo(-r * 0.34, r * 0.72);
    ctx.lineTo(0, r * 1.08);
    ctx.lineTo(r * 0.34, r * 0.72);
    ctx.closePath();
    ctx.fill();

    ctx.beginPath();
    ctx.arc(0, 0, r, 0, TAU);
    ctx.fillStyle = fill;
    ctx.fill();
    ctx.lineWidth = hovered ? 3 : 2;
    ctx.strokeStyle = ring;
    if (m.approx) ctx.setLineDash([3, 3]);
    ctx.stroke();
    ctx.setLineDash([]);

    ctx.beginPath();
    ctx.arc(0, 0, Math.max(1, r - 3.4), 0, TAU);
    ctx.strokeStyle = 'rgba(255,253,247,0.75)';
    ctx.lineWidth = 1;
    ctx.stroke();

    drawMarkerIcon(iconKey, r * 1.12, m.kind === 'grove' ? '#a97c22' : '#2f443b');
    ctx.restore();

    queueMarkerLabel(m, p, r);
  }

  function drawMarkerIcon(key, size, color) {
    var s = size;
    ctx.save();
    ctx.strokeStyle = color;
    ctx.fillStyle = color;
    ctx.lineWidth = Math.max(1, s * 0.11);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';

    switch (key) {
      case 'sprout':
        ctx.beginPath();
        ctx.moveTo(0, s * 0.42);
        ctx.quadraticCurveTo(s * 0.08, s * 0.05, 0, -s * 0.18);
        ctx.stroke();
        ctx.beginPath();
        ctx.ellipse(-s * 0.19, -s * 0.16, s * 0.23, s * 0.11, -0.55, 0, TAU);
        ctx.fill();
        ctx.beginPath();
        ctx.ellipse(s * 0.19, -s * 0.02, s * 0.23, s * 0.11, 0.55, 0, TAU);
        ctx.fill();
        break;

      case 'cottage':
        ctx.beginPath();
        ctx.moveTo(-s * 0.43, -s * 0.02);
        ctx.lineTo(0, -s * 0.42);
        ctx.lineTo(s * 0.43, -s * 0.02);
        ctx.stroke();
        ctx.strokeRect(-s * 0.3, -s * 0.02, s * 0.6, s * 0.42);
        ctx.fillRect(-s * 0.07, s * 0.16, s * 0.14, s * 0.24);
        break;

      case 'market':
        ctx.beginPath();
        ctx.moveTo(-s * 0.42, -s * 0.18);
        ctx.lineTo(s * 0.42, -s * 0.18);
        ctx.lineTo(s * 0.32, s * 0.02);
        ctx.lineTo(-s * 0.32, s * 0.02);
        ctx.closePath();
        ctx.fill();
        for (var k = -1; k <= 1; k++) {
          ctx.beginPath();
          ctx.arc(k * s * 0.21, s * 0.02, s * 0.1, 0, Math.PI);
          ctx.fill();
        }
        ctx.beginPath();
        ctx.moveTo(-s * 0.3, s * 0.1); ctx.lineTo(-s * 0.3, s * 0.42);
        ctx.moveTo(s * 0.3, s * 0.1); ctx.lineTo(s * 0.3, s * 0.42);
        ctx.moveTo(-s * 0.37, s * 0.42); ctx.lineTo(s * 0.37, s * 0.42);
        ctx.stroke();
        break;

      case 'mountain':
        ctx.beginPath();
        ctx.moveTo(-s * 0.45, s * 0.34);
        ctx.lineTo(-s * 0.12, -s * 0.28);
        ctx.lineTo(s * 0.1, s * 0.06);
        ctx.lineTo(s * 0.24, -s * 0.14);
        ctx.lineTo(s * 0.46, s * 0.34);
        ctx.closePath();
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(-s * 0.22, -s * 0.1);
        ctx.lineTo(-s * 0.12, -s * 0.28);
        ctx.lineTo(-s * 0.02, -s * 0.1);
        ctx.stroke();
        break;

      case 'wave':
        ctx.beginPath();
        ctx.moveTo(-s * 0.42, -s * 0.04);
        ctx.quadraticCurveTo(-s * 0.2, -s * 0.3, 0, -s * 0.04);
        ctx.quadraticCurveTo(s * 0.2, s * 0.22, s * 0.42, -s * 0.04);
        ctx.stroke();
        ctx.globalAlpha = 0.55;
        ctx.beginPath();
        ctx.moveTo(-s * 0.34, s * 0.24);
        ctx.quadraticCurveTo(-s * 0.14, s * 0.02, s * 0.06, s * 0.24);
        ctx.quadraticCurveTo(s * 0.24, s * 0.44, s * 0.36, s * 0.24);
        ctx.stroke();
        break;

      case 'ferry':
        ctx.beginPath();
        ctx.moveTo(-s * 0.43, s * 0.1);
        ctx.lineTo(s * 0.43, s * 0.1);
        ctx.lineTo(s * 0.27, s * 0.36);
        ctx.lineTo(-s * 0.27, s * 0.36);
        ctx.closePath();
        ctx.fill();
        ctx.strokeRect(-s * 0.16, -s * 0.14, s * 0.32, s * 0.24);
        ctx.beginPath();
        ctx.moveTo(0, -s * 0.14);
        ctx.lineTo(0, -s * 0.38);
        ctx.stroke();
        break;

      case 'pine':
        ctx.beginPath();
        ctx.moveTo(0, -s * 0.46);
        ctx.lineTo(-s * 0.3, 0);
        ctx.lineTo(-s * 0.13, 0);
        ctx.lineTo(-s * 0.38, s * 0.2);
        ctx.lineTo(-s * 0.08, s * 0.2);
        ctx.lineTo(-s * 0.08, s * 0.38);
        ctx.lineTo(s * 0.08, s * 0.38);
        ctx.lineTo(s * 0.08, s * 0.2);
        ctx.lineTo(s * 0.38, s * 0.2);
        ctx.lineTo(s * 0.13, 0);
        ctx.lineTo(s * 0.3, 0);
        ctx.closePath();
        ctx.fill();
        break;

      case 'shop':
        ctx.beginPath();
        ctx.moveTo(-s * 0.36, -s * 0.24);
        ctx.lineTo(s * 0.36, -s * 0.24);
        ctx.lineTo(s * 0.28, -s * 0.08);
        ctx.lineTo(-s * 0.28, -s * 0.08);
        ctx.closePath();
        ctx.fill();
        roundRectPath(-s * 0.24, -s * 0.02, s * 0.48, s * 0.4, s * 0.06);
        ctx.fill();
        ctx.strokeStyle = 'rgba(255,253,247,0.85)';
        ctx.beginPath();
        ctx.arc(0, s * 0.02, s * 0.15, Math.PI, 0);
        ctx.stroke();
        break;

      case 'sign':
        ctx.beginPath();
        ctx.moveTo(0, -s * 0.05);
        ctx.lineTo(0, s * 0.42);
        ctx.stroke();
        roundRectPath(-s * 0.32, -s * 0.3, s * 0.64, s * 0.26, 2);
        ctx.fill();
        ctx.strokeStyle = 'rgba(255,253,247,0.85)';
        ctx.lineWidth = Math.max(0.7, s * 0.06);
        ctx.beginPath();
        ctx.moveTo(-s * 0.2, -s * 0.21);
        ctx.lineTo(s * 0.2, -s * 0.21);
        ctx.moveTo(-s * 0.2, -s * 0.13);
        ctx.lineTo(s * 0.08, -s * 0.13);
        ctx.stroke();
        break;

      case 'landmark':
        ctx.beginPath();
        ctx.moveTo(0, -s * 0.42);
        ctx.lineTo(s * 0.34, 0);
        ctx.lineTo(0, s * 0.42);
        ctx.lineTo(-s * 0.34, 0);
        ctx.closePath();
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(0, 0, s * 0.1, 0, TAU);
        ctx.fill();
        break;

      case 'service':
        ctx.beginPath();
        ctx.moveTo(-s * 0.3, -s * 0.14);
        ctx.lineTo(s * 0.2, -s * 0.14);
        ctx.lineTo(s * 0.14, s * 0.3);
        ctx.lineTo(-s * 0.24, s * 0.3);
        ctx.closePath();
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(s * 0.24, -s * 0.02, s * 0.14, -Math.PI / 2, Math.PI / 2);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(-s * 0.1, -s * 0.26);
        ctx.quadraticCurveTo(-s * 0.02, -s * 0.36, -s * 0.1, -s * 0.46);
        ctx.moveTo(s * 0.08, -s * 0.26);
        ctx.quadraticCurveTo(s * 0.16, -s * 0.36, s * 0.08, -s * 0.46);
        ctx.stroke();
        break;

      case 'dock':
        ctx.beginPath();
        ctx.arc(0, -s * 0.3, s * 0.1, 0, TAU);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(0, -s * 0.2);
        ctx.lineTo(0, s * 0.36);
        ctx.moveTo(-s * 0.15, s * 0.04);
        ctx.lineTo(s * 0.15, s * 0.04);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(0, s * 0.18, s * 0.18, 0, Math.PI);
        ctx.stroke();
        break;

      case 'grove':
        ctx.beginPath();
        ctx.moveTo(0, s * 0.42);
        ctx.lineTo(0, s * 0.04);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(-s * 0.12, -s * 0.1, s * 0.22, 0, TAU);
        ctx.arc(s * 0.12, -s * 0.12, s * 0.2, 0, TAU);
        ctx.arc(0, -s * 0.26, s * 0.2, 0, TAU);
        ctx.fill();
        ctx.strokeStyle = 'rgba(255,250,225,0.9)';
        ctx.beginPath();
        ctx.moveTo(0, -s * 0.56);
        ctx.lineTo(0, -s * 0.4);
        ctx.moveTo(-s * 0.08, -s * 0.48);
        ctx.lineTo(s * 0.08, -s * 0.48);
        ctx.stroke();
        break;

      case 'bike':
        ctx.beginPath();
        ctx.arc(-s * 0.26, s * 0.2, s * 0.16, 0, TAU);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(s * 0.26, s * 0.2, s * 0.16, 0, TAU);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(-s * 0.26, s * 0.2);
        ctx.lineTo(-s * 0.04, -s * 0.06);
        ctx.lineTo(s * 0.16, -s * 0.06);
        ctx.lineTo(s * 0.26, s * 0.2);
        ctx.lineTo(-s * 0.1, s * 0.2);
        ctx.lineTo(-s * 0.04, -s * 0.06);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(-s * 0.14, -s * 0.18);
        ctx.lineTo(s * 0.02, -s * 0.06);
        ctx.moveTo(s * 0.16, -s * 0.06);
        ctx.lineTo(s * 0.24, -s * 0.22);
        ctx.stroke();
        break;

      case 'forage':
        ctx.beginPath();
        ctx.moveTo(-s * 0.3, s * 0.3);
        ctx.quadraticCurveTo(0, -s * 0.4, s * 0.34, -s * 0.3);
        ctx.quadraticCurveTo(s * 0.1, s * 0.2, -s * 0.3, s * 0.3);
        ctx.fill();
        ctx.strokeStyle = 'rgba(255,253,247,0.8)';
        ctx.beginPath();
        ctx.moveTo(-s * 0.22, s * 0.2);
        ctx.lineTo(s * 0.18, -s * 0.18);
        ctx.stroke();
        break;

      default:
        ctx.beginPath();
        ctx.arc(0, -s * 0.1, s * 0.24, 0, TAU);
        ctx.fill();
        ctx.beginPath();
        ctx.moveTo(-s * 0.14, s * 0.02);
        ctx.lineTo(0, s * 0.4);
        ctx.lineTo(s * 0.14, s * 0.02);
        ctx.closePath();
        ctx.fill();
        break;
    }
    ctx.restore();
  }

  /* ====================================================================== *
   * Labels
   * ====================================================================== */

  function queueAreaLabel(a) {
    if (!a.label || !a.label.text) return;
    var p = areaCenter(a);
    var x = sx(p.x), y = sy(p.z);
    if (!inView(x, y, 160)) return;
    var zf = view.fit ? view.scale / view.fit : 1;
    var sizeKey = a.label.size || 'sm';
    var factor = clamp(Math.pow(zf, 0.28), 0.88, 1.55);
    var base = sizeKey === 'lg' ? 14 : sizeKey === 'md' ? 11.5 : 9.5;
    var size = base * factor;
    var sub = a.label.sub || '';
    if (a.kind === 'lot' && zf < 2) sub = '';
    labels.push({
      type: 'area',
      priority: state.selectedId === a.id ? 100 : (sizeKey === 'lg' ? 55 : sizeKey === 'md' ? 45 : 35),
      x: x,
      y: y,
      text: a.label.text,
      sub: sub,
      size: size,
      subSize: Math.max(8.2, size * 0.72),
      color: '#243a32',
      subColor: '#5f6f63',
      align: 'center',
      weight: sizeKey === 'lg' ? '600' : '500',
      chip: null,
      featureId: a.id
    });
  }

  function queuePeakLabel(p, cx, cz, rz) {
    if (!p.label || !p.label.text) return;
    var zf = view.fit ? view.scale / view.fit : 1;
    var factor = clamp(Math.pow(zf, 0.25), 0.9, 1.5);
    labels.push({
      type: 'peak',
      priority: state.selectedId === p.id ? 100 : 60,
      x: cx,
      y: cz - Math.max(2, rz * 0.06),
      text: p.label.text,
      sub: p.label.sub || '',
      size: 11.5 * factor,
      subSize: 8.5 * factor,
      color: '#2f3d35',
      subColor: '#60705f',
      align: 'center',
      weight: '600',
      chip: null,
      featureId: p.id
    });
  }

  function isNewChip(m) {
    return m.status !== 'live' && (m.kind === 'travel' || m.kind === 'grove' || m.kind === 'bike');
  }

  function queueMarkerLabel(m, p, r) {
    var zf = view.fit ? view.scale / view.fit : 1;
    var show = !!m.showLabel || state.hoverId === m.id || state.selectedId === m.id || zf >= 2.4;
    if (!show) return;
    var text = (m.destination && m.destination.DisplayName) || (m.label && m.label.text) || m.name;
    var sub = (m.destination && m.destination.Subtitle) || (m.label && m.label.sub) || '';
    var chip = isNewChip(m) ? 'NEW' : null;
    if (chip) sub = sub.replace(/\s*·\s*NEW\b/i, '');
    if (m.approx && sub.toLowerCase().indexOf('approx') === -1) sub = sub ? sub + ' · approx.' : 'approx.';
    labels.push({
      type: 'marker',
      priority: state.selectedId === m.id ? 100 : state.hoverId === m.id ? 95 : (m.showLabel ? 80 : 50),
      x: p.x + r + 6,
      y: p.y - (sub ? 4 : 0),
      text: text,
      sub: sub,
      size: 11,
      subSize: 9,
      color: '#243a32',
      subColor: '#5f6f63',
      align: 'left',
      weight: '600',
      chip: chip,
      featureId: m.id
    });
  }

  function flushLabels() {
    labels.sort(function (a, b) { return b.priority - a.priority; });
    var placed = [];
    for (var i = 0; i < labels.length; i++) {
      var l = labels[i];
      ctx.save();
      ctx.font = (l.weight || '500') + ' ' + l.size.toFixed(1) + 'px ' + UI_FONT;
      var mainW = ctx.measureText(l.text).width;
      var chipW = l.chip ? (l.chip.length * 6 + 12) : 0;
      var subW = 0;
      if (l.sub) {
        ctx.font = '400 ' + l.subSize.toFixed(1) + 'px ' + UI_FONT;
        subW = ctx.measureText(l.sub).width;
      }
      var w = Math.max(mainW + (chipW ? chipW + 5 : 0), subW);
      var totalH = l.size + (l.sub ? l.subSize + 3 : 0);
      var drawX = l.align === 'center' ? clamp(l.x, w / 2 + 4, cssW - w / 2 - 4) : clamp(l.x, 4, cssW - w - 4);
      var drawY = clamp(l.y, totalH / 2 + 5, cssH - totalH / 2 - 5);
      var box = { x: drawX - (l.align === 'center' ? w / 2 : 0) - 3, y: drawY - totalH / 2 - 2, w: w + 6, h: totalH + 4 };
      if (box.x > cssW || box.y > cssH || box.x + box.w < 0 || box.y + box.h < 0) { ctx.restore(); continue; }

      var overlap = false;
      for (var j = 0; j < placed.length; j++) {
        if (rectsOverlap(box, placed[j], 2)) { overlap = true; break; }
      }
      if (overlap && l.priority < 90) { ctx.restore(); continue; }
      placed.push(box);

      var top = drawY - totalH / 2;
      var mainY = top + l.size / 2;
      var subY = top + l.size + 3 + l.subSize / 2;

      ctx.textAlign = l.align === 'center' ? 'center' : 'left';
      ctx.textBaseline = 'middle';
      ctx.lineJoin = 'round';
      ctx.font = (l.weight || '500') + ' ' + l.size.toFixed(1) + 'px ' + UI_FONT;
      ctx.strokeStyle = 'rgba(250,246,235,0.92)';
      ctx.lineWidth = Math.max(3, l.size * 0.32);
      ctx.strokeText(l.text, drawX, mainY);
      ctx.fillStyle = l.color;
      ctx.fillText(l.text, drawX, mainY);

      if (l.chip) {
        var chipX = l.align === 'center' ? drawX + mainW / 2 + 5 : drawX + mainW + 5;
        var chipY = mainY - 6;
        roundRectPath(chipX, chipY, chipW, 12, 6);
        ctx.fillStyle = '#f6e3bd';
        ctx.fill();
        ctx.strokeStyle = 'rgba(192,122,54,0.5)';
        ctx.lineWidth = 1;
        ctx.stroke();
        ctx.font = '700 7.5px ' + UI_FONT;
        ctx.fillStyle = '#a3601f';
        ctx.textAlign = 'left';
        ctx.fillText(l.chip, chipX + 6, chipY + 6.2);
      }

      if (l.sub) {
        ctx.font = '400 ' + l.subSize.toFixed(1) + 'px ' + UI_FONT;
        ctx.strokeStyle = 'rgba(250,246,235,0.88)';
        ctx.lineWidth = Math.max(2.5, l.subSize * 0.3);
        ctx.strokeText(l.sub, drawX, subY);
        ctx.fillStyle = l.subColor;
        ctx.fillText(l.sub, drawX, subY);
      }
      ctx.restore();
    }
  }

  /* ====================================================================== *
   * Selection & hover outlines
   * ====================================================================== */

  function traceFeatureOutline(f) {
    if (f.type === 'area' || f.type === 'exclusion') {
      if (f.type === 'exclusion') {
        var r = f.data.rect;
        roundRectPath(sx(r.minX), sy(r.minZ), (r.maxX - r.minX) * view.scale, (r.maxZ - r.minZ) * view.scale, 2);
      } else {
        traceArea(f.data);
      }
    } else if (f.type === 'marker') {
      var p = { x: sx(f.data.x), y: sy(f.data.z) };
      ctx.beginPath();
      ctx.arc(p.x, p.y, markerRadius(f.data) + 7, 0, TAU);
    } else if (f.type === 'peak') {
      ctx.beginPath();
      ctx.ellipse(sx(f.data.x), sy(f.data.z), Math.max(2, (f.data.width || 40) / 2 * view.scale + 3), Math.max(2, (f.data.depth || 30) / 2 * view.scale + 3), 0, 0, TAU);
    } else if (f.type === 'path' || f.type === 'barrier') {
      traceScreenPoints((f.data.points || []).map(function (pt) { return [sx(pt[0]), sy(pt[1])]; }));
    }
  }

  function drawSelection() {
    var f = state.selectedId && featureById[state.selectedId];
    if (!f || !layerOn(f.layer)) return;
    ctx.save();
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';
    ctx.shadowColor = 'rgba(193,144,62,0.55)';
    ctx.shadowBlur = 12;
    ctx.strokeStyle = '#c1903e';
    ctx.lineWidth = 2.4;
    ctx.setLineDash([7, 5]);
    if (f.type === 'path' || f.type === 'barrier') {
      var width = f.type === 'path' ? Math.max(2, (f.data.width || 4) * view.scale) + 8 : 10;
      ctx.globalAlpha = 0.28;
      ctx.lineWidth = width;
      traceFeatureOutline(f);
      ctx.stroke();
      ctx.globalAlpha = 1;
      ctx.lineWidth = 2;
      ctx.setLineDash([8, 6]);
      traceFeatureOutline(f);
      ctx.stroke();
    } else {
      traceFeatureOutline(f);
      ctx.stroke();
    }
    ctx.setLineDash([]);
    ctx.restore();

    var c = featurePoint(f);
    ctx.beginPath();
    ctx.arc(sx(c.x), sy(c.z), 3, 0, TAU);
    ctx.fillStyle = '#c1903e';
    ctx.fill();
  }

  function drawHover() {
    var f = state.hoverId && featureById[state.hoverId];
    if (!f || f.id === state.selectedId || !layerOn(f.layer)) return;
    ctx.save();
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';
    ctx.strokeStyle = rgba('#c1903e', 0.8);
    ctx.lineWidth = 1.8;
    if (f.type === 'path' || f.type === 'barrier') {
      ctx.lineWidth = Math.max(6, (f.type === 'path' ? (f.data.width || 4) * view.scale : 8));
      ctx.globalAlpha = 0.3;
      traceFeatureOutline(f);
      ctx.stroke();
      ctx.globalAlpha = 1;
      ctx.lineWidth = 1.6;
    }
    traceFeatureOutline(f);
    ctx.stroke();
    ctx.restore();
  }

  /* ====================================================================== *
   * Compass & scale bar
   * ====================================================================== */

  function drawCompass() {
    var cx = cssW - 40, cy = 44, r = 22;
    ctx.save();
    ctx.translate(cx, cy);
    ctx.fillStyle = 'rgba(251,247,236,0.84)';
    ctx.strokeStyle = 'rgba(106,120,105,0.4)';
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.arc(0, 0, r, 0, TAU);
    ctx.fill();
    ctx.stroke();

    ctx.strokeStyle = 'rgba(75,95,85,0.35)';
    for (var i = 0; i < 8; i++) {
      var a = i * Math.PI / 4;
      var inner = i % 2 === 0 ? r * 0.74 : r * 0.82;
      ctx.beginPath();
      ctx.moveTo(Math.cos(a) * inner, Math.sin(a) * inner);
      ctx.lineTo(Math.cos(a) * r * 0.9, Math.sin(a) * r * 0.9);
      ctx.stroke();
    }

    ctx.beginPath();
    ctx.moveTo(0, -r * 0.72);
    ctx.lineTo(-4.2, 4);
    ctx.lineTo(0, 1);
    ctx.lineTo(4.2, 4);
    ctx.closePath();
    ctx.fillStyle = '#c1903e';
    ctx.fill();

    ctx.beginPath();
    ctx.moveTo(0, r * 0.62);
    ctx.lineTo(-3.2, 0);
    ctx.lineTo(3.2, 0);
    ctx.closePath();
    ctx.fillStyle = 'rgba(36,58,50,0.38)';
    ctx.fill();

    ctx.font = '600 9px ' + UI_FONT;
    ctx.fillStyle = '#243a32';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText('N', 0, -r - 8);
    ctx.restore();
  }

  function drawScaleBar() {
    var candidates = [5, 10, 20, 25, 50, 100, 200, 250, 500, 1000];
    var maxPx = Math.min(150, cssW * 0.3);
    var chosen = candidates[0];
    candidates.forEach(function (c) { if (c * view.scale <= maxPx) chosen = c; });
    var len = chosen * view.scale;
    var x = 16, y = cssH - 20;
    var text = chosen + ' studs';
    ctx.save();
    ctx.font = '9px ' + MONO_FONT;
    var textW = ctx.measureText(text).width;
    var boxW = Math.max(len, textW) + 14;
    ctx.fillStyle = 'rgba(251,247,236,0.86)';
    roundRectPath(x - 7, y - 20, boxW, 28, 7);
    ctx.fill();
    ctx.strokeStyle = 'rgba(36,58,50,0.55)';
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(x, y);
    ctx.lineTo(x + len, y);
    ctx.moveTo(x, y - 4);
    ctx.lineTo(x, y + 4);
    ctx.moveTo(x + len, y - 4);
    ctx.lineTo(x + len, y + 4);
    ctx.moveTo(x + len / 2, y - 3);
    ctx.lineTo(x + len / 2, y + 3);
    ctx.stroke();
    ctx.fillStyle = '#4b5f55';
    ctx.textAlign = 'left';
    ctx.textBaseline = 'bottom';
    ctx.fillText(text, x, y - 6);
    ctx.restore();
  }

  /* ====================================================================== *
   * Hit testing
   * ====================================================================== */

  function distToSegment(px, py, x1, y1, x2, y2) {
    var dx = x2 - x1, dy = y2 - y1;
    var l2 = dx * dx + dy * dy;
    var t = l2 ? ((px - x1) * dx + (py - y1) * dy) / l2 : 0;
    t = clamp(t, 0, 1);
    return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy));
  }

  function hitTest(px, py) {
    var world = screenToWorld(px, py);
    var i, j;

    // Markers first (small targets, generous radius).
    for (i = markersSorted.length - 1; i >= 0; i--) {
      var m = markersSorted[i];
      if (!layerOn(m.layer)) continue;
      var mp = { x: sx(m.x), y: sy(m.z) };
      var mr = markerRadius(m) + 5;
      var dx = px - mp.x, dy = py - mp.y;
      if (dx * dx + dy * dy <= mr * mr) return featureById[m.id];
    }

    // Peaks.
    for (i = peaksSorted.length - 1; i >= 0; i--) {
      var pk = peaksSorted[i];
      var ex = sx(pk.x), ez = sy(pk.z);
      var erx = Math.max(2, (pk.width || 40) / 2 * view.scale);
      var erz = Math.max(2, (pk.depth || 30) / 2 * view.scale);
      var nx = (px - ex) / erx, nz = (py - ez) / erz;
      if (nx * nx + nz * nz <= 1) return featureById[pk.id];
    }

    // Paths.
    for (i = (DATA.paths || []).length - 1; i >= 0; i--) {
      var p = DATA.paths[i];
      if (!layerOn(p.layer)) continue;
      var pts = pathScreenPoints(p);
      var tolerance = Math.max(5, ((p.width || 4) * view.scale) / 2 + 3);
      for (j = 1; j < pts.length; j++) {
        if (distToSegment(px, py, pts[j - 1][0], pts[j - 1][1], pts[j][0], pts[j][1]) <= tolerance) {
          return featureById[p.id];
        }
      }
    }

    // Areas last-drawn-first.
    for (i = (DATA.areas || []).length - 1; i >= 0; i--) {
      var a = DATA.areas[i];
      if (!layerOn(a.layer)) continue;
      if (pointInArea(a, world.x, world.z)) return featureById[a.id];
    }

    // Barriers.
    if (layerOn('expansion')) {
      for (i = (DATA.oceanBarriers || []).length - 1; i >= 0; i--) {
        var b = DATA.oceanBarriers[i];
        var bpts = (b.points || []).map(function (pt) { return [sx(pt[0]), sy(pt[1])]; });
        for (j = 1; j < bpts.length; j++) {
          if (distToSegment(px, py, bpts[j - 1][0], bpts[j - 1][1], bpts[j][0], bpts[j][1]) <= 7) {
            return featureById[b.id];
          }
        }
      }
    }

    // Exclusions.
    if (layerOn('planning')) {
      for (i = (DATA.exclusions || []).length - 1; i >= 0; i--) {
        var ex = DATA.exclusions[i];
        if (pointInRect(ex.rect, world.x, world.z)) return featureById[ex.id];
      }
    }
    return null;
  }

  /* ====================================================================== *
   * Interactions
   * ====================================================================== */

  var pointers = new Map();
  var drag = null;
  var pinch = null;

  function localPoint(e) {
    var r = canvas.getBoundingClientRect();
    return { x: e.clientX - r.left, y: e.clientY - r.top };
  }

  function zoomAt(px, py, factor) {
    var before = screenToWorld(px, py);
    view.scale = clamp(view.scale * factor, view.fit * 0.8, view.fit * 12);
    var after = screenToWorld(px, py);
    view.cx += before.x - after.x;
    view.cz += before.z - after.z;
    clampView();
    updateZoomReadout();
    requestRender();
    if (lastPointer) updateCoords(lastPointer);
  }

  function fitMap() {
    view.fit = computeFit();
    view.scale = view.fit;
    view.cx = 0;
    view.cz = 0;
    clampView();
    updateZoomReadout();
    requestRender();
    updateCoords(null);
  }

  function updateCoords(p) {
    if (!coordsEl) return;
    var w = p ? screenToWorld(p.x, p.y) : { x: view.cx, z: view.cz };
    coordsEl.textContent = 'x ' + fmt(w.x) + ' · z ' + fmt(w.z) + ' studs';
  }

  function hideTooltip() {
    if (tooltipEl) tooltipEl.hidden = true;
  }

  function updateTooltip(hit, p) {
    if (!tooltipEl) return;
    if (!hit) { tooltipEl.hidden = true; return; }
    clear(tooltipEl);
    tooltipEl.appendChild(el('b', null, hit.name));
    var wp = featurePoint(hit);
    tooltipEl.appendChild(el('span', null, kindLabel(hit) + ' · x ' + fmt(wp.x) + ' · z ' + fmt(wp.z)));
    tooltipEl.hidden = false;
    tooltipEl.style.left = '0px';
    tooltipEl.style.top = '0px';
    var tw = tooltipEl.offsetWidth, th = tooltipEl.offsetHeight;
    var x = clamp(p.x + 14, 6, Math.max(6, cssW - tw - 6));
    var y = clamp(p.y + 16, 6, Math.max(6, cssH - th - 6));
    tooltipEl.style.left = x + 'px';
    tooltipEl.style.top = y + 'px';
  }

  function kindLabel(f) {
    var k = f.kind ? String(f.kind).replace(/-/g, ' ') : f.type;
    return (f.type === 'marker' && f.kind !== 'marker' ? 'marker · ' : '') + k;
  }

  function handleHover(e) {
    if (!canvas) return;
    var p = localPoint(e);
    lastPointer = p;
    var hit = hitTest(p.x, p.y);
    var id = hit ? hit.id : null;
    if (id !== state.hoverId) {
      state.hoverId = id;
      requestRender();
    }
    canvas.classList.toggle('is-pointer', !!hit);
    updateTooltip(hit, p);
    updateCoords(p);
  }

  function beginPinch() {
    var pts = Array.from(pointers.values());
    if (pts.length < 2) return;
    var mid = { x: (pts[0].x + pts[1].x) / 2, y: (pts[0].y + pts[1].y) / 2 };
    var rect = canvas.getBoundingClientRect();
    var lp = { x: mid.x - rect.left, y: mid.y - rect.top };
    pinch = {
      dist: Math.max(1, Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y)),
      scale: view.scale,
      world: screenToWorld(lp.x, lp.y)
    };
  }

  function updatePinch() {
    if (!pinch) return;
    var pts = Array.from(pointers.values());
    if (pts.length < 2) return;
    var mid = { x: (pts[0].x + pts[1].x) / 2, y: (pts[0].y + pts[1].y) / 2 };
    var rect = canvas.getBoundingClientRect();
    var lp = { x: mid.x - rect.left, y: mid.y - rect.top };
    var dist = Math.max(1, Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y));
    view.scale = clamp(pinch.scale * (dist / pinch.dist), view.fit * 0.8, view.fit * 12);
    view.cx = pinch.world.x - (lp.x - cssW / 2) / view.scale;
    view.cz = pinch.world.z - (lp.y - cssH / 2) / view.scale;
    clampView();
    updateZoomReadout();
    requestRender();
    updateCoords(lp);
  }

  function onPointerDown(e) {
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    try { canvas.setPointerCapture(e.pointerId); } catch (err) { /* synthetic or cancelled pointer */ }
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pointers.size === 1) {
      drag = { id: e.pointerId, x: e.clientX, y: e.clientY, cx: view.cx, cz: view.cz, moved: false };
      pinch = null;
      canvas.classList.add('is-dragging');
      hideTooltip();
    } else if (pointers.size === 2) {
      drag = null;
      beginPinch();
    }
  }

  function onPointerMove(e) {
    if (!pointers.has(e.pointerId)) {
      if (!drag && !pinch) handleHover(e);
      return;
    }
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pinch && pointers.size >= 2) { updatePinch(); return; }
    if (drag && drag.id === e.pointerId) {
      var dx = e.clientX - drag.x;
      var dy = e.clientY - drag.y;
      if (Math.abs(dx) + Math.abs(dy) > 3) drag.moved = true;
      view.cx = drag.cx - dx / view.scale;
      view.cz = drag.cz - dy / view.scale;
      clampView();
      requestRender();
      updateCoords(localPoint(e));
    }
  }

  function endPointer(e, allowClick) {
    pointers.delete(e.pointerId);
    try { canvas.releasePointerCapture(e.pointerId); } catch (err) { /* ignore */ }
    if (pinch && pointers.size < 2) pinch = null;
    if (drag && drag.id === e.pointerId) {
      if (allowClick && !drag.moved) {
        var p = localPoint(e);
        var hit = hitTest(p.x, p.y);
        if (hit) selectFeature(hit.id);
        else clearSelection();
      }
      drag = null;
    }
    if (pointers.size === 0) canvas.classList.remove('is-dragging');
  }

  function onPointerUp(e) { endPointer(e, true); }
  function onPointerCancel(e) { endPointer(e, false); }

  function onPointerLeave() {
    if (drag || pinch) return;
    state.hoverId = null;
    hideTooltip();
    updateCoords(null);
    canvas.classList.remove('is-pointer');
    requestRender();
  }

  function onWheel(e) {
    e.preventDefault();
    var p = localPoint(e);
    var unit = e.deltaMode === 1 ? 0.05 : e.deltaMode === 2 ? 0.5 : 0.0015;
    var factor = Math.exp(-e.deltaY * unit);
    zoomAt(p.x, p.y, clamp(factor, 0.5, 2));
  }

  function onDoubleClick(e) {
    e.preventDefault();
    var p = localPoint(e);
    zoomAt(p.x, p.y, 1.6);
  }

  function onKeyDown(e) {
    var handled = true;
    var step = 90 / view.scale;
    switch (e.key) {
      case 'ArrowLeft': view.cx -= step; break;
      case 'ArrowRight': view.cx += step; break;
      case 'ArrowUp': view.cz -= step; break;
      case 'ArrowDown': view.cz += step; break;
      case '+': case '=': zoomAt(cssW / 2, cssH / 2, 1.25); return;
      case '-': case '_': zoomAt(cssW / 2, cssH / 2, 0.8); return;
      case '0': case 'Home': fitMap(); return;
      default: handled = false;
    }
    if (!handled) return;
    e.preventDefault();
    clampView();
    updateZoomReadout();
    requestRender();
    updateCoords(null);
  }

  /* ====================================================================== *
   * Selection, search & panels
   * ====================================================================== */

  function readHashFeature() {
    var m = /(?:^|[#&])feature=([^&]+)/.exec(location.hash || '');
    if (!m) return null;
    try { return decodeURIComponent(m[1]); } catch (e) { return null; }
  }

  function writeHashFeature(id) {
    try {
      history.replaceState(null, '', id ? '#feature=' + encodeURIComponent(id) : '#');
    } catch (e) { /* ignore */ }
  }

  function ensureLayer(id) {
    if (!id || !layerById[id] || state.layers[id]) return false;
    state.layers[id] = true;
    saveLayers();
    renderLayerList();
    renderExploreLegend();
    return true;
  }

  function selectFeature(id, opts) {
    opts = opts || {};
    var f = featureById[id];
    if (!f) return;
    state.selectedId = id;
    ensureLayer(f.layer);
    if (opts.focus) focusFeature(f);
    if (opts.tab !== false) setTab('explore');
    renderSelectionCard();
    if (!opts.noHash) writeHashFeature(id);
    requestRender();
  }

  function clearSelection() {
    state.selectedId = null;
    renderSelectionCard();
    writeHashFeature(null);
    requestRender();
  }

  function focusFeature(f) {
    var span = featureSpan(f);
    var pad = 120;
    var target = Math.min(cssW / (span.w + pad), cssH / (span.h + pad)) * 0.95;
    if (!isFinite(target) || (span.w === 0 && span.h === 0)) target = view.fit * 2.6;
    target = clamp(target, view.fit * 1.15, view.fit * 7);
    view.cx = clamp(span.x, BOUNDS.minX, BOUNDS.maxX);
    view.cz = clamp(span.z, BOUNDS.minZ, BOUNDS.maxZ);
    view.scale = target;
    clampView();
    updateZoomReadout();
    requestRender();
    updateCoords(null);
  }

  function renderSelectionCard() {
    var host = $('#selection-card');
    if (!host) return;
    clear(host);
    var f = state.selectedId && featureById[state.selectedId];
    if (!f) {
      var empty = el('div', 'empty-card');
      empty.appendChild(el('strong', null, 'Nothing selected'));
      empty.appendChild(document.createTextNode('Click a feature on the map, or search above. Drag to pan and scroll to zoom.'));
      host.appendChild(empty);
      return;
    }

    var card = el('article', 'feature-card');
    var top = el('div', 'feature-card-top');
    var badge = f.type;
    if (f.kind && f.kind !== f.type) badge += ' · ' + f.kind;
    top.appendChild(el('span', 'kind-badge', badge.replace(/-/g, ' ').toUpperCase()));
    if (f.status && DATA.statusColors && DATA.statusColors[f.status]) {
      var pill = el('span', 'status-pill', statusLabel(f.status));
      pill.style.color = shade(statusColor(f.status), -0.32);
      pill.style.background = statusSoft(f.status);
      pill.style.border = '1px solid ' + rgba(statusColor(f.status), 0.28);
      top.appendChild(pill);
    }
    card.appendChild(top);
    card.appendChild(el('h2', 'feature-title', f.name));

    var pt = featurePoint(f);
    var chips = el('div', 'chip-row');
    chips.appendChild(el('span', 'coord-chip', 'x ' + fmt(pt.x) + ' · z ' + fmt(pt.z) + ' studs'));
    if (f.layer) {
      var lc = el('span', 'layer-chip');
      var dot = el('i');
      dot.style.background = layerColor(f.layer);
      lc.appendChild(dot);
      lc.appendChild(document.createTextNode(layerLabel(f.layer)));
      chips.appendChild(lc);
    }
    card.appendChild(chips);

    if (f.type === 'peak') {
      var stats = el('div', 'stat-grid');
      addStat(stats, f.data.height != null ? f.data.height + ' studs' : '—', 'height');
      addStat(stats, (f.data.width || '?') + ' × ' + (f.data.depth || '?'), 'footprint');
      addStat(stats, String(f.data.tiers || 1), (f.data.tiers || 1) === 1 ? 'tier' : 'tiers');
      card.appendChild(stats);
    }

    if (f.summary) card.appendChild(el('p', 'feature-summary', f.summary));

    if (f.details.length) {
      var ul = el('ul', 'detail-list');
      f.details.forEach(function (d) { ul.appendChild(el('li', null, d)); });
      card.appendChild(ul);
    }

    if (f.type === 'marker' && f.data.destination) card.appendChild(renderDestination(f));
    if (f.type === 'marker' && f.data.approx) {
      card.appendChild(el('p', 'note-line', 'Approximate position: the marker is schematic and may drift a few studs.'));
    }

    var tracked = buildItemsForFeature(f.id);
    if (tracked.length) {
      var tb = el('div', 'tracked-block');
      tb.appendChild(el('h3', 'block-title', 'Tracked in'));
      var chipsWrap = el('div', 'tracked-chips');
      tracked.forEach(function (entry) {
        var chip = el('button', 'tracked-chip');
        chip.type = 'button';
        chip.title = 'Open this tracker item';
        var d = el('i');
        d.style.background = statusColor(entry.item.status);
        chip.appendChild(d);
        chip.appendChild(document.createTextNode(entry.item.title));
        chip.addEventListener('click', function () {
          state.expanded[entry.item.id] = true;
          setTab('tracker');
          renderTracker();
          var target = document.getElementById('track-item-' + entry.item.id);
          if (target && target.scrollIntoView) target.scrollIntoView({ block: 'center', behavior: 'smooth' });
        });
        chipsWrap.appendChild(chip);
      });
      tb.appendChild(chipsWrap);
      card.appendChild(tb);
    }

    var actions = el('div', 'card-actions');
    var focusBtn = el('button', 'small-btn primary', 'Focus on map');
    focusBtn.type = 'button';
    focusBtn.addEventListener('click', function () { focusFeature(f); });
    var clearBtn = el('button', 'small-btn', 'Clear selection');
    clearBtn.type = 'button';
    clearBtn.addEventListener('click', clearSelection);
    actions.appendChild(focusBtn);
    actions.appendChild(clearBtn);
    card.appendChild(actions);

    host.appendChild(card);
  }

  function buildItemsForFeature(id) {
    var out = [];
    var phases = (DATA.build && DATA.build.phases) || [];
    phases.forEach(function (ph) {
      (ph.items || []).forEach(function (it) {
        if ((it.refs || []).indexOf(id) >= 0) out.push({ phase: ph, item: it });
      });
    });
    return out;
  }

  function addStat(grid, value, label) {
    var cell = el('div', 'stat-cell');
    cell.appendChild(el('span', 'stat-value', value));
    cell.appendChild(el('span', 'stat-label', label));
    grid.appendChild(cell);
  }

  function renderDestination(f) {
    var d = f.data.destination;
    var block = el('div', 'dest-block');
    block.appendChild(el('h3', 'block-title', 'Travel destination'));
    var dl = el('dl', 'kv');
    function addKV(key, value, node) {
      dl.appendChild(el('dt', null, key));
      var dd = el('dd');
      if (node) dd.appendChild(node);
      else dd.textContent = value == null || value === '' ? '—' : String(value);
      dl.appendChild(dd);
    }
    addKV('id', d.id || f.data.id);
    addKV('Icon', d.Icon || 'pin');
    addKV('Order', typeof d.Order === 'number' ? '#' + d.Order : null);
    addKV('Yaw', typeof d.Yaw === 'number' ? d.Yaw + '°' : null);
    addKV('Position', Array.isArray(d.Position) ? '(' + d.Position[0] + ', ' + d.Position[1] + ')' : null);
    if (Array.isArray(d.AccentColor)) {
      var sw = el('span', 'swatch');
      sw.style.background = 'rgb(' + d.AccentColor.join(',') + ')';
      var holder = el('span');
      holder.appendChild(sw);
      holder.appendChild(document.createTextNode('rgb(' + d.AccentColor.join(', ') + ')'));
      addKV('Accent', null, holder);
    }
    if (d.DisplayName) addKV('Name', d.DisplayName);
    if (d.Subtitle) addKV('Subtitle', d.Subtitle);
    block.appendChild(dl);
    if (typeof d.Order === 'number') {
      block.appendChild(el('p', 'dest-note', 'Fast-travel order ' + d.Order + ' · arrives facing yaw ' + (d.Yaw || 0) + '°.'));
    }
    return block;
  }

  function renderSearchResults() {
    var wrap = $('#search-results');
    if (!wrap) return;
    var q = state.search.trim().toLowerCase();
    if (!q) { wrap.hidden = true; clear(wrap); return; }
    var matches = features.filter(function (f) { return featureSearchText(f).indexOf(q) >= 0; });
    matches.sort(function (a, b) {
      var an = a.name.toLowerCase(), bn = b.name.toLowerCase();
      var as = an.indexOf(q) === 0 ? 0 : an.indexOf(q) >= 0 ? 1 : 2;
      var bs = bn.indexOf(q) === 0 ? 0 : bn.indexOf(q) >= 0 ? 1 : 2;
      if (as !== bs) return as - bs;
      return an.localeCompare(bn);
    });
    wrap.hidden = false;
    clear(wrap);
    wrap.appendChild(el('div', 'result-head', matches.length + (matches.length === 1 ? ' feature' : ' features')));
    if (!matches.length) {
      wrap.appendChild(el('p', 'result-empty', 'No features match “' + state.search.trim() + '”.'));
      return;
    }
    matches.slice(0, 80).forEach(function (f) {
      var b = el('button', 'result-row');
      b.type = 'button';
      var dot = el('span', 'result-dot');
      dot.style.background = layerColor(f.layer);
      var txt = el('span', 'result-text');
      txt.appendChild(el('span', 'result-name', f.name));
      txt.appendChild(el('span', 'result-meta', kindLabel(f) + ' · ' + layerLabel(f.layer)));
      b.appendChild(dot);
      b.appendChild(txt);
      b.addEventListener('click', function () { selectFeature(f.id, { focus: true }); });
      wrap.appendChild(b);
    });
    if (matches.length > 80) wrap.appendChild(el('p', 'result-more', 'Showing the first 80 matches.'));
  }

  function renderExploreLegend() {
    var host = $('#explore-legend');
    if (!host) return;
    clear(host);
    host.appendChild(el('h3', 'block-title', 'Layer legend'));
    var ul = el('ul', 'mini-legend');
    (DATA.layers || []).forEach(function (l) {
      var li = el('li', state.layers[l.id] ? 'on' : 'off');
      var dot = el('span', 'legend-dot');
      dot.style.background = l.color;
      li.appendChild(dot);
      li.appendChild(el('span', null, l.label));
      ul.appendChild(li);
    });
    host.appendChild(ul);
    host.appendChild(el('p', 'legend-note', 'Toggle layers in Layers & Legend. Dimmed layers are hidden.'));
  }

  function countLayer(id) {
    var n = 0;
    (DATA.areas || []).forEach(function (a) { if (a.layer === id) n++; });
    (DATA.markers || []).forEach(function (m) { if (m.layer === id) n++; });
    (DATA.paths || []).forEach(function (p) { if (p.layer === id) n++; });
    if (id === 'mountains') n += (DATA.peaks || []).length;
    if (id === 'planning') n += (DATA.exclusions || []).length;
    if (id === 'expansion') n += (DATA.oceanBarriers || []).length;
    return n;
  }

  function renderLayerList() {
    var host = $('#layer-list');
    if (!host) return;
    clear(host);
    host.appendChild(el('h2', 'block-title', 'Layers'));
    host.appendChild(el('p', 'legend-note', 'Toggle what is drawn. Choices persist in this browser.'));

    var actions = el('div', 'layer-actions');
    var allBtn = el('button', 'small-btn', 'Show all');
    allBtn.type = 'button';
    allBtn.addEventListener('click', function () {
      (DATA.layers || []).forEach(function (l) { state.layers[l.id] = true; });
      saveLayers();
      renderLayerList();
      renderExploreLegend();
      requestRender();
    });
    var resetBtn = el('button', 'small-btn', 'Reset to defaults');
    resetBtn.type = 'button';
    resetBtn.addEventListener('click', function () {
      (DATA.layers || []).forEach(function (l) { state.layers[l.id] = !!l.default; });
      saveLayers();
      renderLayerList();
      renderExploreLegend();
      requestRender();
    });
    actions.appendChild(allBtn);
    actions.appendChild(resetBtn);
    host.appendChild(actions);

    (DATA.layers || []).forEach(function (l) {
      var row = el('label', 'layer-row');
      var sw = el('span', 'layer-swatch');
      sw.style.background = l.color;
      var txt = el('span', 'layer-text');
      txt.appendChild(el('span', 'layer-name', l.label));
      if (l.hint) txt.appendChild(el('span', 'layer-hint', l.hint));
      var count = el('span', 'layer-count', String(countLayer(l.id)));
      var swWrap = el('span', 'switch');
      var input = document.createElement('input');
      input.type = 'checkbox';
      input.checked = !!state.layers[l.id];
      input.setAttribute('aria-label', 'Show layer: ' + l.label);
      input.addEventListener('change', function () {
        state.layers[l.id] = input.checked;
        saveLayers();
        renderExploreLegend();
        requestRender();
      });
      var track = el('span', 'switch-track');
      swWrap.appendChild(input);
      swWrap.appendChild(track);
      row.appendChild(sw);
      row.appendChild(txt);
      row.appendChild(count);
      row.appendChild(swWrap);
      host.appendChild(row);
    });
  }

  function renderStatusLegend() {
    var host = $('#status-legend');
    if (!host) return;
    clear(host);
    host.appendChild(el('h2', 'block-title', 'Status legend'));
    Object.keys(DATA.statusColors || {}).forEach(function (key) {
      var s = DATA.statusColors[key];
      var row = el('div', 'status-row');
      var dot = el('span', 'status-dot');
      dot.style.background = s.color;
      row.appendChild(dot);
      row.appendChild(el('span', null, s.label));
      row.appendChild(el('span', 'status-code', key));
      host.appendChild(row);
    });
    host.appendChild(el('p', 'legend-note', 'Shapes marked in progress are the agreed build contract until the code lands.'));
  }

  function renderHelpNotes() {
    var host = $('#help-notes');
    if (!host) return;
    clear(host);
    host.appendChild(el('h2', 'block-title', 'How to read'));
    var ul = el('ul', 'help-list');
    function add(text) { ul.appendChild(el('li', null, text)); }
    function addCode(prefix, code, suffix) {
      var li = el('li');
      li.appendChild(document.createTextNode(prefix));
      li.appendChild(el('code', null, code));
      if (suffix) li.appendChild(document.createTextNode(suffix));
      ul.appendChild(li);
    }
    add('North is up: −Z is the coast and ocean; +Z is Heartwood Forest and the border ridge. +X is east.');
    add('Districts, lots, peaks, trails, forests and markers are all drawn from the same data file.');
    add('In-progress shapes use dashed outlines or hatching. They are the agreed build contract, not finished code.');
    add('Approximate markers use a dashed badge ring. Markers are schematic and not to scale.');
    addCode('Data source: ', 'docs/world-map-data.js', '.');
    addCode('Regenerate the static poster with ', 'node scripts/build-world-map.mjs', '.');
    add('Studio checks are saved in this browser only (localStorage) and are never written back to the repo.');
    add('Keyboard: arrow keys pan, + / − zoom, 0 fits the map. Search results and tracker refs focus the map.');
    host.appendChild(ul);
  }

  /* ====================================================================== *
   * Tracker
   * ====================================================================== */

  function phaseItems() {
    var items = [];
    ((DATA.build && DATA.build.phases) || []).forEach(function (ph) {
      (ph.items || []).forEach(function (it) { items.push({ phase: ph, item: it }); });
    });
    return items;
  }

  function renderTrackerProgress() {
    var host = $('#tracker-progress');
    if (!host) return;
    clear(host);
    var entries = phaseItems();
    var counts = { live: 0, wip: 0, planned: 0 };
    entries.forEach(function (e) {
      var s = e.item.status || 'planned';
      if (counts[s] == null) counts[s] = 0;
      counts[s]++;
    });
    var total = entries.length || 1;

    var card = el('div', 'tracker-summary');
    var top = el('div', 'summary-top');
    top.appendChild(el('h2', null, 'Build progress'));
    top.appendChild(el('span', null, entries.length + ' items'));
    card.appendChild(top);

    var bar = el('div', 'stacked-bar');
    ['live', 'wip', 'planned'].forEach(function (key) {
      if (!counts[key]) return;
      var seg = el('span');
      seg.style.width = (counts[key] / total * 100) + '%';
      seg.style.background = statusColor(key);
      seg.title = statusLabel(key) + ': ' + counts[key];
      bar.appendChild(seg);
    });
    card.appendChild(bar);

    var legend = el('div', 'stacked-legend');
    ['live', 'wip', 'planned'].forEach(function (key) {
      if (!counts[key]) return;
      var span = el('span');
      var i = el('i');
      i.style.background = statusColor(key);
      span.appendChild(i);
      span.appendChild(document.createTextNode(counts[key] + ' ' + statusLabel(key).toLowerCase()));
      legend.appendChild(span);
    });
    card.appendChild(legend);
    card.appendChild(el('p', 'summary-note', 'Expansion work is tracked as in progress. Studio checks below are manual visual checks, separate from build status.'));
    host.appendChild(card);
  }

  function renderPhases() {
    var host = $('#tracker-phases');
    if (!host) return;
    clear(host);
    ((DATA.build && DATA.build.phases) || []).forEach(function (ph) {
      var section = el('section', 'phase');
      var head = el('div', 'phase-head');
      var left = el('div');
      left.appendChild(el('h3', 'phase-title', ph.title || ph.id));
      if (ph.ref) left.appendChild(el('span', 'phase-ref', ph.ref));
      head.appendChild(left);
      head.appendChild(el('span', 'phase-count', (ph.items || []).length + ' items'));
      section.appendChild(head);
      if (ph.description) section.appendChild(el('p', 'phase-desc', ph.description));

      (ph.items || []).forEach(function (item) {
        var expanded = !!state.expanded[item.id];
        var art = el('article', 'track-item' + (expanded ? ' expanded' : ''));
        art.id = 'track-item-' + item.id;

        var btn = el('button', 'track-item-head');
        btn.type = 'button';
        btn.setAttribute('aria-expanded', expanded ? 'true' : 'false');
        btn.setAttribute('aria-controls', 'track-body-' + item.id);
        var dot = el('span', 'track-dot');
        dot.style.background = statusColor(item.status);
        btn.appendChild(dot);
        btn.appendChild(el('span', 'track-item-title', item.title || item.id));
        btn.appendChild(el('span', 'chev'));

        var summary = el('p', 'track-item-summary', item.summary || '');
        var body = el('div', 'track-item-body');
        body.id = 'track-body-' + item.id;
        body.hidden = !expanded;

        var chips = el('div', 'ref-chips');
        (item.refs || []).forEach(function (ref) {
          var f = featureById[ref];
          if (!f) return; // unknown refs are ignored gracefully
          var chip = el('button', 'ref-chip');
          chip.type = 'button';
          chip.title = 'Show ' + f.name + ' on the map';
          var i = el('i');
          i.style.background = layerColor(f.layer);
          chip.appendChild(i);
          chip.appendChild(document.createTextNode(f.name));
          chip.addEventListener('click', function () { selectFeature(f.id, { focus: true }); });
          chips.appendChild(chip);
        });
        if (chips.childNodes.length) body.appendChild(chips);
        else body.appendChild(el('p', 'checks-note', 'No map refs for this item.'));

        btn.addEventListener('click', function () {
          var next = !state.expanded[item.id];
          state.expanded[item.id] = next;
          art.classList.toggle('expanded', next);
          body.hidden = !next;
          btn.setAttribute('aria-expanded', next ? 'true' : 'false');
        });

        art.appendChild(btn);
        art.appendChild(summary);
        art.appendChild(body);
        section.appendChild(art);
      });
      host.appendChild(section);
    });
  }

  function renderStudioChecks() {
    var host = $('#studio-checks');
    if (!host) return;
    clear(host);
    var checks = (DATA.build && DATA.build.studioChecks) || [];
    var card = el('div', 'checks-card');
    var head = el('div', 'checks-head');
    head.appendChild(el('h3', null, 'Studio checks'));
    var count = el('span', 'checks-count');
    count.id = 'checks-count';
    head.appendChild(count);
    card.appendChild(head);
    card.appendChild(el('p', 'checks-note', 'Manual visual checks for Studio. Saved in this browser only (localStorage) — never written to the repo.'));

    var actions = el('div', 'checks-actions');
    var resetBtn = el('button', 'small-btn', 'Reset checks');
    resetBtn.type = 'button';
    var armed = false, timer = null;
    resetBtn.addEventListener('click', function () {
      if (!armed) {
        armed = true;
        resetBtn.textContent = 'Click again to reset';
        timer = setTimeout(function () {
          armed = false;
          resetBtn.textContent = 'Reset checks';
        }, 3200);
        return;
      }
      clearTimeout(timer);
      armed = false;
      resetBtn.textContent = 'Reset checks';
      state.checks = checks.map(function () { return false; });
      saveChecks();
      renderStudioChecks();
    });

    var copyBtn = el('button', 'small-btn', 'Copy status');
    copyBtn.type = 'button';
    copyBtn.addEventListener('click', function () {
      copyText(buildStatusText(), function (ok) {
        if (ok) {
          copyBtn.textContent = 'Copied';
          setTimeout(function () { copyBtn.textContent = 'Copy status'; }, 1800);
        } else {
          copyBtn.textContent = 'Select text below';
          showManualCopy(actions, buildStatusText(), function () {
            copyBtn.textContent = 'Copy status';
          });
        }
      });
    });
    actions.appendChild(resetBtn);
    actions.appendChild(copyBtn);
    card.appendChild(actions);

    var list = el('ul', 'check-list');
    checks.forEach(function (text, i) {
      var li = el('li');
      var label = el('label');
      var input = document.createElement('input');
      input.type = 'checkbox';
      input.checked = !!state.checks[i];
      input.setAttribute('aria-label', text);
      input.addEventListener('change', function () {
        state.checks[i] = input.checked;
        saveChecks();
        updateChecksCount();
      });
      label.appendChild(input);
      label.appendChild(el('span', null, text));
      li.appendChild(label);
      list.appendChild(li);
    });
    card.appendChild(list);
    host.appendChild(card);
    updateChecksCount();
  }

  function updateChecksCount() {
    var countEl = document.getElementById('checks-count');
    if (!countEl) return;
    var done = state.checks.filter(Boolean).length;
    countEl.textContent = done + ' / ' + checkTotal + ' checked';
  }

  function buildStatusText() {
    var lines = [];
    lines.push((META.title || 'Saltpine Cove') + ' · ' + (META.subtitle || 'World Build Map') + ' status');
    if (META.updated) lines.push('Updated ' + META.updated);
    lines.push('');
    lines.push('Build phases');
    ((DATA.build && DATA.build.phases) || []).forEach(function (ph) {
      var counts = { live: 0, wip: 0, planned: 0 };
      (ph.items || []).forEach(function (it) {
        var s = it.status || 'planned';
        counts[s] = (counts[s] || 0) + 1;
      });
      var bits = [];
      ['live', 'wip', 'planned'].forEach(function (k) { if (counts[k]) bits.push(counts[k] + ' ' + statusLabel(k).toLowerCase()); });
      lines.push('- ' + (ph.title || ph.id) + (ph.ref ? ' (' + ph.ref + ')' : '') + ': ' + bits.join(', '));
    });
    lines.push('');
    var done = state.checks.filter(Boolean).length;
    lines.push('Studio checks: ' + done + ' / ' + checkTotal + ' checked');
    ((DATA.build && DATA.build.studioChecks) || []).forEach(function (text, i) {
      lines.push('[' + (state.checks[i] ? 'x' : ' ') + '] ' + text);
    });
    return lines.join('\n');
  }

  function showManualCopy(anchor, text, onClose) {
    var existing = anchor.parentNode && anchor.parentNode.querySelector('.manual-copy');
    if (existing) existing.parentNode.removeChild(existing);
    var box = el('div', 'manual-copy');
    box.appendChild(el('p', 'checks-note', 'Clipboard is blocked in this browser. Select the text below and copy it manually.'));
    var ta = document.createElement('textarea');
    ta.className = 'manual-copy-text';
    ta.readOnly = true;
    ta.rows = 8;
    ta.value = text;
    var close = el('button', 'small-btn', 'Close');
    close.type = 'button';
    close.addEventListener('click', function () {
      if (box.parentNode) box.parentNode.removeChild(box);
      if (onClose) onClose();
    });
    box.appendChild(ta);
    box.appendChild(close);
    if (anchor.parentNode) anchor.parentNode.insertBefore(box, anchor.nextSibling);
    ta.focus();
    ta.select();
  }

  function copyText(text, cb) {
    function fallback() {
      try {
        var ta = document.createElement('textarea');
        ta.value = text;
        ta.setAttribute('readonly', '');
        ta.style.position = 'fixed';
        ta.style.top = '-1000px';
        ta.style.opacity = '0';
        document.body.appendChild(ta);
        ta.select();
        var ok = document.execCommand('copy');
        document.body.removeChild(ta);
        cb(ok);
      } catch (e) { cb(false); }
    }
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () { cb(true); }, fallback);
    } else {
      fallback();
    }
  }

  function renderTracker() {
    renderTrackerProgress();
    renderPhases();
    renderStudioChecks();
  }

  /* ====================================================================== *
   * Tabs
   * ====================================================================== */

  var tabButtons = Array.prototype.slice.call(document.querySelectorAll('.tab'));

  function setTab(id) {
    state.tab = id;
    tabButtons.forEach(function (t) {
      var on = t.getAttribute('data-tab') === id;
      t.setAttribute('aria-selected', on ? 'true' : 'false');
      t.tabIndex = on ? 0 : -1;
      var panel = document.getElementById('panel-' + t.getAttribute('data-tab'));
      if (panel) panel.hidden = !on;
    });
  }

  function wireTabs() {
    tabButtons.forEach(function (t, idx) {
      t.addEventListener('click', function () { setTab(t.getAttribute('data-tab')); });
      t.addEventListener('keydown', function (e) {
        var next = null;
        if (e.key === 'ArrowRight') next = (idx + 1) % tabButtons.length;
        else if (e.key === 'ArrowLeft') next = (idx - 1 + tabButtons.length) % tabButtons.length;
        else if (e.key === 'Home') next = 0;
        else if (e.key === 'End') next = tabButtons.length - 1;
        if (next == null) return;
        e.preventDefault();
        var btn = tabButtons[next];
        setTab(btn.getAttribute('data-tab'));
        btn.focus();
      });
    });
  }

  /* ====================================================================== *
   * Meta & boot
   * ====================================================================== */

  function formatDate(value) {
    if (!value) return '';
    var parts = String(value).split('-');
    if (parts.length === 3) {
      var d = new Date(Date.UTC(+parts[0], +parts[1] - 1, +parts[2]));
      try {
        return d.toLocaleDateString(undefined, { year: 'numeric', month: 'short', day: 'numeric', timeZone: 'UTC' });
      } catch (e) { /* ignore */ }
    }
    return value;
  }

  function renderMeta() {
    var kicker = $('#meta-kicker');
    var title = $('#meta-title');
    var sub = $('#meta-subtitle');
    var version = $('#meta-version');
    var updated = $('#meta-updated');
    var headline = $('#meta-headline');
    var source = $('#meta-source');
    if (kicker) kicker.textContent = META.kicker || '';
    if (title) title.textContent = META.title || 'Saltpine Cove';
    if (sub) sub.textContent = META.subtitle || 'World Build Map';
    if (version) {
      if (META.version) version.textContent = META.version;
      else version.hidden = true;
    }
    if (updated) updated.textContent = formatDate(META.updated);
    if (headline) headline.textContent = META.headline || '';
    if (source) source.textContent = META.sourceNote || '';
    document.title = (META.title || 'Saltpine Cove') + ' · ' + (META.subtitle || 'World Build Map');
  }

  function boot() {
    peaksSorted = (DATA.peaks || []).slice().sort(function (a, b) {
      var ab = a.kind === 'border' ? 0 : 1;
      var bb = b.kind === 'border' ? 0 : 1;
      return ab - bb;
    });
    markersSorted = (DATA.markers || []).slice().sort(function (a, b) {
      return markerPriority(a) - markerPriority(b);
    });

    renderMeta();
    renderLayerList();
    renderStatusLegend();
    renderHelpNotes();
    renderExploreLegend();
    renderSelectionCard();
    renderTracker();
    wireTabs();

    var zoomIn = $('#zoom-in');
    var zoomOut = $('#zoom-out');
    var fitBtn = $('#fit-map');
    if (zoomIn) zoomIn.addEventListener('click', function () { zoomAt(cssW / 2 || 1, cssH / 2 || 1, 1.3); });
    if (zoomOut) zoomOut.addEventListener('click', function () { zoomAt(cssW / 2 || 1, cssH / 2 || 1, 0.77); });
    if (fitBtn) fitBtn.addEventListener('click', fitMap);

    var search = $('#feature-search');
    if (search) {
      search.addEventListener('input', function () {
        state.search = search.value;
        renderSearchResults();
      });
      search.addEventListener('keydown', function (e) {
        if (e.key === 'Escape') {
          search.value = '';
          state.search = '';
          renderSearchResults();
        }
      });
    }

    if (canvas) {
      canvas.addEventListener('pointerdown', onPointerDown);
      canvas.addEventListener('pointermove', onPointerMove);
      canvas.addEventListener('pointerup', onPointerUp);
      canvas.addEventListener('pointercancel', onPointerCancel);
      canvas.addEventListener('pointerleave', onPointerLeave);
      canvas.addEventListener('wheel', onWheel, { passive: false });
      canvas.addEventListener('dblclick', onDoubleClick);
      canvas.addEventListener('keydown', onKeyDown);
      canvas.addEventListener('contextmenu', function (e) { e.preventDefault(); });
    }

    if (window.ResizeObserver && stage) {
      var ro = new ResizeObserver(function () { resizeCanvas(); });
      ro.observe(stage);
    } else {
      window.addEventListener('resize', resizeCanvas);
    }

    resizeCanvas();
    updateCoords(null);

    var hashId = readHashFeature();
    if (hashId && featureById[hashId]) {
      selectFeature(hashId, { focus: false, tab: false, noHash: true });
    }
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else boot();
})();

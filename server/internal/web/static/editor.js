// The circuit editor: a closed line of points on a map, things beside the
// road, and the circuit driven as any machine would show it.
'use strict';

(async () => {
  const $ = (id) => document.getElementById(id);
  await F1.ready;

  const blank = () => ({
    name: 'NEW CIRCUIT', theme: 'day',
    points: [[150, 500], [450, 500], [750, 500], [900, 380], [860, 220], [700, 130], [480, 170], [300, 110], [120, 180], [60, 340]]
      .map(([x, y]) => ({ x, y, h: 0 })),
    items: [{ kind: 'stand', at: 56, side: 0 }, { kind: 'sign', at: 200, side: 1, text: 'FUJI' }, { kind: 'tree', at: 400, side: 0, count: 6, every: 48 }],
  });

  let track = blank();
  let done = null;      // the circuit compiled
  let picked = -1;      // the picked point
  let placing = null;   // the kind of thing the next click on the road puts down
  let mine = null;      // {num, key}: a published circuit this page may change
  let carSlice = 0;

  const map = new F1.MapView($('map'));
  const screen = new F1.Screen($('screen'));
  F1.pickMachine($('machine'), $('note'), screen);
  screen.onstate = (st) => { carSlice = st.slice; paint(); };

  // the spline the server makes of the points, for finding where a click is
  const cr = (a, b, c, d, u) => 0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u);
  function nearest(wx, wy) {
    const p = track.points, n = p.length;
    let best = { d: 1e18, seg: 0 };
    for (let i = 0; i < n; i++) {
      const a = p[(i + n - 1) % n], b = p[i], c = p[(i + 1) % n], d = p[(i + 2) % n];
      for (let s = 0; s < 24; s++) {
        const u = s / 24, x = cr(a.x, b.x, c.x, d.x, u), y = cr(a.y, b.y, c.y, d.y, u);
        const dd = (x - wx) ** 2 + (y - wy) ** 2;
        if (dd < best.d) best = { d: dd, seg: i };
      }
    }
    return best;
  }
  function nearestSlice(wx, wy) {
    let best = 0, least = 1e18;
    done.line.forEach((q, s) => { const dd = (q[0] - wx) ** 2 + (q[1] - wy) ** 2; if (dd < least) { least = dd; best = s; } });
    return [best, Math.sqrt(least)];
  }

  function paint() {
    const ctx = map.draw(done, { car: screen.loaded ? carSlice : null });
    const px = devicePixelRatio;
    track.points.forEach((p, i) => {
      const [x, y] = map.toScreen(p.x, p.y);
      ctx.fillStyle = i === picked ? '#f0d020' : '#fff';
      ctx.strokeStyle = '#000'; ctx.lineWidth = 1.5 * px;
      ctx.beginPath(); ctx.arc(x, y, (i === picked ? 7 : 5) * px, 0, 7); ctx.fill(); ctx.stroke();
      if (p.h) { ctx.fillStyle = '#fff'; ctx.font = `${12 * px}px system-ui`; ctx.fillText(`${p.h} m`, x + 9 * px, y - 7 * px); }
    });
  }

  let timer = 0;
  function changed(now) {
    track.name = $('name').value.toUpperCase().slice(0, 12);
    track.theme = $('theme').value;
    done = F1.compile(track);
    const status = $('status');
    status.className = done.error ? 'bad' : '';
    status.textContent = done.error ? done.error.replace(/^track: /, 'Not yet a circuit: ')
      : `${done.metres} m round, ${done.runs.length} runs of road (255 at most), ${(done.things || []).length} things beside it.`;
    paint();
    // the screen takes the new circuit when the hand has been still a moment
    clearTimeout(timer);
    timer = setTimeout(() => { if (!done.error) screen.load(track); }, now ? 0 : 350);
  }

  function rows() {
    const body = $('items').tBodies[0];
    body.innerHTML = '';
    track.items.forEach((it, n) => {
      const tr = body.insertRow();
      const field = (html, get, set) => {
        const td = tr.insertCell();
        td.innerHTML = html;
        const el = td.firstChild;
        el.value = get();
        el.onchange = () => { set(el.value); changed(); };
      };
      field('<select><option>sign</option><option>tree</option><option>post</option><option>stand</option></select>', () => it.kind, (v) => { it.kind = v; });
      field('<input type="number" min="0" step="8">', () => it.at, (v) => { it.at = +v; });
      field('<select><option value="-1">left</option><option value="1">right</option><option value="0">both</option></select>', () => it.side, (v) => { it.side = +v; });
      field('<input type="text" maxlength="6">', () => it.text || '', (v) => { it.text = v.toUpperCase(); });
      field('<input type="number" min="1" max="64">', () => it.count || 1, (v) => { it.count = +v; });
      field('<input type="number" min="0" step="8">', () => it.every || 0, (v) => { it.every = +v; });
      const del = tr.insertCell().appendChild(document.createElement('button'));
      del.textContent = 'Take away';
      del.onclick = () => { track.items.splice(n, 1); rows(); changed(); };
    });
  }

  function show(t, fit) {
    track = t;
    track.items = track.items || [];
    track.points.forEach((p) => { p.h = p.h || 0; });
    picked = -1;
    $('name').value = track.name;
    $('theme').value = track.theme || 'day';
    $('height').value = '';
    if (fit) map.fit(track.points);
    rows();
    changed(true);
  }

  // the pointer on the map
  let drag = null;
  const canvas = $('map');
  canvas.addEventListener('pointerdown', (e) => {
    try { canvas.setPointerCapture(e.pointerId); } catch (err) { /* a made-up pointer has none to capture */ }
    const [sx, sy] = map.at(e), [wx, wy] = map.toWorld(sx, sy);
    const reach = 11 * devicePixelRatio;
    if (placing && done && !done.error) {
      const [slice, far] = nearestSlice(wx, wy);
      if (far * map.k < 60 * devicePixelRatio) {
        const p = done.line[slice], q = done.line[(slice + 1) % done.line.length];
        const right = (q[0] - p[0]) * (wy - p[1]) - (q[1] - p[1]) * (wx - p[0]) > 0;
        const it = { kind: placing, at: slice * 8, side: right ? 1 : -1 };
        if (placing === 'sign') it.text = 'FUJI';
        track.items.push(it);
        rows(); changed();
      }
      setPlacing(null);
      return;
    }
    const hit = track.points.findIndex((p) => { const [x, y] = map.toScreen(p.x, p.y); return Math.hypot(x - sx, y - sy) < reach; });
    if (hit >= 0) {
      picked = hit;
    } else {
      const near = nearest(wx, wy);
      if (Math.sqrt(near.d) * map.k < reach) { // on the road: a new point
        track.points.splice(near.seg + 1, 0, { x: Math.round(wx), y: Math.round(wy), h: track.points[near.seg].h });
        picked = near.seg + 1;
        changed();
      } else {
        drag = { pan: true, sx, sy, ox: map.ox, oy: map.oy };
        return;
      }
    }
    $('height').value = track.points[picked].h;
    drag = { point: picked };
    paint();
  });
  canvas.addEventListener('pointermove', (e) => {
    if (!drag) return;
    const [sx, sy] = map.at(e);
    if (drag.pan) {
      map.ox = drag.ox + sx - drag.sx; map.oy = drag.oy + sy - drag.sy;
      paint();
      return;
    }
    const [wx, wy] = map.toWorld(sx, sy);
    track.points[drag.point].x = Math.round(wx);
    track.points[drag.point].y = Math.round(wy);
    changed();
  });
  canvas.addEventListener('pointerup', () => { drag = null; });
  canvas.addEventListener('wheel', (e) => {
    e.preventDefault();
    const [sx, sy] = map.at(e), [wx, wy] = map.toWorld(sx, sy);
    map.k *= e.deltaY < 0 ? 1.15 : 1 / 1.15;
    map.ox = sx - wx * map.k; map.oy = sy - wy * map.k;
    paint();
  }, { passive: false });
  window.addEventListener('keydown', (e) => {
    if ((e.key === 'Delete' || e.key === 'Backspace') && picked >= 0 && !/INPUT|SELECT/.test(document.activeElement.tagName) && track.points.length > 4) {
      track.points.splice(picked, 1);
      picked = -1;
      changed();
    }
  });
  window.addEventListener('resize', paint);

  function setPlacing(kind) {
    placing = kind;
    document.querySelectorAll('button[data-kind]').forEach((b) => b.classList.toggle('on', b.dataset.kind === kind));
    $('hint').textContent = kind ? `Click beside the road where the ${kind} goes.` : '';
  }
  document.querySelectorAll('button[data-kind]').forEach((b) => { b.onclick = () => setPlacing(placing === b.dataset.kind ? null : b.dataset.kind); });
  $('name').oninput = () => changed();
  $('theme').onchange = () => changed(true);
  $('fit').onclick = () => { map.fit(track.points); paint(); };
  $('height').onchange = () => { if (picked >= 0) { track.points[picked].h = +$('height').value || 0; changed(); } };
  $('auto').onclick = () => { screen.auto = !screen.auto; $('auto').classList.toggle('on', screen.auto); if (!screen.auto) $('screen').focus(); };
  $('here').onclick = () => {
    if (picked < 0 || !done || done.error) return;
    screen.place(nearestSlice(track.points[picked].x, track.points[picked].y)[0]);
  };

  // the library
  async function list() {
    const all = await (await fetch('api/tracks')).json();
    $('tracks').innerHTML = '';
    for (const t of all) $('tracks').add(new Option(`${t.num}  ${t.name}  (${t.metres} m)`, t.num));
  }
  const told = (text) => { $('told').textContent = text; };
  function own(num, key) {
    mine = num ? { num, key } : null;
    $('publish').textContent = mine ? `Save circuit ${mine.num}` : 'Publish';
    if (mine) {
      history.replaceState(null, '', `#num=${num}&key=${key}`);
      try { localStorage.setItem('f1-edit-' + num, key); } catch (e) { /* no storage */ }
    } else {
      history.replaceState(null, '', location.pathname);
    }
  }
  $('open').onclick = async () => {
    show(await (await fetch('api/tracks/' + $('tracks').value)).json(), true);
    own(null);
    told('A copy: publishing it makes a new circuit.');
  };
  $('new').onclick = () => { show(blank(), true); own(null); told(''); };
  $('publish').onclick = async () => {
    if (!done || done.error) { told('It is not yet a circuit.'); return; }
    const body = JSON.stringify(track);
    const r = mine
      ? await fetch('api/tracks/' + mine.num, { method: 'PUT', headers: { 'X-F1-Key': mine.key }, body })
      : await fetch('api/tracks', { method: 'POST', body });
    const answer = await r.json();
    if (!r.ok) { told(answer.error || 'The server would not take it.'); return; }
    if (!mine) own(answer.num, answer.key);
    told(`Circuit ${mine.num} is in the library: a room's host picks it by that number. Keep this page's address to change it later.`);
    await list();
    $('tracks').value = mine.num;
  };

  await list();
  const hash = new URLSearchParams(location.hash.slice(1));
  if (hash.get('num')) {
    const r = await fetch('api/tracks/' + hash.get('num'));
    if (r.ok) {
      show(await r.json(), true);
      own(+hash.get('num'), hash.get('key') || '');
      told(`Circuit ${mine.num}, open to change.`);
    } else {
      show(blank(), true);
    }
  } else {
    show(blank(), true);
  }
  window.f1ready = true;
  window.f1debug = { get track() { return track; }, get done() { return done; }, screen, map };
})();

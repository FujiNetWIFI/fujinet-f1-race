// What the editor and the viewer share: the renderer (f1.wasm), a screen
// that drives a circuit on any machine's look, and the map.
'use strict';

const F1 = (() => {
  let api = null;
  const ready = (async () => {
    const go = new Go();
    const res = await WebAssembly.instantiateStreaming(fetch('f1.wasm'), go.importObject);
    go.run(res.instance);
    api = globalThis.f1;
    for (const name of ['h19', 'osi']) { // the two looks that need a character ROM, where the server has one
      try {
        const r = await fetch('rom/' + name);
        if (r.ok) api.rom(name, new Uint8Array(await r.arrayBuffer()));
      } catch (e) { /* not there */ }
    }
    return api;
  })();

  const compile = (src) => JSON.parse(api.compile(JSON.stringify(src)));
  const machines = () => JSON.parse(api.machines());

  // A screen: a canvas that shows the circuit being driven on a machine.
  class Screen {
    constructor(canvas) {
      this.canvas = canvas;
      this.machine = 'vga';
      this.auto = true;
      this.keys = {};
      this.steer = 0;
      this.acc = 0;
      this.undrawn = 99;
      this.last = 0;
      this.state = null;
      this.onstate = null;
      this.small = document.createElement('canvas');
      this.fps = 60;
      canvas.tabIndex = 0;
      canvas.addEventListener('keydown', (e) => this.key(e, true));
      canvas.addEventListener('keyup', (e) => this.key(e, false));
      requestAnimationFrame((t) => this.frame(t));
    }
    key(e, down) {
      const k = { ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down', ' ': 'brake' }[e.key];
      if (!k) return;
      e.preventDefault();
      if (down && !this.keys[k] && (k === 'up' || k === 'down')) this[k + 'Edge'] = true;
      this.keys[k] = down;
    }
    load(src) {
      const err = api.load(JSON.stringify(src));
      this.loaded = err === '';
      this.undrawn = 99;
      return err;
    }
    place(slice) { api.place(slice); this.undrawn = 99; }
    setMachine(name, fps) { this.machine = name; this.fps = fps; this.undrawn = 99; }
    frame(t) {
      requestAnimationFrame((t2) => this.frame(t2));
      if (!api || !this.loaded) return;
      this.acc += Math.min(100, t - this.last) * 60 / 1000;
      this.last = t;
      const steps = Math.min(8, Math.floor(this.acc));
      this.acc -= Math.floor(this.acc);
      if (steps > 0 && !this.paused) {
        const steer = this.keys.left ? -32 : this.keys.right ? 32 : 0;
        // one button: the throttle is on unless you brake; up is a lower gear, down a higher
        const s = api.step(steps, steer, !this.keys.brake, !!this.keys.brake, !!this.downEdge, !!this.upEdge, this.auto);
        this.upEdge = this.downEdge = false;
        this.state = JSON.parse(s);
        this.undrawn += steps;
        if (this.onstate) this.onstate(this.state);
      }
      if (this.undrawn < 60 / this.fps) return;
      this.undrawn = 0;
      const pic = api.draw(this.machine);
      if (!pic) return;
      const w = pic.w, h = pic.h;
      if (this.small.width !== w || this.small.height !== h) { this.small.width = w; this.small.height = h; }
      const img = new ImageData(new Uint8ClampedArray(pic.data), w, h);
      this.small.getContext('2d').putImageData(img, 0, 0);
      // as the tube shows it: a pixel `aspect` times as wide as it is tall, in a box of four by three
      const box = this.canvas.getBoundingClientRect();
      const cw = Math.round(box.width * devicePixelRatio), ch = Math.round(box.height * devicePixelRatio);
      if (this.canvas.width !== cw || this.canvas.height !== ch) { this.canvas.width = cw; this.canvas.height = ch; }
      const k = Math.min(cw / (w * pic.aspect), ch / h);
      const dw = w * pic.aspect * k, dh = h * k;
      const ctx = this.canvas.getContext('2d');
      ctx.imageSmoothingEnabled = false;
      ctx.fillStyle = '#000';
      ctx.fillRect(0, 0, cw, ch);
      ctx.drawImage(this.small, (cw - dw) / 2, (ch - dh) / 2, dw, dh);
    }
  }

  // The map: a view of the plane (metres) on a canvas.
  class MapView {
    constructor(canvas) { this.canvas = canvas; this.k = 1; this.ox = 0; this.oy = 0; }
    size() {
      const box = this.canvas.getBoundingClientRect();
      const w = Math.round(box.width * devicePixelRatio), h = Math.round(box.height * devicePixelRatio);
      if (this.canvas.width !== w || this.canvas.height !== h) { this.canvas.width = w; this.canvas.height = h; }
      return [w, h];
    }
    fit(points) {
      const [w, h] = this.size();
      let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
      for (const p of points) { x0 = Math.min(x0, p.x); y0 = Math.min(y0, p.y); x1 = Math.max(x1, p.x); y1 = Math.max(y1, p.y); }
      this.k = Math.min(w / (x1 - x0 + 160), h / (y1 - y0 + 160));
      this.ox = w / 2 - (x0 + x1) / 2 * this.k;
      this.oy = h / 2 - (y0 + y1) / 2 * this.k;
    }
    toScreen(x, y) { return [x * this.k + this.ox, y * this.k + this.oy]; }
    toWorld(sx, sy) { return [(sx - this.ox) / this.k, (sy - this.oy) / this.k]; }
    // the pointer's place on the canvas, in its own pixels
    at(e) {
      const box = this.canvas.getBoundingClientRect();
      return [(e.clientX - box.left) * devicePixelRatio, (e.clientY - box.top) * devicePixelRatio];
    }
    // draw the circuit: its road, the sharper a bend the warmer; the line; the things beside it; the car
    draw(done, opts = {}) {
      const [w, h] = this.size();
      const ctx = this.canvas.getContext('2d');
      const px = devicePixelRatio;
      ctx.fillStyle = '#1f5a2a';
      ctx.fillRect(0, 0, w, h);
      if (!done || !done.line) return ctx;
      const line = done.line, n = line.length;
      ctx.lineCap = 'round';
      ctx.lineWidth = Math.max(5 * px, 11 * this.k);
      for (let s = 0; s < n; s++) {
        const [ax, ay] = this.toScreen(line[s][0], line[s][1]);
        const [bx, by] = this.toScreen(line[(s + 1) % n][0], line[(s + 1) % n][1]);
        const bend = Math.abs(done.curve[s]);
        ctx.strokeStyle = `rgb(${112 + 20 * bend},${112 - 8 * bend},${112 - 8 * bend})`;
        ctx.beginPath(); ctx.moveTo(ax, ay); ctx.lineTo(bx, by); ctx.stroke();
      }
      const side = (s, d) => { // a place d pixels to the right of slice s
        const p = line[s % n], q = line[(s + 1) % n];
        const len = Math.hypot(q[0] - p[0], q[1] - p[1]) || 1;
        const [x, y] = this.toScreen(p[0], p[1]);
        return [x - (q[1] - p[1]) / len * d, y + (q[0] - p[0]) / len * d];
      };
      // the line, and which way round
      ctx.strokeStyle = '#fff'; ctx.lineWidth = 3 * px;
      let [ax, ay] = side(0, -12 * px), [bx, by] = side(0, 12 * px);
      ctx.beginPath(); ctx.moveTo(ax, ay); ctx.lineTo(bx, by); ctx.stroke();
      [ax, ay] = side(2, -5 * px); [bx, by] = side(2, 5 * px);
      const [cx, cy] = this.toScreen(line[4 % n][0], line[4 % n][1]);
      ctx.fillStyle = '#f0d020';
      ctx.beginPath(); ctx.moveTo(ax, ay); ctx.lineTo(bx, by); ctx.lineTo(cx, cy); ctx.fill();
      const colour = { sign: '#f0d020', tree: '#0c3a14', post: '#ff5050', stand: '#c8c8d0', arrow: '#ffffff', gantry: '#ffffff' };
      for (const th of done.things || []) {
        if (th.side === 0) continue;
        const [x, y] = side(th.slice, th.side * 13 * px);
        ctx.fillStyle = colour[th.kind] || '#fff';
        ctx.beginPath();
        if (th.kind === 'tree') ctx.arc(x, y, 3.5 * px, 0, 7); else ctx.rect(x - 2.5 * px, y - 2.5 * px, 5 * px, 5 * px);
        ctx.fill();
      }
      if (opts.car != null) {
        const [x, y] = this.toScreen(line[opts.car % n][0], line[opts.car % n][1]);
        ctx.fillStyle = '#e02828'; ctx.strokeStyle = '#fff'; ctx.lineWidth = 2 * px;
        ctx.beginPath(); ctx.arc(x, y, 5 * px, 0, 7); ctx.fill(); ctx.stroke();
      }
      return ctx;
    }
  }

  // fill a <select> with the machines, and tell when one is picked
  function pickMachine(select, note, screen) {
    const list = machines();
    select.innerHTML = '';
    for (const m of list) select.add(new Option(m.title, m.name));
    const pick = () => {
      const m = list.find((x) => x.name === select.value);
      screen.setMachine(m.name, m.fps);
      note.textContent = `${m.w} by ${m.h}, ${m.fps} pictures a second. ${m.note}`;
    };
    select.value = list.some((m) => m.name === 'atari') ? 'atari' : list[0].name;
    select.onchange = pick;
    pick();
  }

  return { ready, compile, machines, Screen, MapView, pickMachine };
})();

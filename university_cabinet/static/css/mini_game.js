(() => {
  'use strict';
  const W = 160, H = 90, GROUND = 74, PX = 48, SIZE = 16;
  const WIN_TIME = 15, START_GAP = 30, END_GAP = 14, HIT_PENALTY = 9;
  const GRAVITY = 520, JUMP_V = 190;
  const $ = id => document.getElementById(id);
  const canvas = $('game'), ctx = canvas.getContext('2d');
  ctx.imageSmoothingEnabled = false;
  const ui = { time: $('time'), score: $('score'), bar: $('barFill'), ready: $('ready'),
               over: $('over'), win: $('win'), overScore: $('overScore'), winScore: $('winScore'), stage: $('stage') };
  const SPRITE_DIR = '/static/css/images/';
  const sprites = {};
  ['player', 'chaser', 'obstacle_1', 'obstacle_2', 'obstacle_3'].forEach(n => {
    const img = new Image();
    img.onload = () => { sprites[n] = img; };
    img.src = SPRITE_DIR + n + '.png';
  });
  const OBST = [{ n: 'obstacle_1', w: 10, h: 12, c: '#666' },
                { n: 'obstacle_2', w: 8, h: 16, c: '#333' },
                { n: 'obstacle_3', w: 14, h: 8, c: '#999' }];
  const obstSize = o => { const i = sprites[o.t.n]; return i ? [i.width, i.height] : [o.t.w, o.t.h]; };
  function drawChar(name, x, y, frame, color) {
    const img = sprites[name];
    if (!img) { ctx.fillStyle = color; ctx.fillRect(Math.round(x) + 2, Math.round(y) + 2, 12, 14); return; }
    const frames = Math.max(1, Math.round(img.width / img.height)), fw = img.width / frames;
    ctx.drawImage(img, (frame % frames) * fw, 0, fw, img.height,
                  Math.round(x), Math.round(y + SIZE - img.height), fw, img.height);
  }
  let state = 'ready', t, anim = 0, last = performance.now();
  let score, cleared, scroll, speed, nextGap, obstacles, y, vy, gap, penalty, invul, shake, parts, clouds;
  const reduceMotion = matchMedia('(prefers-reduced-motion: reduce)').matches;
  function reset() {
    t = 0; score = 0; cleared = 0; scroll = 0; speed = 80; nextGap = 90; obstacles = []; y = 0; vy = 0;
    gap = START_GAP; penalty = 0; invul = 0; shake = 0; parts = [];
    clouds = [{ x: 20, y: 14, w: 22 }, { x: 80, y: 26, w: 16 }, { x: 130, y: 10, w: 26 }];
  }
  reset();
  function puff(x, yy, n) {
    for (let i = 0; i < n; i++)
      parts.push({ x, y: yy, vx: (Math.random() - 0.7) * 40, vy: -Math.random() * 25, life: 0.4 });
  }
  function press() {
    if (state === 'ready') { start(); return; }
    if (state === 'playing' && y === 0) { vy = JUMP_V; puff(PX + 6, GROUND - 1, 3); }
  }
  function start() { reset(); state = 'playing'; ui.ready.hidden = ui.over.hidden = ui.win.hidden = true; }
  function finish(result) {
    state = result;
    const s = String(score).padStart(5, '0');
    ui.overScore.textContent = ui.winScore.textContent = s;
    const box = result === 'win' ? ui.win : ui.over;
    box.hidden = false;
    const b = box.querySelector('button'); if (b) b.focus({ preventScroll: true });
  }
  function update(dt) {
    t += dt;
    speed = 80 + 20 * (t / WIN_TIME);
    scroll += speed * dt;
    if (y > 0 || vy > 0) {
      vy -= GRAVITY * dt; y += vy * dt;
      if (y <= 0) { y = 0; vy = 0; puff(PX + 6, GROUND - 1, 4); }
    }
    invul = Math.max(0, invul - dt);
    shake = Math.max(0, shake - dt);
    const last = obstacles[obstacles.length - 1];
    if (t > 0.8 && (!last || last.x < W - nextGap)) {
      obstacles.push({ x: W + 4, t: OBST[Math.floor(Math.random() * OBST.length)], done: false });
      nextGap = 80 + Math.random() * 50;
    }
    const pl = PX + 4, pr = PX + 12, pb = GROUND - y - 1, pt = pb - 12;
    for (const o of obstacles) {
      o.x -= speed * dt;
      const [w, h] = obstSize(o);
      if (!o.done && invul <= 0 && pr > o.x + 1 && pl < o.x + w - 1 && pb > GROUND - h + 1 && pt < GROUND - 1) {
        o.done = true; o.hit = true; penalty += HIT_PENALTY; invul = 0.9; shake = 0.2;
        puff(o.x + w / 2, GROUND - h / 2, 6);
      } else if (!o.done && o.x + w < pl) { o.done = true; cleared++; }
    }
    obstacles = obstacles.filter(o => o.x > -30 && !o.hit);
    const base = START_GAP - (START_GAP - END_GAP) * Math.min(t / WIN_TIME, 1);
    gap += (base - penalty - gap) * Math.min(1, dt * 6);  
    clouds.forEach(c => { c.x -= speed * 0.15 * dt; if (c.x + c.w < 0) c.x = W + 4; });
    parts.forEach(p => { p.x += p.vx * dt; p.y += p.vy * dt; p.life -= dt; });
    parts = parts.filter(p => p.life > 0);
    score = Math.floor(t * 10) + cleared * 50;
    if (gap <= 1) { finish('over'); }
    else if (t >= WIN_TIME) { t = WIN_TIME; finish('win'); }
  }
  function render() {
    ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, W, H);
    ctx.save();
    if (shake > 0 && !reduceMotion) ctx.translate(Math.round((Math.random() - 0.5) * 3), 0);
    ctx.fillStyle = '#e4e4e4';
    clouds.forEach(c => { ctx.fillRect(Math.round(c.x), c.y, c.w, 3); ctx.fillRect(Math.round(c.x) + 4, c.y - 2, c.w - 9, 2); });
    ctx.fillStyle = '#000'; ctx.fillRect(0, GROUND, W, 1);
    for (let x = -(scroll % 12); x < W; x += 12) {
      ctx.fillStyle = '#888'; ctx.fillRect(Math.round(x), GROUND + 4, 5, 1);
      ctx.fillStyle = '#bbb'; ctx.fillRect(Math.round(x) + 6, GROUND + 8, 3, 1);
    }
    obstacles.forEach(o => {
      const [w, h] = obstSize(o), img = sprites[o.t.n];
      if (img) ctx.drawImage(img, Math.round(o.x), GROUND - h);
      else { ctx.fillStyle = o.t.c; ctx.fillRect(Math.round(o.x), GROUND - h, w, h); }
    });
    const f = Math.floor(anim * 8), hop = Math.floor(anim * 8) % 2;
    drawChar('chaser', PX - SIZE - gap, GROUND - SIZE - hop, f, '#000');
    const blinkOff = invul > 0 && Math.floor(anim * 14) % 2 === 0;
    if (!blinkOff) drawChar('player', PX, GROUND - SIZE - y, y > 0 ? 0 : f, '#000');
    parts.forEach(p => { ctx.fillStyle = p.life > 0.2 ? '#999' : '#ccc'; ctx.fillRect(Math.round(p.x), Math.round(p.y), 2, 2); });
    ctx.restore();
    ui.time.textContent = t.toFixed(1);
    ui.score.textContent = String(score).padStart(5, '0');
    ui.bar.style.width = (t / WIN_TIME * 100) + '%';
  }
  function loop(now) {
    const dt = Math.min((now - last) / 1000, 1 / 30);   
    last = now; anim += dt;
    if (state === 'playing') update(dt);
    render();
    requestAnimationFrame(loop);
  }
  ui.stage.addEventListener('pointerdown', e => {
    if (e.target.closest('button')) return;
    e.preventDefault(); press();
  });
  document.querySelectorAll('[data-restart]').forEach(b => b.addEventListener('click', start));
  document.addEventListener('keydown', e => {
    if (e.target.closest && e.target.closest('button')) return;
    if (e.code === 'Space' || e.code === 'ArrowUp') { e.preventDefault(); press(); }
    else if (e.code === 'Enter' && (state === 'over' || state === 'win')) start();
  });
  function fit() {
    const s = Math.max(1, Math.min(4, Math.floor(Math.min(innerWidth - 38, 680) / W), Math.floor((innerHeight - 190) / H)));
    canvas.style.width = W * s + 'px'; canvas.style.height = H * s + 'px';
  }
  addEventListener('resize', fit); fit();
  requestAnimationFrame(loop);
})();
// CABIN CARE · 움직이는 밤하늘 (시연 브랜치, UI_SPEC 7.5-2)
// 동영상·GIF 파일 없이 캔버스에 코드로 그린다 → 용량 0, 저작권 걱정 없음, 카드 기울기에 맞춰 깊이감 있게 움직임.
// 디자인 스튜디오(docs/design/ticket_studio.html)와 QR 티켓 화면(qr-web/index.html)이 이 파일 하나를 같이 쓴다.
//   const sky = CabinSky(canvas, 'meteor' | 'clouds' | 'day', { amount: 1, meteor: { style: 'dream', rate: 2, ... } });  sky.setTilt(x, y);  sky.stop();
//   meteor = 유성우 밤하늘, clouds = 구름 위 밤하늘(창밖), day = 맑고 푸른 낮 하늘 속 구름 사이를 나는 풍경
(function () {
  const still = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

  // 같은 결과가 나오는 난수 (그릴 때마다 별 위치가 바뀌지 않게)
  function rng(seed) { let s = seed >>> 0 || 1; return () => ((s = (s * 1664525 + 1013904223) >>> 0) / 4294967296); }

  // 유성 모양 기본값 세트 (classic = 빠르고 가는 선, slow = 천천히 길게, dream = 천천히 + 빛 번짐·금빛 꼬리·반짝이 가루)
  const METEOR_PRESETS = {
    classic: { speed: 1, life: 1, len: 1, width: 1.6, glow: 8, head: 0, curve: 0, dust: 0, color: 'white' },
    slow: { speed: 0.42, life: 2.3, len: 1.5, width: 1.8, glow: 10, head: 0, curve: 0, dust: 0, color: 'white' },
    dream: { speed: 0.38, life: 2.6, len: 1.7, width: 2, glow: 16, head: 1, curve: 0.18, dust: 0.6, color: 'gold' },
  };

  function CabinSky(canvas, kind, opt = {}) {
    const ctx = canvas.getContext('2d');
    const amount = opt.amount ?? 1;
    // 유성 설정 — style(기본값 세트)을 고른 뒤 아래 값들을 하나씩 덮어쓸 수 있음 (디자인 스튜디오 '유성' 칸과 같은 이름)
    //   rate 빈도 배수(1 = 평균 2.1초마다) / speed 속도 배수 / life 머무는 시간 배수 / len 꼬리 길이 배수 / width 굵기(px)
    //   glow 꼬리 빛 번짐(px) / head 머리 빛(0~1) / curve 휘어짐 / dust 반짝이 가루(0~1) / color 'white' | 'gold' | 'rose' | 'aqua'
    const mo = opt.meteor || {};
    const MS = { ...(METEOR_PRESETS[mo.style || opt.meteorStyle] || METEOR_PRESETS.classic), ...Object.fromEntries(Object.entries(mo).filter(([, v]) => v !== undefined && v !== null && v !== '')) };
    const meteorRate = mo.rate ?? opt.meteorRate ?? 1;
    const MC = { white: ['255,255,255', '200,220,255', '160,190,255', '190,215,255'], gold: ['255,252,240', '255,226,160', '200,170,255', '255,220,150'],
      rose: ['255,245,248', '255,190,215', '200,160,255', '255,190,220'], aqua: ['240,255,252', '150,240,230', '140,180,255', '160,240,235'] }[MS.color] || null;
    let dust = []; // 유성이 지나간 자리에 남는 반짝이 가루
    let W = 0, H = 0, dpr = 1, raf = 0, last = performance.now(), tx = 0, ty = 0, alive = true;
    let stars = [], meteors = [], nextMeteor = 0, clouds = [];

    function resize() {
      const r = canvas.getBoundingClientRect();
      dpr = Math.min(2, devicePixelRatio || 1);
      W = Math.max(1, r.width); H = Math.max(1, r.height);
      // 부모가 확대·축소(transform/zoom)돼 있어도 캔버스 자체 크기(offset) 기준
      W = canvas.offsetWidth || W; H = canvas.offsetHeight || H;
      canvas.width = Math.round(W * dpr); canvas.height = Math.round(H * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      build();
    }

    function build() {
      const rand = rng(kind === 'meteor' ? 7 : 11);
      const n = Math.round((W * H) / (kind === 'meteor' ? 700 : 1300) * Math.max(0.3, amount));
      stars = kind === 'day' ? [] : Array.from({ length: n }, () => ({ x: rand() * W, y: rand() * H * (kind === 'clouds' ? 0.62 : 1), r: 0.35 + rand() * rand() * 1.3, p: rand() * 6.28, s: 0.6 + rand() * 1.6, d: 0.3 + rand() * 0.7 }));
      if (kind === 'day') {
        clouds = [0, 1, 2, 3].map(layer => {
          const r2 = rng(200 + layer);
          const puffs = Array.from({ length: 3 + layer }, () => ({
            x: r2() * W * 1.8,
            y: H * (0.12 + r2() * 0.86),
            rx: W * (0.08 + r2() * 0.10) * (1 + layer * 0.45),
            ry: H * (0.022 + r2() * 0.025) * (1 + layer * 0.4),
          }));
          return { layer, puffs, speed: [10, 22, 42, 75][layer], off: 0 };
        });
      } else if (kind === 'clouds') {
        // 구름 세 겹 (먼 것은 느리고 위쪽, 가까운 것은 빠르고 아래쪽)
        clouds = [0, 1, 2].map(layer => {
          const r2 = rng(100 + layer);
          const puffs = Array.from({ length: 16 + layer * 6 }, () => ({ x: r2() * W * 1.6, y: H * (0.6 + layer * 0.12) + (r2() - 0.5) * H * 0.08, rx: W * (0.12 + r2() * 0.18) * (1 + layer * 0.35), ry: H * (0.035 + r2() * 0.04) * (1 + layer * 0.4) }));
          return { layer, puffs, speed: [5, 11, 20][layer], off: 0 };
        });
      }
    }

    function spawnMeteor(now) {
      const rand = Math.random;
      const ang = (200 + rand() * 25) * Math.PI / 180; // 오른쪽 위 → 왼쪽 아래
      const speed = (520 + rand() * 420) * Math.min(1.4, Math.max(0.6, W / 320));
      meteors.push({ x: W * (0.35 + rand() * 0.75), y: -10 + rand() * H * 0.35, vx: Math.cos(ang) * speed * MS.speed, vy: -Math.sin(ang) * speed * MS.speed, len: (70 + rand() * 110) * MS.len, life: 0, max: (0.9 + rand() * 0.6) * MS.life, bend: (rand() - 0.5) * MS.curve, dustT: 0 });
      nextMeteor = now + (900 + rand() * 2400) / Math.max(0.3, amount) / Math.max(0.2, meteorRate);
    }

    function drawSky() {
      const g = ctx.createLinearGradient(0, 0, 0, H);
      if (kind === 'meteor') { g.addColorStop(0, '#03050c'); g.addColorStop(0.55, '#070b1c'); g.addColorStop(1, '#0d1430'); }
      else if (kind === 'day') { g.addColorStop(0, '#1f6fc4'); g.addColorStop(0.45, '#4f9fe3'); g.addColorStop(1, '#a8d8f6'); }
      else { g.addColorStop(0, '#040714'); g.addColorStop(0.5, '#0b1530'); g.addColorStop(1, '#16264a'); }
      ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
    }

    function drawStars(t) {
      for (const s of stars) {
        const tw = 0.55 + 0.45 * Math.sin(t * s.s + s.p);
        ctx.globalAlpha = Math.max(0, Math.min(1, tw * (0.5 + s.r / 2)));
        ctx.fillStyle = '#fff';
        ctx.beginPath(); ctx.arc(s.x + tx * 6 * s.d, s.y + ty * 5 * s.d, s.r, 0, 6.283); ctx.fill();
      }
      ctx.globalAlpha = 1;
    }

    function drawMeteors(dt, now) {
      if (now >= nextMeteor) spawnMeteor(now);
      meteors = meteors.filter(m => m.life < m.max);
      ctx.lineCap = 'round';
      for (const m of meteors) {
        m.life += dt;
        // 느린 모양은 처음엔 조금 빠르다가 끝으로 갈수록 느려지며 스르르 사라짐
        const slowDown = MS.speed < 1 ? 1.25 - 0.6 * (m.life / m.max) : 1;
        if (m.bend) { const a = m.bend * dt, c = Math.cos(a), sn = Math.sin(a); const vx = m.vx * c - m.vy * sn; m.vy = m.vx * sn + m.vy * c; m.vx = vx; }
        m.x += m.vx * dt * slowDown; m.y += m.vy * dt * slowDown;
        const p = Math.min(1, m.life / m.max);
        // 나타났다 사라짐 — 느린 모양은 천천히 밝아지고 더 천천히 흐려짐
        const k = MS.speed < 1 ? Math.min(1, p / 0.18) * Math.pow(1 - p, 0.8) * 1.15 : Math.sin(Math.PI * p);
        const sp = Math.hypot(m.vx, m.vy), ux = m.vx / sp, uy = m.vy / sp;
        const hx = m.x + tx * 4, hy = m.y + ty * 3, tx2 = hx - ux * m.len, ty2 = hy - uy * m.len;
        const g = ctx.createLinearGradient(hx, hy, tx2, ty2);
        const c = MC || ['255,255,255', '200,220,255', '160,190,255', '190,215,255'];
        g.addColorStop(0, `rgba(${c[0]},${0.95 * k})`); g.addColorStop(0.22, `rgba(${c[1]},${0.5 * k})`); g.addColorStop(0.6, `rgba(${c[2]},${0.18 * k})`); g.addColorStop(1, `rgba(${c[2]},0)`);
        ctx.strokeStyle = g; ctx.lineWidth = MS.width; ctx.shadowColor = `rgba(${c[3]},${0.8 * k})`; ctx.shadowBlur = MS.glow;
        ctx.beginPath(); ctx.moveTo(hx, hy); ctx.lineTo(tx2, ty2); ctx.stroke();
        ctx.shadowBlur = 0;
        if (MS.head > 0) {
          // 머리의 은은한 빛 번짐
          const r = (9 + 5 * k) * (0.6 + 0.6 * MS.head);
          const hg = ctx.createRadialGradient(hx, hy, 0, hx, hy, r);
          hg.addColorStop(0, `rgba(${c[0]},${0.9 * k * MS.head})`); hg.addColorStop(0.35, `rgba(${c[3]},${0.35 * k * MS.head})`); hg.addColorStop(1, `rgba(${c[3]},0)`);
          ctx.fillStyle = hg; ctx.beginPath(); ctx.arc(hx, hy, r, 0, 6.283); ctx.fill();
        }
        if (MS.dust > 0) {
          m.dustT += dt;
          const every = 0.027 / MS.dust;
          while (m.dustT > every) { m.dustT -= every; dust.push({ x: m.x - ux * Math.random() * 14, y: m.y - uy * Math.random() * 14, life: 0, max: 0.8 + Math.random() * 1.2, r: 0.5 + Math.random() * 1.1, vx: (Math.random() - 0.5) * 8, vy: 6 + Math.random() * 10, a: k, c: c[1] }); }
        }
      }
      if (dust.length) {
        dust = dust.filter(d => d.life < d.max);
        for (const d of dust) {
          d.life += dt; d.x += d.vx * dt; d.y += d.vy * dt;
          const q = 1 - d.life / d.max, tw = 0.6 + 0.4 * Math.sin(d.life * 18 + d.x);
          ctx.globalAlpha = Math.max(0, q * tw * d.a);
          ctx.fillStyle = `rgb(${d.c})`;
          ctx.beginPath(); ctx.arc(d.x + tx * 4, d.y + ty * 3, d.r, 0, 6.283); ctx.fill();
        }
        ctx.globalAlpha = 1;
      }
    }

    function drawMoon() {
      const mx = W * 0.78 + tx * 3, my = H * 0.16 + ty * 2, r = Math.max(8, W * 0.045);
      const halo = ctx.createRadialGradient(mx, my, r * 0.6, mx, my, r * 6);
      halo.addColorStop(0, 'rgba(220,230,255,.28)'); halo.addColorStop(1, 'rgba(220,230,255,0)');
      ctx.fillStyle = halo; ctx.fillRect(0, 0, W, H);
      const body = ctx.createRadialGradient(mx - r * 0.3, my - r * 0.3, r * 0.1, mx, my, r);
      body.addColorStop(0, '#fffbea'); body.addColorStop(1, '#d9dcc8');
      ctx.fillStyle = body; ctx.beginPath(); ctx.arc(mx, my, r, 0, 6.283); ctx.fill();
    }

    function drawClouds(dt) {
      for (const c of clouds) {
        c.off = (c.off + c.speed * dt) % (W * 1.6);
        const lit = [0.32, 0.45, 0.6][c.layer];
        for (const p of c.puffs) {
          let x = p.x - c.off; if (x < -p.rx * 2) x += W * 1.6;
          const px = x + tx * (4 + c.layer * 6), py = p.y + ty * (3 + c.layer * 4);
          const g = ctx.createRadialGradient(px, py - p.ry * 0.3, p.ry * 0.2, px, py, p.rx);
          g.addColorStop(0, `rgba(${150 + c.layer * 30},${165 + c.layer * 28},${210 + c.layer * 15},${lit})`); // 달빛 받은 윗면
          g.addColorStop(0.45, `rgba(70,90,140,${lit * 0.7})`);
          g.addColorStop(1, 'rgba(40,55,95,0)');
          ctx.fillStyle = g;
          ctx.beginPath(); ctx.ellipse(px, py, p.rx, p.ry * 2.2, 0, 0, 6.283); ctx.fill();
        }
      }
      // 맨 아래 구름 바다
      const sea = ctx.createLinearGradient(0, H * 0.78, 0, H);
      sea.addColorStop(0, 'rgba(60,80,130,0)'); sea.addColorStop(1, 'rgba(110,130,180,.55)');
      ctx.fillStyle = sea; ctx.fillRect(0, H * 0.7, W, H * 0.3);
    }

    function drawSun() {
      const sx = W * 0.22 + tx * 3, sy = H * 0.14 + ty * 2, r = Math.max(10, W * 0.06);
      const glow = ctx.createRadialGradient(sx, sy, r * 0.3, sx, sy, r * 7);
      glow.addColorStop(0, 'rgba(255,250,225,.85)'); glow.addColorStop(0.25, 'rgba(255,245,210,.35)'); glow.addColorStop(1, 'rgba(255,245,210,0)');
      ctx.fillStyle = glow; ctx.fillRect(0, 0, W, H);
      ctx.fillStyle = '#fffdf2'; ctx.beginPath(); ctx.arc(sx, sy, r, 0, 6.283); ctx.fill();
    }

    function drawDayClouds(dt) {
      for (const c of clouds) {
        c.off = (c.off + c.speed * dt) % (W * 1.8);
        const a = [0.45, 0.6, 0.78, 0.9][c.layer];
        for (const p of c.puffs) {
          let x = p.x - c.off; if (x < -p.rx * 2) x += W * 1.8;
          const px = x + tx * (5 + c.layer * 8), py = p.y + ty * (4 + c.layer * 6);
          // 위는 햇빛에 하얗고 아래는 살짝 푸른 회색 (뭉게구름)
          const g = ctx.createRadialGradient(px, py - p.ry * 0.6, p.ry * 0.3, px, py, p.rx);
          g.addColorStop(0, `rgba(255,255,255,${a})`);
          g.addColorStop(0.5, `rgba(240,246,252,${a * 0.75})`);
          g.addColorStop(0.8, `rgba(205,222,240,${a * 0.35})`);
          g.addColorStop(1, 'rgba(205,222,240,0)');
          ctx.fillStyle = g;
          ctx.beginPath(); ctx.ellipse(px, py, p.rx, p.ry * 2.4, 0, 0, 6.283); ctx.fill();
        }
      }
    }

    function frame(now) {
      if (!alive) return;
      const dt = Math.min(0.05, (now - last) / 1000); last = now;
      const t = now / 1000;
      drawSky();
      drawStars(t);
      if (kind === 'meteor') drawMeteors(dt, now);
      else if (kind === 'day') { drawSun(); drawDayClouds(dt); }
      else { drawMoon(); drawClouds(dt); }
      if (!still()) raf = requestAnimationFrame(frame);
    }

    resize();
    const ro = window.ResizeObserver ? new ResizeObserver(() => resize()) : null;
    ro && ro.observe(canvas);
    if (kind === 'meteor') spawnMeteor(performance.now());
    raf = requestAnimationFrame(frame);
    return {
      setTilt(x, y) { tx = x; ty = y; if (still()) requestAnimationFrame(frame); },
      stop() { alive = false; cancelAnimationFrame(raf); ro && ro.disconnect(); },
    };
  }
  CabinSky.METEOR_PRESETS = METEOR_PRESETS;
  window.CabinSky = CabinSky;
})();

// Cinematic 3D backdrop: this site's own AWS architecture, rendered with Three.js.
// As the visitor scrolls, the camera flies along the request path
// (Users → Route 53 → CloudFront → S3 / API Gateway → Lambda → DynamoDB),
// then rises to the CI/CD lane and pulls back for a wide shot.
// Purely decorative: the canvas is aria-hidden and all content stays in the HTML.
import * as THREE from '/vendor/three.module.min.js';

const root = document.documentElement;
const canvas = document.getElementById('scene');
const hud = document.getElementById('scene-hud');
const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
const saveData = navigator.connection && navigator.connection.saveData;
const small = window.matchMedia('(max-width: 700px)').matches;

if (canvas && !saveData) {
  try { init(); } catch (e) { canvas.remove(); if (hud) hud.remove(); }
} else if (canvas) {
  canvas.remove(); if (hud) hud.remove();
}

function init() {
  // Pin the canvas behind the page here rather than relying only on styles.css:
  // if a stale stylesheet is cached, an unstyled canvas would otherwise sit in the
  // normal flow at full-screen size and push all page content below it.
  Object.assign(canvas.style, {
    position: 'fixed', top: '0', left: '0', width: '100vw', height: '100vh',
    zIndex: '-1', pointerEvents: 'none', display: 'block',
  });
  if (hud) Object.assign(hud.style, { position: 'fixed', pointerEvents: 'none' });

  const renderer = new THREE.WebGLRenderer({ canvas, antialias: !small, alpha: true, powerPreference: 'low-power' });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, small ? 1.5 : 1.75));
  renderer.setSize(window.innerWidth, window.innerHeight, false);

  const scene = new THREE.Scene();
  scene.fog = new THREE.Fog(0x000000, 18, 52);
  const camera = new THREE.PerspectiveCamera(small ? 62 : 48, window.innerWidth / window.innerHeight, 0.1, 200);

  // ---------- Theme ----------
  const css = (name) => getComputedStyle(root).getPropertyValue(name).trim() || '#888';
  let theme = {};
  function readTheme() {
    theme = {
      bg: new THREE.Color(css('--bg')),
      text: css('--text'), muted: css('--faint'),
      net: new THREE.Color(css('--c-net')), compute: new THREE.Color(css('--c-compute')),
      data: new THREE.Color(css('--c-data')), ops: new THREE.Color(css('--c-ops')),
      sec: new THREE.Color(css('--c-sec')), plain: new THREE.Color(css('--faint')),
      dark: new THREE.Color(css('--bg')).getHSL({}).l < 0.5,
    };
  }
  readTheme();

  // ---------- Lights ----------
  const ambient = new THREE.AmbientLight(0xffffff, 0.7);
  const key = new THREE.DirectionalLight(0xffffff, 1.1);
  key.position.set(6, 12, 8);
  scene.add(ambient, key);

  // ---------- Shared textures ----------
  const glowTex = (() => {
    const c = document.createElement('canvas'); c.width = c.height = 64;
    const g = c.getContext('2d');
    const grd = g.createRadialGradient(32, 32, 0, 32, 32, 32);
    grd.addColorStop(0, 'rgba(255,255,255,1)');
    grd.addColorStop(0.25, 'rgba(255,255,255,.55)');
    grd.addColorStop(1, 'rgba(255,255,255,0)');
    g.fillStyle = grd; g.fillRect(0, 0, 64, 64);
    return new THREE.CanvasTexture(c);
  })();

  function labelTexture(name, sub) {
    const c = document.createElement('canvas'); c.width = 512; c.height = 160;
    const g = c.getContext('2d');
    g.textAlign = 'center';
    g.fillStyle = theme.text;
    g.font = '700 56px Inter, system-ui, sans-serif';
    g.fillText(name, 256, 70);
    g.fillStyle = theme.muted;
    g.font = '500 34px "JetBrains Mono", ui-monospace, monospace';
    g.fillText(sub, 256, 122);
    const t = new THREE.CanvasTexture(c);
    t.colorSpace = THREE.SRGBColorSpace;
    t.anisotropy = 4;
    return t;
  }

  // ---------- Architecture ----------
  const NODES = {
    users:  { name: 'Users',          sub: 'browser',          cat: 'plain',   pos: [-15, 0, 1] },
    r53:    { name: 'Route 53',       sub: 'DNS',              cat: 'net',     pos: [-10, 0, 1] },
    cf:     { name: 'CloudFront',     sub: 'HTTPS · WAF · OAC', cat: 'net',    pos: [-4.5, 0, 1], big: true },
    s3:     { name: 'Amazon S3',      sub: 'private bucket',   cat: 'data',    pos: [1.5, 0, -2.5] },
    apigw:  { name: 'API Gateway',    sub: 'HTTP API',         cat: 'net',     pos: [1.5, 0, 4.5] },
    lambda: { name: 'Lambda',         sub: 'Python · X-Ray',   cat: 'compute', pos: [7, 0, 4.5] },
    ddb:    { name: 'DynamoDB',       sub: 'visit counter',    cat: 'data',    pos: [12.5, 0, 4.5] },
    gh:     { name: 'GitHub',         sub: 'push to main',     cat: 'ops',     pos: [-8, 4.5, -8] },
    gha:    { name: 'GitHub Actions', sub: 'OIDC · no keys',   cat: 'ops',     pos: [-2, 4.5, -8] },
    iam:    { name: 'IAM role',       sub: 'least privilege',  cat: 'sec',     pos: [4, 4.5, -8] },
  };
  const LINKS = [
    ['users', 'r53'], ['r53', 'cf'], ['cf', 's3'], ['cf', 'apigw'], ['apigw', 'lambda'], ['lambda', 'ddb'],
    ['gh', 'gha', 'ci'], ['gha', 'iam', 'ci'], ['iam', 's3', 'ci'], ['gha', 'cf', 'ci'],
  ];

  const boxGeo = new THREE.BoxGeometry(2.4, 0.9, 1.5);
  const bigGeo = new THREE.BoxGeometry(2.8, 1.3, 2.0);
  const edgeGeo = new THREE.EdgesGeometry(boxGeo);
  const bigEdgeGeo = new THREE.EdgesGeometry(bigGeo);
  const themed = []; // things to recolour on theme change

  Object.entries(NODES).forEach(([id, n]) => {
    const group = new THREE.Group();
    group.position.set(...n.pos);
    const mat = new THREE.MeshStandardMaterial({ transparent: true, opacity: 0.88, roughness: 0.45, metalness: 0.1 });
    const mesh = new THREE.Mesh(n.big ? bigGeo : boxGeo, mat);
    const edgeMat = new THREE.LineBasicMaterial({ transparent: true, opacity: 0.95 });
    const edges = new THREE.LineSegments(n.big ? bigEdgeGeo : edgeGeo, edgeMat);
    const glowMat = new THREE.SpriteMaterial({ map: glowTex, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending });
    const glow = new THREE.Sprite(glowMat);
    glow.scale.set(5, 3, 1);
    const labelMat = new THREE.SpriteMaterial({ transparent: true, depthWrite: false });
    const label = new THREE.Sprite(labelMat);
    label.scale.set(3.6, 1.125, 1);
    label.position.y = n.big ? 1.6 : 1.3;
    group.add(glow, mesh, edges, label);
    scene.add(group);
    n.group = group;
    n.labelMat = labelMat;
    n.phase = Math.random() * Math.PI * 2;
    themed.push(() => {
      const c = theme[n.cat];
      mat.color.copy(theme.bg).lerp(c, theme.dark ? 0.22 : 0.12);
      mat.emissive.copy(c).multiplyScalar(theme.dark ? 0.28 : 0.06);
      edgeMat.color.copy(c);
      glowMat.color.copy(c);
      glowMat.opacity = theme.dark ? 0.55 : 0.28;
      if (labelMat.map) labelMat.map.dispose();
      labelMat.map = labelTexture(n.name, n.sub);
      labelMat.needsUpdate = true;
    });
  });

  // Links with packets flowing along them
  const packets = [];
  const packetGeo = new THREE.SphereGeometry(0.09, 12, 12);
  LINKS.forEach(([a, b, kind]) => {
    const A = new THREE.Vector3(...NODES[a].pos), B = new THREE.Vector3(...NODES[b].pos);
    const mid = A.clone().lerp(B, 0.5); mid.y += kind === 'ci' ? 0.6 : 0.9;
    const curve = new THREE.CatmullRomCurve3([A, mid, B]);
    const cat = kind === 'ci' ? 'ops' : NODES[b].cat === 'plain' ? 'net' : NODES[b].cat;
    let lineMat;
    if (kind === 'ci') {
      lineMat = new THREE.LineDashedMaterial({ dashSize: 0.3, gapSize: 0.22, transparent: true, opacity: 0.7 });
      const line = new THREE.Line(new THREE.BufferGeometry().setFromPoints(curve.getPoints(60)), lineMat);
      line.computeLineDistances();
      scene.add(line);
    } else {
      lineMat = new THREE.MeshBasicMaterial({ transparent: true, opacity: 0.55 });
      scene.add(new THREE.Mesh(new THREE.TubeGeometry(curve, 48, 0.035, 6, false), lineMat));
    }
    const count = kind === 'ci' ? 1 : 2;
    for (let i = 0; i < count; i++) {
      const pMat = new THREE.MeshBasicMaterial();
      const p = new THREE.Mesh(packetGeo, pMat);
      const haloMat = new THREE.SpriteMaterial({ map: glowTex, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending });
      const halo = new THREE.Sprite(haloMat); halo.scale.set(0.8, 0.8, 1);
      p.add(halo);
      scene.add(p);
      packets.push({ mesh: p, curve, t: i / count + Math.random() * 0.2, speed: 0.12 + Math.random() * 0.06 });
      themed.push(() => { pMat.color.copy(theme[cat]); haloMat.color.copy(theme[cat]); haloMat.opacity = theme.dark ? 0.9 : 0.6; });
    }
    themed.push(() => { lineMat.color.copy(theme[cat]); });
  });

  // Floor grid
  const grid = new THREE.GridHelper(120, 80);
  grid.position.y = -1.2;
  grid.material.transparent = true;
  grid.material.vertexColors = false;
  scene.add(grid);
  themed.push(() => {
    grid.material.color.copy(theme.plain);
    grid.material.opacity = theme.dark ? 0.22 : 0.18;
  });

  // Drifting dust
  const DUST = small ? 350 : 900;
  const dustPos = new Float32Array(DUST * 3);
  for (let i = 0; i < DUST; i++) {
    dustPos[i * 3] = (Math.random() - 0.5) * 80;
    dustPos[i * 3 + 1] = Math.random() * 22 - 2;
    dustPos[i * 3 + 2] = (Math.random() - 0.5) * 60;
  }
  const dustGeo = new THREE.BufferGeometry();
  dustGeo.setAttribute('position', new THREE.BufferAttribute(dustPos, 3));
  const dustMat = new THREE.PointsMaterial({ size: 0.12, map: glowTex, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending });
  const dust = new THREE.Points(dustGeo, dustMat);
  scene.add(dust);
  themed.push(() => { dustMat.color.copy(theme.net); dustMat.opacity = theme.dark ? 0.7 : 0.35; });

  function applyTheme() {
    readTheme();
    scene.fog.color.copy(theme.bg);
    themed.forEach((fn) => fn());
  }
  applyTheme();
  if (document.fonts && document.fonts.ready) document.fonts.ready.then(applyTheme);
  new MutationObserver(applyTheme).observe(root, { attributes: true, attributeFilter: ['data-theme'] });
  window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', applyTheme);

  // ---------- Camera path (scroll progress 0..1) ----------
  const V = (x, y, z) => new THREE.Vector3(x, y, z);
  // `shift` slides the frame sideways (lens shift) so the hero shot sits to the right of the headline.
  const wide = () => window.innerWidth >= 1000;
  const SHOTS = [
    { at: 0.00, pos: V(-1, 10, 25),  look: V(-1, 0.5, -1), shift: 1, stage: null },
    { at: 0.10, pos: V(-21, 3.4, 11), look: V(-12, 0.3, 1), stage: 'Users → Route 53 · DNS' },
    { at: 0.26, pos: V(-11, 3.6, 11), look: V(-4.5, 0.4, 1), stage: 'CloudFront · TLS, WAF, OAC' },
    { at: 0.42, pos: V(-4, 6, 12),   look: V(1.5, 0.2, 1), stage: 'Split: S3 for /* · API for /api/*' },
    { at: 0.58, pos: V(2, 3.4, 14),  look: V(7, 0.3, 4.5), stage: 'API Gateway → Lambda' },
    { at: 0.72, pos: V(8, 4, 14),    look: V(12.5, 0.3, 4.5), stage: 'DynamoDB · live visit counter' },
    { at: 0.86, pos: V(-3, 11, 6),   look: V(-1, 4, -8),   stage: 'CI/CD · GitHub Actions via OIDC' },
    { at: 1.00, pos: V(0, 16, 27),   look: V(-1, 1, -1),  stage: 'Every box is Terraform' },
  ];
  const ease = (t) => t * t * (3 - 2 * t);
  const camPos = V(0, 0, 0), camLook = V(0, 0, 0);
  function shotAt(p) {
    let i = 0;
    while (i < SHOTS.length - 2 && p > SHOTS[i + 1].at) i++;
    const a = SHOTS[i], b = SHOTS[i + 1];
    const t = ease(Math.min(1, Math.max(0, (p - a.at) / (b.at - a.at))));
    camPos.lerpVectors(a.pos, b.pos, t);
    camLook.lerpVectors(a.look, b.look, t);
    const shift = wide() ? (a.shift || 0) * (1 - t) + (b.shift || 0) * t : 0;
    if (Math.abs(camera.filmOffset - shift * -7) > 0.001) {
      camera.filmOffset = shift * -7;
      camera.updateProjectionMatrix();
    }
    return t < 0.5 ? a.stage : b.stage;
  }

  const scrollProgress = () => {
    const max = document.documentElement.scrollHeight - window.innerHeight;
    return max > 0 ? Math.min(1, Math.max(0, window.scrollY / max)) : 0;
  };
  let target = reduceMotion ? 0 : scrollProgress();
  let progress = target;
  let mx = 0, my = 0, smx = 0, smy = 0;

  if (!reduceMotion) {
    window.addEventListener('scroll', () => { target = scrollProgress(); wake(); }, { passive: true });
    window.addEventListener('pointermove', (e) => {
      if (e.pointerType !== 'mouse') return;
      mx = e.clientX / window.innerWidth - 0.5;
      my = e.clientY / window.innerHeight - 0.5;
      wake();
    }, { passive: true });
  }

  // Dim the scene once the hero is behind us so text stays readable
  const hero = document.querySelector('.hero-wrap');
  if (hero && 'IntersectionObserver' in window) {
    new IntersectionObserver(([e]) => root.classList.toggle('scene-dim', !e.isIntersecting), { threshold: 0.35 }).observe(hero);
  }

  window.addEventListener('resize', () => {
    camera.aspect = window.innerWidth / window.innerHeight;
    camera.updateProjectionMatrix();
    renderer.setSize(window.innerWidth, window.innerHeight, false);
    target = reduceMotion ? 0 : scrollProgress();
    wake();
  });

  // ---------- Render loop ----------
  const clock = new THREE.Clock();
  const look = V(0, 0, 0);
  let lastStage = undefined;
  let running = false;

  function frame() {
    if (!running) return;
    const dt = Math.min(clock.getDelta(), 0.05);
    const time = clock.elapsedTime;

    progress += (target - progress) * Math.min(1, dt * 3.2); // cinematic easing toward scroll position
    smx += (mx - smx) * Math.min(1, dt * 2.5);
    smy += (my - smy) * Math.min(1, dt * 2.5);

    const stage = shotAt(progress);
    camera.position.copy(camPos);
    camera.position.x += smx * 1.6;
    camera.position.y += -smy * 0.9 + Math.sin(time * 0.35) * 0.12;
    look.copy(camLook);
    camera.lookAt(look);

    Object.values(NODES).forEach((n) => {
      n.group.position.y = n.pos[1] + Math.sin(time * 0.9 + n.phase) * 0.08;
      // Fade labels that get close to the lens so they never loom behind page text
      const d = camera.position.distanceTo(n.group.position);
      n.labelMat.opacity = Math.min(1, Math.max(0, (d - 11) / 6));
    });
    packets.forEach((pk) => {
      pk.t = (pk.t + dt * pk.speed) % 1;
      pk.mesh.position.copy(pk.curve.getPointAt(pk.t));
    });
    dust.rotation.y = time * 0.01;

    renderer.render(scene, camera);

    if (hud && stage !== lastStage) {
      lastStage = stage;
      hud.textContent = stage || '';
      hud.classList.toggle('show', !!stage);
    }
    requestAnimationFrame(frame);
  }
  function wake() {
    if (running || document.hidden || reduceMotion) return;
    running = true; clock.getDelta(); requestAnimationFrame(frame);
  }
  document.addEventListener('visibilitychange', () => { if (document.hidden) running = false; else wake(); });

  if (reduceMotion) {
    // One still frame: the wide establishing shot, no motion.
    shotAt(0);
    camera.position.copy(camPos); camera.lookAt(camLook);
    packets.forEach((pk) => pk.mesh.position.copy(pk.curve.getPointAt(pk.t)));
    const still = () => renderer.render(scene, camera);
    still();
    new MutationObserver(() => requestAnimationFrame(still)).observe(root, { attributes: true, attributeFilter: ['data-theme'] });
    window.addEventListener('resize', still);
    if (document.fonts) document.fonts.ready.then(still);
  } else {
    wake();
  }

  root.classList.add('has-scene');
}

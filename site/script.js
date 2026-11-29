(function () {
  var root = document.documentElement;
  root.classList.add('js');

  // Footer year
  var y = document.getElementById('year');
  if (y) y.textContent = new Date().getFullYear();

  // Theme toggle (saved per visitor; falls back to OS preference)
  var toggle = document.querySelector('.theme-toggle');
  if (toggle) {
    toggle.addEventListener('click', function () {
      var current = root.getAttribute('data-theme') ||
        (window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light');
      var next = current === 'dark' ? 'light' : 'dark';
      root.setAttribute('data-theme', next);
      try { localStorage.setItem('theme', next); } catch (e) {}
    });
  }

  // Mobile nav
  var navBtn = document.querySelector('.nav-toggle');
  var links = document.getElementById('nav-links');
  if (navBtn && links) {
    navBtn.addEventListener('click', function () {
      var open = links.classList.toggle('open');
      navBtn.setAttribute('aria-expanded', String(open));
    });
    links.addEventListener('click', function (e) {
      if (e.target.tagName === 'A') {
        links.classList.remove('open');
        navBtn.setAttribute('aria-expanded', 'false');
      }
    });
  }

  var reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // ---------- Avatar: copy the nav avatar into the hero, eyes + head follow the pointer ----------
  var navAvatar = document.querySelector('.brand-mark .av');
  var heroSlot = document.querySelector('.hero-figure .fig-head');
  if (navAvatar && heroSlot) {
    var bigAvatar = navAvatar.cloneNode(true);
    bigAvatar.setAttribute('viewBox', '22 12 56 62'); // head + neck; the hero figure draws the body
    heroSlot.appendChild(bigAvatar);
  }

  var avatars = Array.prototype.slice.call(document.querySelectorAll('svg.av')).map(function (svg) {
    return {
      svg: svg, head: svg.querySelector('.av-head'), face: svg.querySelector('.av-face'),
      pupils: svg.querySelector('.av-pupils'), x: 0, y: 0, tx: 0, ty: 0, happy: false
    };
  });

  if (!reduceMotion && avatars.length) {
    var ptrX = null, ptrY = null, avRaf = 0;

    // Target look direction: unit vector toward the pointer, eased in over the first ~260px
    var aimAvatars = function () {
      avatars.forEach(function (a) {
        if (ptrX === null) { a.tx = a.ty = 0; return; }
        var r = a.svg.getBoundingClientRect();
        var dx = ptrX - (r.left + r.width / 2), dy = ptrY - (r.top + r.height * 0.45);
        var d = Math.sqrt(dx * dx + dy * dy) || 1;
        var k = Math.min(d / 260, 1);
        a.tx = dx / d * k; a.ty = dy / d * k;
        var happy = d < r.width * 0.75; // grin when the pointer is right on it
        if (happy !== a.happy) { a.happy = happy; a.svg.classList.toggle('av-happy', happy); }
      });
    };

    var t = function (x, y) { return 'translate(' + x.toFixed(2) + ' ' + y.toFixed(2) + ')'; };
    var avFrame = function () {
      avRaf = 0;
      var moving = false;
      avatars.forEach(function (a) {
        a.x += (a.tx - a.x) * 0.2; a.y += (a.ty - a.y) * 0.2;
        if (Math.abs(a.tx - a.x) + Math.abs(a.ty - a.y) > 0.002) moving = true;
        a.pupils.setAttribute('transform', t(a.x * 2.1, a.y * 2));
        a.face.setAttribute('transform', t(a.x * 2.4, a.y * 2));
        a.head.setAttribute('transform', t(a.x * 1.5, a.y * 1.2) + ' rotate(' + (a.x * 5).toFixed(2) + ' 50 62)');
      });
      if (moving) avRaf = requestAnimationFrame(avFrame);
    };
    var lookAgain = function () { aimAvatars(); if (!avRaf) avRaf = requestAnimationFrame(avFrame); };

    window.addEventListener('pointermove', function (e) { ptrX = e.clientX; ptrY = e.clientY; lookAgain(); }, { passive: true });
    window.addEventListener('scroll', function () { if (ptrX !== null) lookAgain(); }, { passive: true });
    // Pointer left the window: look back at the visitor
    document.addEventListener('mouseout', function (e) { if (!e.relatedTarget) { ptrX = ptrY = null; lookAgain(); } });
  }

  // Header shadow once scrolled
  var header = document.querySelector('.site-header');
  function onScroll() { if (header) header.classList.toggle('scrolled', window.scrollY > 8); }
  window.addEventListener('scroll', onScroll, { passive: true });
  onScroll();

  // Terminal typing effect (full content is in the HTML, so it still shows without JS)
  var termBody = document.querySelector('.term-body');
  if (termBody && !reduceMotion) {
    var lines = Array.prototype.slice.call(termBody.querySelectorAll('.ln'));
    var steps = lines.map(function (ln) {
      var cmd = ln.hasAttribute('data-cmd') ? ln.querySelector('.c') : null;
      var text = cmd ? cmd.textContent : '';
      if (cmd) cmd.textContent = '';
      ln.classList.add('pending');
      return { ln: ln, cmd: cmd, text: text };
    });
    var i = 0;
    function next() {
      if (i >= steps.length) return;
      var s = steps[i++];
      s.ln.classList.remove('pending');
      if (!s.cmd) { setTimeout(next, 110); return; }
      var k = 0;
      (function type() {
        s.cmd.textContent = s.text.slice(0, ++k);
        if (k < s.text.length) setTimeout(type, 45 + Math.random() * 40);
        else setTimeout(next, 380);
      })();
    }
    // Start typing once the intro loader is gone, so it isn't played out behind it
    var startTyping = function () { setTimeout(next, 500); };
    if (root.classList.contains('loading')) document.addEventListener('loader:done', startTyping, { once: true });
    else startTyping();
  }

  // Highlight the nav link for the section in view
  var navLinks = Array.prototype.slice.call(document.querySelectorAll('.nav-links a[href^="#"]'));
  if ('IntersectionObserver' in window && navLinks.length) {
    var byId = {};
    navLinks.forEach(function (a) { byId[a.getAttribute('href').slice(1)] = a; });
    var spy = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        if (!e.isIntersecting) return;
        navLinks.forEach(function (a) { a.classList.remove('active'); });
        var a = byId[e.target.id];
        if (a) a.classList.add('active');
      });
    }, { rootMargin: '-45% 0px -50% 0px' });
    Object.keys(byId).forEach(function (id) {
      var el = document.getElementById(id);
      if (el) spy.observe(el);
    });
  }

  // Live visitor counter (CloudFront /api/* -> API Gateway -> Lambda -> DynamoDB).
  // Counts once per browser session; stays hidden if the API isn't there (local preview, Amplify).
  var vc = document.getElementById('visit-count');
  if (vc && window.fetch && location.protocol === 'https:') {
    var counted = false;
    try { counted = sessionStorage.getItem('counted') === '1'; } catch (e) {}
    fetch('/api/visits', { method: counted ? 'GET' : 'POST' })
      .then(function (r) {
        var type = r.headers.get('content-type') || '';
        if (!r.ok || type.indexOf('json') === -1) throw new Error('no api');
        return r.json();
      })
      .then(function (d) {
        if (typeof d.visits !== 'number') return;
        vc.textContent = d.visits.toLocaleString('en-IN');
        vc.closest('.visits').hidden = false;
        try { sessionStorage.setItem('counted', '1'); } catch (e) {}
      })
      .catch(function () {});
  }

  // ---------- Project cards: 3D tilt, parallax, self-building diagrams ----------
  var cases = Array.prototype.slice.call(document.querySelectorAll('.case'));

  if (!reduceMotion && cases.length) {
    // 1. Mouse tilt + spotlight (mouse only; touch devices keep the card flat)
    var MAX_TILT = 7; // degrees of mouse tilt
    cases.forEach(function (card) {
      card.addEventListener('pointermove', function (e) {
        if (e.pointerType !== 'mouse') return;
        var r = card.getBoundingClientRect();
        var x = (e.clientX - r.left) / r.width;  // 0..1
        var y = (e.clientY - r.top) / r.height;  // 0..1
        card.classList.add('tilting');
        card.style.setProperty('--ry', ((x - 0.5) * 2 * MAX_TILT).toFixed(2) + 'deg');
        card.style.setProperty('--rx', ((0.5 - y) * 2 * MAX_TILT).toFixed(2) + 'deg');
        card.style.setProperty('--mx', (x * 100).toFixed(1) + '%');
        card.style.setProperty('--my', (y * 100).toFixed(1) + '%');
      });
      card.addEventListener('pointerleave', function () {
        card.classList.remove('tilting');
        card.style.setProperty('--rx', '0deg');
        card.style.setProperty('--ry', '0deg');
      });
    });

    // 2. Scroll effects: cards tilt as they pass through the viewport, and the
    //    diagram and background number drift at different speeds (parallax).
    var SCROLL_TILT = window.matchMedia('(pointer: fine)').matches ? 9 : 5; // degrees, gentler on phones
    var ticking = false;
    function parallax() {
      ticking = false;
      var vh = window.innerHeight;
      cases.forEach(function (card) {
        var r = card.getBoundingClientRect();
        if (r.bottom < -100 || r.top > vh + 100) return;
        // p: -1 = card centre at top of screen, 0 = centred, 1 = at the bottom
        var p = Math.max(-1, Math.min(1, (r.top + r.height / 2 - vh / 2) / (vh / 2)));
        card.style.setProperty('--sx', (p * SCROLL_TILT).toFixed(2) + 'deg'); // tilted back below, forward above
        card.style.setProperty('--py', (p * -60).toFixed(1) + 'px');
        card.style.setProperty('--ny', (p * 200).toFixed(1) + 'px');
      });
    }
    window.addEventListener('scroll', function () {
      if (!ticking) { ticking = true; requestAnimationFrame(parallax); }
    }, { passive: true });
    window.addEventListener('resize', parallax);
    parallax();

    // 3. Diagrams build themselves, then packets flow along the arrows
    var SVG_NS = 'http://www.w3.org/2000/svg';
    var diagrams = Array.prototype.slice.call(document.querySelectorAll('.case .diagram'));

    diagrams.forEach(function (fig) {
      var svg = fig.querySelector('svg');
      if (!svg) return;
      var items = Array.prototype.filter.call(svg.children, function (el) { return el.tagName.toLowerCase() !== 'defs'; });
      items.forEach(function (el, i) {
        el.classList.add('d-item');
        el.style.transitionDelay = Math.min(i * 35, 1200) + 'ms';
        // Solid arrows "draw" themselves instead of fading in
        if (el.matches('path.flow:not(.dash)')) {
          var len = el.getTotalLength();
          el.classList.add('draw');
          el.style.strokeDasharray = len;
          el.style.strokeDashoffset = len;
        }
      });
    });

    function addPackets(svg) {
      if (svg.dataset.packets) return;
      svg.dataset.packets = '1';
      var paths = svg.querySelectorAll('path.flow:not(.thin)');
      Array.prototype.forEach.call(paths, function (path) {
        var len = path.getTotalLength();
        if (len < 30) return;
        var dashed = path.classList.contains('dash');
        var dur = Math.max(1.4, len / 110);
        var dot = document.createElementNS(SVG_NS, 'circle');
        dot.setAttribute('r', dashed ? '2.6' : '3.2');
        dot.setAttribute('class', 'packet' + (dashed ? ' ops' : ''));
        var move = document.createElementNS(SVG_NS, 'animateMotion');
        move.setAttribute('dur', dur.toFixed(2) + 's');
        move.setAttribute('repeatCount', 'indefinite');
        move.setAttribute('begin', (Math.random() * dur).toFixed(2) + 's');
        move.setAttribute('path', path.getAttribute('d'));
        dot.appendChild(move);
        svg.appendChild(dot);
      });
    }

    if ('IntersectionObserver' in window) {
      var diagramIO = new IntersectionObserver(function (entries) {
        entries.forEach(function (entry) {
          var fig = entry.target;
          var svg = fig.querySelector('svg');
          if (!svg) return;
          if (entry.isIntersecting) {
            if (!fig.classList.contains('play')) {
              fig.classList.add('play');
              Array.prototype.forEach.call(svg.querySelectorAll('path.draw'), function (p) {
                p.style.strokeDashoffset = '0';
              });
              setTimeout(function () { addPackets(svg); }, 1300);
            }
            if (svg.unpauseAnimations) svg.unpauseAnimations();
          } else if (svg.pauseAnimations) {
            svg.pauseAnimations(); // no animation work for diagrams off screen
          }
        });
      }, { threshold: 0.25 });
      diagrams.forEach(function (fig) { diagramIO.observe(fig); });
    } else {
      diagrams.forEach(function (fig) { fig.classList.add('play'); });
    }
  }

  // Reveal on scroll
  var items = document.querySelectorAll('.reveal');
  if (!('IntersectionObserver' in window)) {
    items.forEach(function (el) { el.classList.add('in'); });
    return;
  }
  function reveal(entries, observer) {
    entries.forEach(function (entry) {
      if (!entry.isIntersecting) return;
      var el = entry.target;
      el.classList.add('in');
      observer.unobserve(el);
      if (el.classList.contains('case')) {
        // Once the entrance animation ends, switch to the faster scroll-tilt transition.
        var done = function (e) {
          if (e.target !== el || e.propertyName !== 'transform') return;
          el.classList.add('settled');
          el.removeEventListener('transitionend', done);
        };
        el.addEventListener('transitionend', done);
        setTimeout(function () { el.classList.add('settled'); }, 1600); // fallback
      }
    });
  }
  var io = new IntersectionObserver(reveal, { threshold: 0.12 });
  // Project cards start their 3D entrance only once they're well inside the screen,
  // so the motion is actually seen rather than happening at the bottom edge.
  var caseIO = new IntersectionObserver(reveal, { threshold: 0, rootMargin: '0px 0px -22% 0px' });
  items.forEach(function (el) { (el.classList.contains('case') ? caseIO : io).observe(el); });
})();

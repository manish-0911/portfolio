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
    setTimeout(next, 500);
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

  // Reveal on scroll
  var items = document.querySelectorAll('.reveal');
  if (!('IntersectionObserver' in window)) {
    items.forEach(function (el) { el.classList.add('in'); });
    return;
  }
  var io = new IntersectionObserver(function (entries) {
    entries.forEach(function (entry) {
      if (entry.isIntersecting) {
        entry.target.classList.add('in');
        io.unobserve(entry.target);
      }
    });
  }, { threshold: 0.12 });
  items.forEach(function (el) { io.observe(el); });
})();

// ============================================================
// Attendify Landing Page — Premium JS
// ============================================================

// ── Nav scroll effect ───────────────────────────────────────
(function initNav() {
  const nav = document.querySelector('nav');
  window.addEventListener('scroll', () => {
    nav.classList.toggle('scrolled', window.scrollY > 30);
  }, { passive: true });
})();

// ── Mobile menu ─────────────────────────────────────────────
(function initMobileMenu() {
  const hamburger = document.querySelector('.hamburger');
  const mobileMenu = document.querySelector('.mobile-menu');
  if (!hamburger || !mobileMenu) return;

  hamburger.addEventListener('click', () => {
    const open = mobileMenu.classList.toggle('open');
    hamburger.setAttribute('aria-expanded', String(open));
    mobileMenu.setAttribute('aria-hidden', String(!open));
    // animate bars
    const bars = hamburger.querySelectorAll('span');
    if (open) {
      bars[0].style.transform = 'rotate(45deg) translate(5px,5px)';
      bars[1].style.opacity = '0';
      bars[2].style.transform = 'rotate(-45deg) translate(5px,-5px)';
    } else {
      bars[0].style.transform = '';
      bars[1].style.opacity = '';
      bars[2].style.transform = '';
    }
  });

  mobileMenu.querySelectorAll('a').forEach(a => {
    a.addEventListener('click', () => {
      mobileMenu.classList.remove('open');
      mobileMenu.setAttribute('aria-hidden', 'true');
      hamburger.setAttribute('aria-expanded', 'false');
      const bars = hamburger.querySelectorAll('span');
      bars[0].style.transform = '';
      bars[1].style.opacity = '';
      bars[2].style.transform = '';
    });
  });
})();

// ── Scroll Reveal (smooth) ────────────────────────────────────
(function initReveal() {
  const els = document.querySelectorAll('.reveal');
  if (!els.length) return;
  const io = new IntersectionObserver((entries) => {
    entries.forEach(e => {
      if (e.isIntersecting) {
        e.target.classList.add('visible');
        io.unobserve(e.target);
      }
    });
  }, {
    threshold: 0.08,
    rootMargin: '0px 0px -40px 0px'
  });
  els.forEach(el => io.observe(el));
})();

// ── Phone Screen Carousel (Auto-play) ───────────────────────
(function initPhoneCarousel() {
  const carousel = document.querySelector('.phone-screen-carousel');
  if (!carousel) return;
  const total = carousel.querySelectorAll('img').length;
  let current = 0, interval;

  function goTo(idx) {
    current = (idx + total) % total;
    carousel.style.transform = 'translateX(-' + (current * (100 / total)) + '%)';
  }

  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
  function start() {
    clearInterval(interval);
    if (!reducedMotion.matches && !document.hidden) {
      interval = setInterval(() => goTo(current + 1), 2800);
    }
  }
  start();
  carousel.parentElement.addEventListener('mouseenter', () => clearInterval(interval));
  carousel.parentElement.addEventListener('focusin', () => clearInterval(interval));
  carousel.parentElement.addEventListener('mouseleave', start);
  carousel.parentElement.addEventListener('focusout', start);
  document.addEventListener('visibilitychange', start);
  reducedMotion.addEventListener?.('change', start);
})();


// ── Screenshots Drag Scroll + Dots ───────────────────────────
(function initDragScroll() {
  const track = document.getElementById('screenshots-track');
  const dots = document.querySelectorAll('#screenshots-dots button');
  if (!track) return;

  // Update active dot based on scroll position
  function updateDots() {
    if (!dots.length) return;
    const cards = track.querySelectorAll('.screenshot-card');
    const cardW = cards[0] ? cards[0].offsetWidth + 16 : 246; // 230 + 16 gap
    const idx = Math.round(track.scrollLeft / cardW);
    dots.forEach((d, i) => { d.classList.toggle('active', i === idx); if (i === idx) d.setAttribute('aria-current', 'true'); else d.removeAttribute('aria-current'); });
  }

  track.addEventListener('scroll', updateDots, { passive: true });

  // Dot click → scroll to that card
  dots.forEach((dot, i) => {
    dot.addEventListener('click', () => {
      const cards = track.querySelectorAll('.screenshot-card');
      const cardW = cards[0] ? cards[0].offsetWidth + 16 : 246;
      track.scrollTo({ left: i * cardW, behavior: 'smooth' });
    });
  });

  // Drag scroll (mouse)
  let down = false, startX, scrollLeft;
  track.addEventListener('mousedown', e => {
    down = true; startX = e.pageX - track.offsetLeft; scrollLeft = track.scrollLeft;
    track.style.userSelect = 'none'; track.style.cursor = 'grabbing';
  });
  track.addEventListener('mouseleave', () => { down = false; track.style.cursor = 'grab'; });
  track.addEventListener('mouseup', () => { down = false; track.style.userSelect = ''; track.style.cursor = 'grab'; });
  track.addEventListener('mousemove', e => {
    if (!down) return;
    const x = e.pageX - track.offsetLeft;
    track.scrollLeft = scrollLeft - (x - startX) * 1.5;
  });

  // Touch support
  let touchStartX = 0, touchScrollLeft = 0;
  track.addEventListener('touchstart', e => {
    touchStartX = e.touches[0].pageX;
    touchScrollLeft = track.scrollLeft;
  }, { passive: true });
  track.addEventListener('touchmove', e => {
    const walk = (touchStartX - e.touches[0].pageX) * 1.5;
    track.scrollLeft = touchScrollLeft + walk;
  }, { passive: true });
})();

// ── Smooth anchor scroll ─────────────────────────────────────
document.querySelectorAll('a[href^="#"]').forEach(a => {
  a.addEventListener('click', e => {
    const href = a.getAttribute('href');
    if (!href || href === '#') return;
    const target = document.querySelector(href);
    if (!target) return;
    e.preventDefault();
    target.scrollIntoView({ behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth', block: 'start' });
  });
});

// ── FAQ Accordion ────────────────────────────────────────────
(function initFAQ() {
  const questions = document.querySelectorAll('.faq-question');
  questions.forEach(btn => {
    btn.addEventListener('click', () => {
      const isOpen = btn.getAttribute('aria-expanded') === 'true';
      // Close all
      questions.forEach(q => {
        q.setAttribute('aria-expanded', 'false');
        const ans = q.nextElementSibling;
        if (ans) ans.classList.remove('open');
      });
      // Open clicked if it was closed
      if (!isOpen) {
        btn.setAttribute('aria-expanded', 'true');
        const ans = btn.nextElementSibling;
        if (ans) ans.classList.add('open');
      }
    });
  });
})();

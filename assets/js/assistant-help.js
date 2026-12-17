/* Static help center interaction — no database calls. */
(function () {
  'use strict';

  document.getElementById('menuToggle')?.addEventListener('click', () => {
    const nav = document.getElementById('storeNav');
    const open = nav?.classList.toggle('open');
    document.getElementById('menuToggle')?.setAttribute('aria-expanded', String(Boolean(open)));
  });
})();

(function() {
  document.addEventListener('DOMContentLoaded', () => {
    if (!document.body.hasAttribute('data-with-footer')) return;
    const footer = document.createElement('footer');
    footer.className = 'site-footer';
    footer.innerHTML =
      '<div class="container">' +
      '<div class="footer-grid">' +
      '<div class="footer-col">' +
      '<a href="/" class="logo" aria-label="Doce Gula Gourmet">' +
      '<svg class="logo-hat" viewBox="0 0 100 100" fill="none" stroke="currentColor" stroke-width="4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><g transform="rotate(-12 54 47)"><path d="M32 62 C20 62 14 50 22 42 C14 34 18 20 32 22 C34 10 48 6 56 12 C62 4 76 8 78 22 C90 22 94 36 86 44 C94 52 86 62 68 62 Z"/><path d="M36 62 L36 84 C36 88 39 90 43 90 L57 90 C61 90 64 88 64 84 L64 62"/><path d="M36 72 L64 72" stroke-width="2.5"/></g></svg>' +
      '<span class="logo-text"><span class="logo-nome">Doce Gula</span><span class="logo-sub">Gourmet</span></span>' +
      '</a>' +
      '<p>Lanches, pizzas, doces e bebidas artesanais. Irresist\u00edvel do come\u00e7o ao fim.</p></div>' +
      '<div class="footer-col"><h3>Hor\u00e1rio</h3><p>Seg a Sex: 18h \u00e0s 23h30<br>S\u00e1b e Dom: 12h \u00e0s 23h30</p></div>' +
      '<div class="footer-col"><h3>Contato</h3><p>Rua Das Rosas, Lote 05 Q 22 - Bela Vista<br>Fazenda Rio Grande/PR</p><a href="https://wa.me/5532999154111" target="_blank" rel="noopener">WhatsApp: (32) 99915-4111</a></div>' +
      '<div class="footer-col"><h3>Redes</h3><div class="footer-social"><a href="https://instagram.com/docegula.gourmet" target="_blank" rel="noopener" aria-label="Instagram">IG</a><a href="https://wa.me/5532999154111" target="_blank" rel="noopener" aria-label="WhatsApp">WA</a></div><p style="margin-top:.75rem">Pix \u00b7 Dinheiro \u00b7 Cart\u00e3o na entrega</p></div>' +
      '</div>' +
      '<div class="footer-bottom"><span>&copy; ' + new Date().getFullYear() + ' Doce Gula Gourmet \u00b7 Feito com carinho</span><a href="/admin/login.html" class="footer-admin">\u00c1rea do administrador</a></div>' +
      '</div>';
    document.body.appendChild(footer);
  });
})();
// Injeta footer padrao em qualquer pagina do cliente que tenha <body data-with-footer>
(function() {
  document.addEventListener('DOMContentLoaded', () => {
    if (!document.body.hasAttribute('data-with-footer')) return;
    const footer = document.createElement('footer');
    footer.className = 'site-footer';
    footer.innerHTML =
      '<div class="container">' +
      '<div class="footer-grid">' +
      '<div class="footer-col"><h3>Doce Gula</h3><p>Lanches, doces e bebidas artesanais feitos com carinho. Delivery rapido na regiao.</p></div>' +
      '<div class="footer-col"><h3>HorÁrio</h3><p>Seg a Sex: 18h as 23h30<br>SÁb e Dom: 12h as 23h30</p></div>' +
      '<div class="footer-col"><h3>Contato</h3><p>Rua Exemplo, 123 - Centro<br>São Paulo - SP</p><a href="https://wa.me/5511999999999" target="_blank" rel="noopener">WhatsApp: (11) 99999-9999</a></div>' +
      '<div class="footer-col"><h3>Redes</h3><div class="footer-social"><a href="https://instagram.com/docegula" target="_blank" rel="noopener" aria-label="Instagram">IG</a><a href="https://wa.me/5511999999999" target="_blank" rel="noopener" aria-label="WhatsApp">WA</a></div><p style="margin-top:.75rem">Pix &middot; Dinheiro &middot; Cartao na entrega</p></div>' +
      '</div>' +
      '<div class="footer-bottom"><span>&copy; ' + new Date().getFullYear() + ' Doce Gula &middot; Feito com carinho</span><a href="/admin/login.html" class="footer-admin">Área do administrador</a></div>' +
      '</div>';
    document.body.appendChild(footer);
  });
})();
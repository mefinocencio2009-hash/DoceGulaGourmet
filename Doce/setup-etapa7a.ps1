# setup-etapa7a.ps1 - Etapa 7A: PWA + SEO + WhatsApp + Acessibilidade
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# ---------- PWA ----------

New-File "public/manifest.json" @'
{
  "name": "Doce Gula — Lanches e Doces",
  "short_name": "Doce Gula",
  "description": "Bateu a gula? A gente resolve. Lanches, doces e bebidas artesanais.",
  "start_url": "/",
  "display": "standalone",
  "background_color": "#FFF7EF",
  "theme_color": "#C9184A",
  "orientation": "portrait",
  "lang": "pt-BR",
  "icons": [
    { "src": "/icons/icon.svg", "sizes": "any", "type": "image/svg+xml", "purpose": "any" },
    { "src": "/icons/icon-maskable.svg", "sizes": "any", "type": "image/svg+xml", "purpose": "maskable" }
  ],
  "categories": ["food", "shopping"],
  "shortcuts": [
    { "name": "Cardápio", "url": "/", "description": "Ver cardápio" },
    { "name": "Meus pedidos", "url": "/conta.html", "description": "Acompanhar pedidos" }
  ]
}
'@

New-File "public/icons/icon.svg" @'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <rect width="512" height="512" rx="112" fill="#C9184A"/>
  <circle cx="256" cy="256" r="180" fill="none" stroke="#FFC43D" stroke-width="18" opacity="0.4"/>
  <text x="256" y="340" font-family="Georgia, serif" font-size="260" font-weight="900" text-anchor="middle" fill="#FFF7EF">DG</text>
</svg>
'@

New-File "public/icons/icon-maskable.svg" @'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <rect width="512" height="512" fill="#C9184A"/>
  <text x="256" y="330" font-family="Georgia, serif" font-size="220" font-weight="900" text-anchor="middle" fill="#FFF7EF">DG</text>
</svg>
'@

New-File "public/sw.js" @'
// Service Worker — Doce Gula
// Versao: bump pra forcar atualizacao
const VERSAO = 'docegula-v1';
const ASSETS_PRECACHE = [
  '/',
  '/css/style.css',
  '/js/api.js',
  '/js/carrinho.js',
  '/js/app.js',
  '/icons/icon.svg',
  '/manifest.json'
];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(VERSAO).then(cache => cache.addAll(ASSETS_PRECACHE).catch(() => {})));
  self.skipWaiting();
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys().then(keys => Promise.all(keys.filter(k => k !== VERSAO).map(k => caches.delete(k))))
  );
  self.clients.claim();
});

self.addEventListener('fetch', (e) => {
  const { request } = e;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  // Nao cachear API nem imagens de upload (mutaveis)
  if (url.pathname.startsWith('/api/') || url.pathname.startsWith('/img/uploads/')) {
    return;
  }
  // Network-first pra HTML/JS/CSS (sempre pega o mais novo); cache fallback
  e.respondWith(
    fetch(request).then(response => {
      if (response.ok) {
        const clone = response.clone();
        caches.open(VERSAO).then(cache => cache.put(request, clone));
      }
      return response;
    }).catch(() => caches.match(request).then(cached => cached || caches.match('/')))
  );
});
'@

New-File "public/js/pwa.js" @'
// Registra SW + botao de instalar
if ('serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('/sw.js').catch(() => {});
  });
}

// Banner "Instalar app" (so aparece se o navegador permitir)
let promptInstalar = null;
window.addEventListener('beforeinstallprompt', (e) => {
  e.preventDefault();
  promptInstalar = e;
  const banner = document.getElementById('pwa-banner');
  if (banner) banner.classList.remove('hidden');
});

function instalarPWA() {
  if (!promptInstalar) return;
  promptInstalar.prompt();
  promptInstalar.userChoice.then(() => {
    promptInstalar = null;
    const banner = document.getElementById('pwa-banner');
    if (banner) banner.classList.add('hidden');
  });
}
window.instalarPWA = instalarPWA;
'@

# ---------- Acessibilidade (focus trap em modais + aria-live em toasts) ----------

New-File "public/js/a11y.js" @'
// Acessibilidade global — Doce Gula
(function() {
  // ---------- aria-live em toasts ----------
  // Envolve a funcao global toast pra garantir que o elemento tenha role e aria-live
  const origToast = window.toast;
  window.toast = function(mensagem, tipo) {
    let el = document.getElementById('toast');
    if (!el) {
      el = document.createElement('div');
      el.id = 'toast';
      el.className = 'toast hidden';
      document.body.appendChild(el);
    }
    el.setAttribute('role', 'status');
    el.setAttribute('aria-live', 'polite');
    el.setAttribute('aria-atomic', 'true');
    if (origToast) return origToast(mensagem, tipo);
    el.textContent = mensagem;
    el.className = 'toast ' + (tipo || 'sucesso');
    setTimeout(() => { el.className = 'toast hidden'; }, 3000);
  };

  // ---------- Focus trap em modais ----------
  // Quando um .modal-overlay perde a classe .hidden, foca o primeiro campo
  // e impede que Tab saia do modal. ESC fecha.
  let modalAtivo = null;
  let ultimoFoco = null;

  function focarPrimeiro(modal) {
    const focaveis = modal.querySelectorAll('input, button, select, textarea, a[href]');
    for (const el of focaveis) {
      if (!el.disabled && el.offsetParent !== null && !el.classList.contains('btn-fechar')) {
        el.focus();
        return;
      }
    }
    const closeBtn = modal.querySelector('.btn-fechar');
    if (closeBtn) closeBtn.focus();
  }

  function prenderTab(e) {
    if (!modalAtivo || e.key !== 'Tab') return;
    const focaveis = modalAtivo.querySelectorAll('input, button, select, textarea, a[href]');
    const visiveis = Array.from(focaveis).filter(el => !el.disabled && el.offsetParent !== null);
    if (visiveis.length === 0) return;
    const primeiro = visiveis[0];
    const ultimo = visiveis[visiveis.length - 1];
    if (e.shiftKey && document.activeElement === primeiro) {
      e.preventDefault();
      ultimo.focus();
    } else if (!e.shiftKey && document.activeElement === ultimo) {
      e.preventDefault();
      primeiro.focus();
    }
  }

  // Observa mudancas de classe em modais
  const observer = new MutationObserver((muts) => {
    for (const m of muts) {
      if (!m.target.classList.contains('modal-overlay')) continue;
      const modal = m.target;
      if (!modal.classList.contains('hidden') && !modalAtivo) {
        modalAtivo = modal;
        ultimoFoco = document.activeElement;
        modal.setAttribute('role', 'dialog');
        modal.setAttribute('aria-modal', 'true');
        setTimeout(() => focarPrimeiro(modal), 50);
      } else if (modal.classList.contains('hidden') && modalAtivo === modal) {
        modalAtivo = null;
        if (ultimoFoco && ultimoFoco.focus) ultimoFoco.focus();
      }
    }
  });

  document.addEventListener('DOMContentLoaded', () => {
    document.querySelectorAll('.modal-overlay').forEach(el => {
      observer.observe(el, { attributes: true, attributeFilter: ['class'] });
    });
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && modalAtivo) {
        modalAtivo.classList.add('hidden');
      }
      prenderTab(e);
    });
  });
})();
'@

# ---------- WhatsApp flutuante + CSS ----------
New-File "public/js/whatsapp.js" @'
// Botao flutuante WhatsApp
(function() {
  const NUMERO = '5511999999999'; // troque pelo numero real da loja
  const MENSAGEM = 'Oi, Doce Gula! Vim pelo site e quero fazer um pedido.';
  document.addEventListener('DOMContentLoaded', () => {
    const a = document.createElement('a');
    a.href = 'https://wa.me/' + NUMERO + '?text=' + encodeURIComponent(MENSAGEM);
    a.target = '_blank';
    a.rel = 'noopener noreferrer';
    a.className = 'whatsapp-float';
    a.setAttribute('aria-label', 'Falar no WhatsApp');
    a.innerHTML = '<svg viewBox="0 0 24 24" width="28" height="28" fill="currentColor" aria-hidden="true"><path d="M17.472 14.382c-.297-.149-1.758-.867-2.03-.967-.273-.099-.471-.148-.67.15-.197.297-.767.966-.94 1.164-.173.199-.347.223-.644.075-.297-.15-1.255-.463-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.298-.347.446-.52.149-.174.198-.298.298-.497.099-.198.05-.371-.025-.52-.075-.149-.669-1.612-.916-2.207-.242-.579-.487-.5-.669-.51-.173-.008-.371-.01-.57-.01-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.096 3.2 5.077 4.487.709.306 1.262.489 1.694.625.712.227 1.36.195 1.871.118.571-.085 1.758-.719 2.006-1.413.248-.694.248-1.289.173-1.413-.074-.124-.272-.198-.57-.347m-5.421 7.403h-.004a9.87 9.87 0 01-5.031-1.378l-.361-.214-3.741.982.998-3.648-.235-.374a9.86 9.86 0 01-1.51-5.26c.001-5.45 4.436-9.884 9.888-9.884 2.64 0 5.122 1.03 6.988 2.898a9.825 9.825 0 012.893 6.994c-.003 5.45-4.437 9.884-9.885 9.884m8.413-18.297A11.815 11.815 0 0012.05 0C5.495 0 .16 5.335.157 11.892c0 2.096.547 4.142 1.588 5.945L.057 24l6.305-1.654a11.882 11.882 0 005.683 1.448h.005c6.554 0 11.89-5.335 11.893-11.893a11.821 11.821 0 00-3.48-8.413z"/></svg>';
    document.body.appendChild(a);
  });
})();
'@

# ---------- CSS adicional (WhatsApp, PWA banner, a11y) ----------
New-File "public/css/extra.css" @'
/* Botao WhatsApp flutuante */
.whatsapp-float {
  position: fixed;
  bottom: 1.5rem;
  left: 1.5rem;
  width: 56px;
  height: 56px;
  border-radius: 50%;
  background: #25D366;
  color: white;
  display: flex;
  align-items: center;
  justify-content: center;
  box-shadow: 0 4px 16px rgba(37, 211, 102, 0.4);
  z-index: 90;
  transition: transform .15s, box-shadow .15s;
}
.whatsapp-float:hover { transform: scale(1.1); box-shadow: 0 8px 24px rgba(37, 211, 102, 0.5); }
.whatsapp-float:focus-visible { outline: 3px solid #1a9c4d; outline-offset: 2px; }

/* Banner PWA install */
.pwa-banner {
  position: fixed;
  bottom: 1rem;
  right: 1rem;
  max-width: 320px;
  background: var(--texto, #2E1A16);
  color: white;
  border-radius: 14px;
  padding: 1rem 1.25rem;
  box-shadow: 0 12px 32px rgba(0,0,0,.25);
  z-index: 95;
  display: flex;
  flex-direction: column;
  gap: .5rem;
}
.pwa-banner strong { font-family: Fraunces, serif; }
.pwa-banner .actions { display: flex; gap: .5rem; margin-top: .25rem; }
.pwa-banner button { padding: .45rem .9rem; border-radius: 8px; font-weight: 600; font-size: .85rem; cursor: pointer; border: none; }
.pwa-banner .btn-instalar { background: var(--primaria, #C9184A); color: white; }
.pwa-banner .btn-depois { background: transparent; color: rgba(255,255,255,.7); }

/* Acessibilidade: focus visivel em tudo */
*:focus-visible { outline: 2px solid var(--primaria, #C9184A); outline-offset: 2px; }

/* Modal com role dialog — esconder visualmente o overlay do leitor de tela quando hidden */
.modal-overlay[aria-hidden="true"] { display: none; }

@media (max-width: 640px) {
  .whatsapp-float { bottom: 1rem; left: 1rem; width: 48px; height: 48px; }
  .whatsapp-float svg { width: 24px; height: 24px; }
  .pwa-banner { left: 1rem; right: 1rem; max-width: none; }
}
'@

# ---------- Index.html com SEO + PWA + scripts ----------
New-File "public/index.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Doce Gula — Lanches e Doces Artesanais | Delivery</title>
  <meta name="description" content="Bateu a gula? A gente resolve. Lanches artesanais, doces e bebidas com entrega rápida. Peça online na Doce Gula.">
  <meta name="theme-color" content="#C9184A">
  <meta name="robots" content="index, follow">

  <!-- Open Graph -->
  <meta property="og:title" content="Doce Gula — Lanches e Doces Artesanais">
  <meta property="og:description" content="Bateu a gula? A gente resolve. Peça online.">
  <meta property="og:type" content="website">
  <meta property="og:image" content="/icons/icon.svg">
  <meta property="og:url" content="https://docegula.com.br/">

  <!-- PWA -->
  <link rel="manifest" href="/manifest.json">
  <link rel="icon" type="image/svg+xml" href="/icons/icon.svg">
  <link rel="apple-touch-icon" href="/icons/icon.svg">

  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/style.css">
  <link rel="stylesheet" href="/css/extra.css">

  <!-- JSON-LD: dados estruturados -->
  <script type="application/ld+json">
  {
    "@context": "https://schema.org",
    "@type": "Restaurant",
    "name": "Doce Gula",
    "description": "Lanches artesanais, doces e bebidas. Delivery rápido.",
    "servesCuisine": ["Lanches", "Doces", "Bebidas"],
    "priceRange": "$$",
    "image": "/icons/icon.svg",
    "url": "https://docegula.com.br",
    "telephone": "+55-11-99999-9999",
    "address": {
      "@type": "PostalAddress",
      "streetAddress": "Rua Exemplo, 123",
      "addressLocality": "São Paulo",
      "addressRegion": "SP",
      "postalCode": "01000-000",
      "addressCountry": "BR"
    },
    "openingHoursSpecification": [
      { "@type": "OpeningHoursSpecification", "dayOfWeek": ["Monday","Tuesday","Wednesday","Thursday","Friday"], "opens": "18:00", "closes": "23:30" },
      { "@type": "OpeningHoursSpecification", "dayOfWeek": ["Saturday","Sunday"], "opens": "12:00", "closes": "23:30" }
    ],
    "acceptsReservations": "False"
  }
  </script>
</head>
<body>
  <a href="#cardapio" class="skip-link" style="position:absolute;left:-9999px;top:0;background:#C9184A;color:#fff;padding:.75rem 1rem;z-index:999">Pular para o cardápio</a>
  <header class="site-header">
    <div class="container header-inner">
      <a href="/" class="logo" aria-label="Doce Gula - Início">Doce Gula</a>
      <nav class="header-nav" aria-label="Menu principal">
        <a href="/conta.html" id="link-conta" class="btn btn-ghost hidden">Minha conta</a>
        <span id="usuario-nome" class="usuario-nome"></span>
        <button id="btn-login" class="btn btn-ghost" type="button">Entrar</button>
        <button id="btn-carrinho" class="btn btn-carrinho" type="button" aria-label="Abrir carrinho">Carrinho <span id="carrinho-contador" class="contador hidden">0</span></button>
      </nav>
    </div>
  </header>

  <section class="hero-section">
    <div class="container hero-conteudo">
      <span class="badge">Artesanal</span>
      <h1>Bateu a gula?<br>A gente resolve.</h1>
      <p>Lanches, doces e bebidas feitos com carinho, entregues rapidinho.</p>
      <a href="#cardapio" class="btn btn-primario">Ver cardápio</a>
    </div>
  </section>

  <section id="cardapio" class="cardapio-section">
    <div class="container">
      <h2 class="section-title">Cardápio</h2>
      <div class="filtros">
        <label for="busca" class="sr-only" style="position:absolute;left:-9999px">Buscar produto</label>
        <input type="text" id="busca" placeholder="Buscar produto..." class="input-busca" aria-label="Buscar produto">
      </div>
      <div id="categorias" class="categorias-pills" role="group" aria-label="Filtrar por categoria"></div>
      <div id="produtos" class="produtos-grid" aria-live="polite"><p class="loading">Carregando produtos...</p></div>
    </div>
  </section>

  <div id="carrinho-overlay" class="drawer-overlay hidden"></div>
  <aside id="carrinho-drawer" class="drawer hidden" aria-label="Carrinho">
    <header class="drawer-header"><h2>Seu carrinho</h2><button id="fechar-carrinho" class="btn-fechar" type="button" aria-label="Fechar carrinho">X</button></header>
    <div id="carrinho-itens" class="drawer-itens"></div>
    <footer class="drawer-footer">
      <div class="total-linha"><span>Total</span><strong id="carrinho-total">R$ 0,00</strong></div>
      <button id="btn-finalizar" class="btn btn-primario btn-block" type="button">Finalizar pedido</button>
    </footer>
  </aside>

  <div id="login-modal" class="modal-overlay hidden">
    <div class="modal">
      <button id="fechar-login" class="btn-fechar modal-fechar" type="button" aria-label="Fechar">X</button>
      <h2 id="login-titulo">Entrar</h2>
      <form id="form-login" class="form">
        <label>Email <input type="email" id="login-email" required autocomplete="email"></label>
        <label>Senha <input type="password" id="login-senha" required autocomplete="current-password"></label>
        <button type="submit" class="btn btn-primario btn-block">Entrar</button>
      </form>
      <form id="form-cadastro" class="form hidden">
        <label>Nome <input type="text" id="cad-nome" required autocomplete="name"></label>
        <label>Email <input type="email" id="cad-email" required autocomplete="email"></label>
        <label>Telefone <input type="tel" id="cad-telefone" autocomplete="tel"></label>
        <label>Senha <input type="password" id="cad-senha" required minlength="6" autocomplete="new-password"></label>
        <button type="submit" class="btn btn-primario btn-block">Cadastrar</button>
      </form>
      <p class="login-toggle"><a href="#" id="toggle-cadastro">Não tem conta? Cadastre-se</a></p>
    </div>
  </div>

  <div id="pwa-banner" class="pwa-banner hidden">
    <strong>Instalar Doce Gula</strong>
    <span style="font-size:.85rem;opacity:.9">Adicione à tela inicial e peça mais rápido.</span>
    <div class="actions">
      <button class="btn-instalar" onclick="instalarPWA()">Instalar</button>
      <button class="btn-depois" onclick="document.getElementById('pwa-banner').classList.add('hidden')">Agora não</button>
    </div>
  </div>

  <div id="toast" class="toast hidden" role="status" aria-live="polite" aria-atomic="true"></div>

  <script src="/js/api.js"></script>
  <script src="/js/carrinho.js"></script>
  <script src="/js/app.js"></script>
  <script src="/js/a11y.js"></script>
  <script src="/js/whatsapp.js"></script>
  <script src="/js/pwa.js"></script>
</body>
</html>
'@

# ---------- checkout e pedido: incluir extra.css + whatsapp + a11y ----------
$checkoutPath = Join-Path (Get-Location) "public\checkout.html"
if (Test-Path $checkoutPath) {
    $c = Get-Content $checkoutPath -Raw
    $c = $c -replace '<link rel="stylesheet" href="/css/style.css">', '<link rel="stylesheet" href="/css/style.css">
  <link rel="stylesheet" href="/css/extra.css">'
    $c = $c -replace '</body>', '  <script src="/js/a11y.js"></script>
  <script src="/js/whatsapp.js"></script>
</body>'
    [System.IO.File]::WriteAllText($checkoutPath, $c, $utf8)
    Write-Host "OK  public/checkout.html (extra + a11y + whatsapp)" -ForegroundColor Green
}

$pedidoPath = Join-Path (Get-Location) "public\pedido.html"
if (Test-Path $pedidoPath) {
    $p = Get-Content $pedidoPath -Raw
    $p = $p -replace '<link rel="stylesheet" href="/css/style.css">', '<link rel="stylesheet" href="/css/style.css">
  <link rel="stylesheet" href="/css/extra.css">'
    $p = $p -replace '</body>', '  <script src="/js/a11y.js"></script>
  <script src="/js/whatsapp.js"></script>
</body>'
    [System.IO.File]::WriteAllText($pedidoPath, $p, $utf8)
    Write-Host "OK  public/pedido.html (extra + a11y + whatsapp)" -ForegroundColor Green
}

# ---------- admin-common.js: adiciona link "Modo cozinha" ----------
$adminCommonPath = Join-Path (Get-Location) "public\js\admin-common.js"
$ac = Get-Content $adminCommonPath -Raw
$oldLinks = @'
  const links = [
    { href: '/admin/', label: 'Dashboard', icon: 'D', key: 'dashboard' },
    { href: '/admin/pedidos.html', label: 'Pedidos', icon: 'P', key: 'pedidos' },
    { href: '/admin/produtos.html', label: 'Produtos', icon: 'X', key: 'produtos' },
    { href: '/admin/categorias.html', label: 'Categorias', icon: 'C', key: 'categorias' },
    { href: '/admin/cupons.html', label: 'Cupons', icon: '%', key: 'cupons' }
  ];
'@
$newLinks = @'
  const links = [
    { href: '/admin/', label: 'Dashboard', icon: 'D', key: 'dashboard' },
    { href: '/admin/pedidos.html', label: 'Pedidos', icon: 'P', key: 'pedidos' },
    { href: '/admin/cozinha.html', label: 'Modo cozinha', icon: 'K', key: 'cozinha' },
    { href: '/admin/produtos.html', label: 'Produtos', icon: 'X', key: 'produtos' },
    { href: '/admin/categorias.html', label: 'Categorias', icon: 'C', key: 'categorias' },
    { href: '/admin/cupons.html', label: 'Cupons', icon: '%', key: 'cupons' }
  ];
'@
if ($ac.Contains($oldLinks)) {
    $ac = $ac.Replace($oldLinks, $newLinks)
    [System.IO.File]::WriteAllText($adminCommonPath, $ac, $utf8)
    Write-Host "OK  public/js/admin-common.js (link Modo cozinha)" -ForegroundColor Green
}

# ---------- server.js: rota /admin/cozinha.html ja e servido pelo static; so confirmar ----------
# (express.static cobre, nada a fazer)

Write-Host ""
Write-Host "Etapa 7A concluida!" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) Abra http://localhost:3000 e veja o botao WhatsApp + DevTools > Application > Manifest" -ForegroundColor Yellow
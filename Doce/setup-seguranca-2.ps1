# setup-seguranca-2.ps1 - v3 (all here-strings)
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }
function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}
function Apply-Replace {
    param([string]$content, [string]$old, [string]$new, [string]$label)
    if ($content.Contains($old)) {
        Write-Host "  OK  $label" -ForegroundColor Green
        return $content.Replace($old, $new)
    }
    Write-Host "  AVISO  $label (nao bateu)" -ForegroundColor Yellow
    return $content
}

# 1. sanitize.js
New-File "public\js\sanitize.js" @'
window.esc = function(v) {
  if (v === null || v === undefined) return '';
  return String(v).replace(/[&<>"']/g, function(c) {
    return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
  });
};
'@

# 2. checkout-gate.js
New-File "public\js\checkout-gate.js" @'
(function() {
  document.addEventListener('DOMContentLoaded', async () => {
    const u = getUsuario();
    if (!u) return;
    if (u.email_verificado === true) return;

    const cart = JSON.parse(localStorage.getItem('carrinho') || '[]');
    if (cart.length === 0) return;

    const grid = document.querySelector('.checkout-grid');
    const steps = document.querySelector('.checkout-steps');
    const gate = document.getElementById('email-gate');
    if (!gate) return;

    function showGate() {
      if (grid) grid.style.display = 'none';
      if (steps) steps.style.display = 'none';
      gate.classList.remove('hidden');
    }
    function hideGate() {
      if (grid) grid.style.display = '';
      if (steps) steps.style.display = '';
      gate.classList.add('hidden');
    }

    showGate();

    try {
      const me = await apiFetch('/auth/me');
      if (me && me.user && me.user.email_verificado) {
        setUsuario(me.user);
        hideGate();
        return;
      }
    } catch (e) {}

    const btn = document.getElementById('btn-gate-reenviar');
    if (btn) {
      btn.addEventListener('click', async () => {
        btn.disabled = true; btn.textContent = 'Enviando...';
        try {
          const r = await apiFetch('/auth/reenviar-verificacao', { method: 'POST' });
          if (r.debug_token) {
            const dbg = document.getElementById('email-gate-debug');
            if (dbg) {
              dbg.classList.remove('hidden');
              dbg.innerHTML = '<strong>DEV:</strong> link de confirma\u00e7\u00e3o: <a href="/verificar-email.html?token=' + encodeURIComponent(r.debug_token) + '">Clique aqui</a>';
            }
          }
          btn.textContent = 'E-mail reenviado!';
        } catch (e) {
          btn.disabled = false; btn.textContent = 'Reenviar e-mail de confirma\u00e7\u00e3o';
          if (typeof toast === 'function') toast(e.message, 'erro');
        }
      });
    }
  });
})();
'@

# 3. Inserir sanitize.js em todos os HTMLs
$htmlCount = 0
Get-ChildItem -Path "public" -Recurse -File -Filter *.html | ForEach-Object {
    $c = [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8)
    if ($c -match '/js/sanitize\.js') { return }
    if ($c -match '<body[^>]*>') {
        $c = [regex]::Replace($c, '(<body[^>]*>)', ('$1' + "`n  <script src=`"/js/sanitize.js`"></script>"), 1)
        [System.IO.File]::WriteAllText($_.FullName, $c, $utf8)
        $htmlCount++
    }
}
Write-Host "OK  sanitize.js em $htmlCount HTMLs" -ForegroundColor Green

# 4. checkout.html: gate div + script
$p = "public\checkout.html"
$c = Read-File $p
if ($c -notmatch 'id="email-gate"') {
    $old = @'
<main class="container checkout-main">
'@
    $new = @'
<main class="container checkout-main">
    <div id="email-gate" class="email-gate hidden">
      <div class="email-gate-card">
        <h2>Confirme seu e-mail</h2>
        <p>Para finalizar pedidos, voc&ecirc; precisa confirmar seu e-mail. Enviamos um link de confirma&ccedil;&atilde;o para o seu endere&ccedil;o cadastrado.</p>
        <p class="email-gate-dica">Verifique sua caixa de entrada (e o spam). Se n&atilde;o recebeu, clique abaixo para reenviar.</p>
        <div class="email-gate-actions">
          <button id="btn-gate-reenviar" type="button" class="btn btn-primario">Reenviar e-mail de confirma&ccedil;&atilde;o</button>
          <a href="/" class="btn btn-secundario">Voltar ao card&aacute;pio</a>
        </div>
        <div id="email-gate-debug" class="email-gate-debug hidden"></div>
      </div>
    </div>
'@
    $c = Apply-Replace $c $old $new "checkout.html gate div"
}
if ($c -notmatch 'checkout-gate\.js') {
    $old = @'
<script src="/js/checkout.js"></script>
'@
    $new = @'
<script src="/js/checkout-gate.js"></script>
  <script src="/js/checkout.js"></script>
'@
    $c = Apply-Replace $c $old $new "checkout.html gate script"
}
Write-File $p $c

# 5. ui-extras.js
$p = "public\js\ui-extras.js"
$c = Read-File $p
$old = @'
'<h3>' + p.nome + '</h3>' +
'@
$new = @'
'<h3>' + esc(p.nome) + '</h3>' +
'@
$c = Apply-Replace $c $old $new "ui-extras h3"
$old = @'
'<p class="produto-desc">' + (p.descricao || '') + '</p>' +
'@
$new = @'
'<p class="produto-desc">' + esc(p.descricao || '') + '</p>' +
'@
$c = Apply-Replace $c $old $new "ui-extras desc"
$old = @'
'<span class="pm-addon-nome">' + a.nome + '</span>' +
'@
$new = @'
'<span class="pm-addon-nome">' + esc(a.nome) + '</span>' +
'@
$c = Apply-Replace $c $old $new "ui-extras addon"
Write-File $p $c

# 6. carrinho.js
$p = "public\js\carrinho.js"
$c = Read-File $p
$old = @'
'<strong>' + item.nome + '</strong>' +
'@
$new = @'
'<strong>' + esc(item.nome) + '</strong>' +
'@
$c = Apply-Replace $c $old $new "carrinho item.nome"
$old = @'
return '+' + a.nome +
'@
$new = @'
return '+' + esc(a.nome) +
'@
$c = Apply-Replace $c $old $new "carrinho addon"
$old = @'
'<div class="sugestao-nome">' + p.nome + '</div>' +
'@
$new = @'
'<div class="sugestao-nome">' + esc(p.nome) + '</div>' +
'@
$c = Apply-Replace $c $old $new "carrinho sugestao"
Write-File $p $c

# 7. admin-pedidos.js
$p = "public\js\admin-pedidos.js"
$c = Read-File $p
$old = @'
'<div class="kanban-card-cliente">' + (p.cliente_nome || 'Cliente') + '</div>' +
'@
$new = @'
'<div class="kanban-card-cliente">' + esc(p.cliente_nome || 'Cliente') + '</div>' +
'@
$c = Apply-Replace $c $old $new "admin-pedidos kanban cliente"
$old = @'
'<span class="kanban-card-cliente">' + (p.cliente_nome || 'Cliente') + '</span>' +
'@
$new = @'
'<span class="kanban-card-cliente">' + esc(p.cliente_nome || 'Cliente') + '</span>' +
'@
$c = Apply-Replace $c $old $new "admin-pedidos span cliente"
$old = @'
'<strong>' + (p.cliente ? p.cliente.nome : 'Cliente') + '</strong>' +
'@
$new = @'
'<strong>' + esc(p.cliente ? p.cliente.nome : 'Cliente') + '</strong>' +
'@
$c = Apply-Replace $c $old $new "admin-pedidos modal cliente"
$old = @'
(p.observacao ? '<p style="margin:.5rem 0"><strong>Obs:</strong> ' + p.observacao + '</p>' : '')
'@
$new = @'
(p.observacao ? '<p style="margin:.5rem 0"><strong>Obs:</strong> ' + esc(p.observacao) + '</p>' : '')
'@
$c = Apply-Replace $c $old $new "admin-pedidos modal obs"
Write-File $p $c

# 8. admin-cozinha.js
$p = "public\js\admin-cozinha.js"
$c = Read-File $p
$old = @'
i.addons.map(a => a.addon_nome).join(', +')
'@
$new = @'
i.addons.map(a => esc(a.addon_nome)).join(', +')
'@
$c = Apply-Replace $c $old $new "cozinha addon"
$old = @'
'<p class="cz-card-obs">Obs: ' + p.observacao + '</p>'
'@
$new = @'
'<p class="cz-card-obs">Obs: ' + esc(p.observacao) + '</p>'
'@
$c = Apply-Replace $c $old $new "cozinha obs geral"
$old = @'
'<p class="cz-card-cliente">' + (p.cliente_nome || 'Cliente')
'@
$new = @'
'<p class="cz-card-cliente">' + esc(p.cliente_nome || 'Cliente')
'@
$c = Apply-Replace $c $old $new "cozinha cliente_nome"
Write-File $p $c

# 9. pedido.js
$p = "public\js\pedido.js"
$c = Read-File $p
$old = @'
i.addons.map(a => a.addon_nome).join(', +')
'@
$new = @'
i.addons.map(a => esc(a.addon_nome)).join(', +')
'@
$c = Apply-Replace $c $old $new "pedido addon"
Write-File $p $c

# 10. admin tables
$p = "public\js\admin-produtos.js"
$c = Read-File $p
$old = @'
'<strong>' + p.nome + '</strong>'
'@
$new = @'
'<strong>' + esc(p.nome) + '</strong>'
'@
$c = Apply-Replace $c $old $new "admin-produtos nome"
Write-File $p $c

$p = "public\js\admin-categorias.js"
$c = Read-File $p
$old = @'
'<strong>' + c.nome + '</strong>'
'@
$new = @'
'<strong>' + esc(c.nome) + '</strong>'
'@
$c = Apply-Replace $c $old $new "admin-categorias nome"
Write-File $p $c

$p = "public\js\admin-cupons.js"
$c = Read-File $p
$old = @'
'<strong>' + c.codigo + '</strong>'
'@
$new = @'
'<strong>' + esc(c.codigo) + '</strong>'
'@
$c = Apply-Replace $c $old $new "admin-cupons codigo"
Write-File $p $c

$p = "public\js\admin-entregas.js"
$c = Read-File $p
$old = @'
'<strong>' + z.bairro + '</strong>'
'@
$new = @'
'<strong>' + esc(z.bairro) + '</strong>'
'@
$c = Apply-Replace $c $old $new "admin-entregas bairro"
Write-File $p $c

# 11. conta.js
$p = "public\js\conta.js"
$c = Read-File $p
$old = @'
'<div class="info"><strong>' + e.rua + ', ' + e.numero +
'@
$new = @'
'<div class="info"><strong>' + esc(e.rua) + ', ' + esc(e.numero) +
'@
$c = Apply-Replace $c $old $new "conta rua/numero"
$old = @'
'<div><strong>' + c.cupom_codigo + '</strong>'
'@
$new = @'
'<div><strong>' + esc(c.cupom_codigo) + '</strong>'
'@
$c = Apply-Replace $c $old $new "conta cupom"
Write-File $p $c

# 12. checkout.js
$p = "public\js\checkout.js"
$c = Read-File $p
$old = @'
'<strong>' + e.rua + ', ' + e.numero + (e.padrao ? ' (padrao)' : '') + '</strong>' +
'@
$new = @'
'<strong>' + esc(e.rua) + ', ' + esc(e.numero) + (e.padrao ? ' (padrao)' : '') + '</strong>' +
'@
$c = Apply-Replace $c $old $new "checkout rua/numero"
$old = @'
'<div class="resumo-item"><span>' + i.quantidade + 'x ' + i.nome + '</span>
'@
$new = @'
'<div class="resumo-item"><span>' + i.quantidade + 'x ' + esc(i.nome) + '</span>
'@
$c = Apply-Replace $c $old $new "checkout item nome"
Write-File $p $c

# 13. imprimir.html
$p = "public\admin\imprimir.html"
$c = Read-File $p
$old = @'
i.addons.map(a => a.addon_nome).join(', +')
'@
$new = @'
i.addons.map(a => esc(a.addon_nome)).join(', +')
'@
$c = Apply-Replace $c $old $new "imprimir addon"
$old = @'
const obsGeral = p.observacao ? '<div class="obs-geral">OBS: ' + p.observacao + '</div>' : '';
'@
$new = @'
const obsGeral = p.observacao ? '<div class="obs-geral">OBS: ' + esc(p.observacao) + '</div>' : '';
'@
$c = Apply-Replace $c $old $new "imprimir obs geral"
$old = @'
'<span class="item-nome">' + i.produto_nome + '</span>
'@
$new = @'
'<span class="item-nome">' + esc(i.produto_nome) + '</span>
'@
$c = Apply-Replace $c $old $new "imprimir produto nome"
Write-File $p $c

# 14. Gate CSS
$p = "public\css\ui-extras.css"
$c = Read-File $p
if ($c -notmatch '\.email-gate') {
    $css = @'

/* === EMAIL GATE (checkout) === */
.email-gate { padding: 2rem 0; }
.email-gate-card {
  max-width: 500px; margin: 0 auto;
  background: white; border-radius: 16px;
  padding: 2rem; text-align: center;
  box-shadow: 0 4px 16px rgba(46, 26, 22, 0.08);
  border-left: 4px solid #FFC43D;
}
.email-gate-card h2 {
  font-family: Fraunces, serif; font-size: 1.5rem;
  color: #2E1A16; margin-bottom: .75rem;
}
.email-gate-card p {
  color: #8A6F68; font-size: .95rem;
  line-height: 1.5; margin-bottom: .5rem;
}
.email-gate-dica {
  font-size: .85rem !important;
  background: rgba(255, 196, 61, 0.15);
  padding: .75rem 1rem;
  border-radius: 10px;
  margin: 1rem 0 1.25rem !important;
}
.email-gate-actions {
  display: flex; gap: .75rem;
  justify-content: center; flex-wrap: wrap;
  margin-top: 1.25rem;
}
.email-gate-debug {
  margin-top: 1.5rem; padding: .75rem;
  background: #FFF7EF; border-radius: 8px;
  font-size: .85rem; color: #666;
}
.email-gate-debug a {
  color: #C9184A; font-weight: 700;
  text-decoration: underline;
}
'@
    Write-File $p ($c + $css)
    Write-Host "OK  ui-extras.css gate styles" -ForegroundColor Green
}

# 15. Admin email form in conta.html
$p = "public\admin\conta.html"
$c = Read-File $p
if ($c -notmatch 'id="form-email"') {
    $old = @'
        <div class="chart-card">
          <h2>Alterar senha</h2>
'@
    $new = @'
        <div class="chart-card" style="margin-bottom:1.5rem">
          <h2>Alterar e-mail</h2>
          <p style="font-size:.9rem;color:#6E6E73;margin-bottom:1rem">Usado para login. Ao trocar, voc&ecirc; ser&aacute; desconectado.</p>
          <form class="form-admin" id="form-email">
            <label>E-mail novo <input type="email" id="email-novo" required autocomplete="email"></label>
            <label>Senha atual <input type="password" id="email-senha" required autocomplete="current-password"></label>
            <button type="submit" class="btn-admin btn-admin-primary btn-block">Alterar e-mail</button>
          </form>
        </div>

        <div class="chart-card">
          <h2>Alterar senha</h2>
'@
    $c = Apply-Replace $c $old $new "admin/conta.html form email"
    Write-File $p $c
}

# 16. Admin email handler
$p = "public\js\admin-conta.js"
$c = Read-File $p
if ($c -notmatch 'form-email') {
    $append = @'

document.addEventListener('DOMContentLoaded', () => {
  const formEmail = document.getElementById('form-email');
  if (!formEmail) return;
  formEmail.addEventListener('submit', async (e) => {
    e.preventDefault();
    const email_novo = document.getElementById('email-novo').value.trim();
    const senha_atual = document.getElementById('email-senha').value;
    const btn = e.target.querySelector('button[type="submit"]');
    btn.disabled = true; btn.textContent = 'Alterando...';
    try {
      await adminFetch('/auth/email', { method: 'PATCH', body: { email_novo, senha_atual } });
      toast('E-mail alterado! Fa\u00e7a login novamente.');
      setTimeout(() => { logout(); }, 1500);
    } catch (err) {
      toast(err.message, 'erro');
      btn.disabled = false; btn.textContent = 'Alterar e-mail';
    }
  });
});
'@
    Write-File $p ($c + $append)
    Write-Host "OK  admin-conta.js form email handler" -ForegroundColor Green
}

# 17. auth-pages.js verify update
$p = "public\js\auth-pages.js"
$c = Read-File $p
if ($c -notmatch 'atualizarUsuarioAposVerificar') {
    $old = @'
    await apiFetch('/auth/verificar-email', { method: 'POST', body: { token } });
    spinner.classList.add('hidden');
'@
    $new = @'
    await apiFetch('/auth/verificar-email', { method: 'POST', body: { token } });
    try {
      if (getUsuario()) {
        const me = await apiFetch('/auth/me');
        if (me && me.user) setUsuario(me.user);
      }
    } catch (e) {}
    spinner.classList.add('hidden');
'@
    $c = Apply-Replace $c $old $new "auth-pages verify update"
    Write-File $p $c
}

# 18. Tests
New-File "tests\api-seguranca-ui.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Escape de HTML (XSS)', () => {
  test('produto com HTML no nome e escapado no catalogo', async ({ page, request }) => {
    const t = await adminToken(request);
    const nomeMalicioso = '<img src=x onerror="window.__xss=1">ProdTeste' + Date.now();
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + t },
      data: { nome: nomeMalicioso, preco: 10, estoque: 5 }
    });
    expect(prod.ok()).toBeTruthy();
    const pid = (await prod.json()).produto.id;

    await page.goto('/');
    await page.waitForSelector('.produto-card', { timeout: 8000 });
    const html = await page.content();
    expect(html).toContain('&lt;img');
    const xssExec = await page.evaluate(() => window.__xss);
    expect(xssExec).toBeUndefined();

    await request.delete('/api/produtos/' + pid, { headers: { Authorization: 'Bearer ' + t } });
  });
});

test.describe('Gate de e-mail no checkout', () => {
  test('cliente nao verificado ve aviso ao abrir checkout', async ({ page, request }) => {
    const email = 'gate-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Gate Cliente', email, senha: 'senha123' } });
    const rd = await reg.json();

    await page.goto('/');
    await page.evaluate((data) => {
      localStorage.setItem('token', data.token);
      localStorage.setItem('refresh_token', data.refresh_token);
      localStorage.setItem('usuario', JSON.stringify(data.user));
      localStorage.setItem('carrinho', JSON.stringify([{ cart_key: '1|', produto_id: 1, nome: 'Teste', preco: 10, quantidade: 1, addons: [] }]));
    }, rd);

    await page.goto('/checkout.html');
    await expect(page.locator('#email-gate')).toBeVisible({ timeout: 5000 });
  });
});

test.describe('Admin trocar email (UI)', () => {
  test('formulario de email presente em /admin/conta.html', async ({ page }) => {
    await page.goto('/admin/login.html');
    await page.fill('#email', ADMIN.email);
    await page.fill('#senha', ADMIN.senha);
    await page.click('button[type="submit"]');
    await page.waitForURL('**/admin/', { timeout: 10000 });

    await page.goto('/admin/conta.html');
    await expect(page.locator('#form-email')).toBeVisible();
    await expect(page.locator('#email-novo')).toBeVisible();
    await expect(page.locator('#email-senha')).toBeVisible();
  });
});
'@

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "SEGURANCA PARTE 2 (v3) aplicada!" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test  (esperado: 114 passed = 111 + 3 novos)" -ForegroundColor Yellow
Write-Host ""
Write-Host "Se algum AVISO amarelo aparecer, me manda o label + arquivo." -ForegroundColor Yellow
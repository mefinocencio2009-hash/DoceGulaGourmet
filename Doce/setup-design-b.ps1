# setup-design-b.ps1 - Design Phase 2: Cart + Checkout UX
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}
function Read-File($p) { return [System.IO.File]::ReadAllText((Join-Path (Get-Location) $p), [System.Text.Encoding]::UTF8) }
function Write-File($p, $c) { [System.IO.File]::WriteAllText((Join-Path (Get-Location) $p), $c, $utf8) }

# === 1. carrinho.js (reescrito com thumb + cross-sell + empty state) ===
Write-Host ""
Write-Host "=== 1. carrinho.js ===" -ForegroundColor Cyan

$carrinhoJs = @'
const carrinho = {
  _chave: 'carrinho',
  itens() { try { return JSON.parse(localStorage.getItem(this._chave) || '[]'); } catch { return []; } },
  salvar(itens) { localStorage.setItem(this._chave, JSON.stringify(itens)); this.atualizarUI(); },
  adicionar(produto, qtd) {
    qtd = qtd || 1;
    const itens = this.itens();
    const idx = itens.findIndex(i => i.produto_id === produto.id);
    if (idx >= 0) itens[idx].quantidade += qtd;
    else itens.push({ produto_id: produto.id, nome: produto.nome, preco: produto.preco, imagem_url: produto.imagem_url, quantidade: qtd, observacao: '' });
    this.salvar(itens);
  },
  remover(id) { this.salvar(this.itens().filter(i => i.produto_id !== id)); },
  alterarQtd(id, qtd) {
    if (qtd <= 0) return this.remover(id);
    const itens = this.itens();
    const it = itens.find(i => i.produto_id === id);
    if (it) { it.quantidade = qtd; this.salvar(itens); }
  },
  total() { return this.itens().reduce((a, i) => a + i.preco * i.quantidade, 0); },
  limpar() { localStorage.removeItem(this._chave); this.atualizarUI(); },
  atualizarUI() {
    const cont = document.getElementById('carrinho-contador');
    if (cont) {
      const q = this.itens().reduce((a, i) => a + i.quantidade, 0);
      cont.textContent = q;
      cont.classList.toggle('hidden', q === 0);
    }
    const totalEl = document.getElementById('carrinho-total');
    if (totalEl) totalEl.textContent = 'R$ ' + this.total().toFixed(2).replace('.', ',');
    const lista = document.getElementById('carrinho-itens');
    if (lista) this.renderItens(lista);
  },
  renderItens(container) {
    const itens = this.itens();
    if (itens.length === 0) {
      if (typeof renderEmptyState === 'function') {
        container.innerHTML = renderEmptyState('carrinho', {
          titulo: 'Seu carrinho est\u00e1 vazio',
          desc: 'Bateu a fome? Escolha algo delicioso do card\u00e1pio!',
          cta: '<a href="/#cardapio" class="btn btn-primario" onclick="var b=document.getElementById(\'fechar-carrinho\'); if(b) b.click();">Ver card\u00e1pio</a>'
        });
      } else {
        container.innerHTML = '<p class="carrinho-vazio">Seu carrinho t\u00e1 vazio</p>';
      }
      const sug = document.getElementById('carrinho-sugestoes');
      if (sug) sug.innerHTML = '';
      return;
    }
    container.innerHTML = itens.map(item => {
      const thumb = item.imagem_url
        ? '<div class="item-thumb" style="background-image:url(\'' + item.imagem_url + '\')"></div>'
        : '<div class="item-thumb"><span>DG</span></div>';
      return '<div class="item-carrinho" data-id="' + item.produto_id + '">' +
        thumb +
        '<div class="item-info">' +
        '<strong>' + item.nome + '</strong>' +
        '<p>R$ ' + item.preco.toFixed(2).replace('.', ',') + '</p>' +
        '<div class="qtd-controle">' +
        '<button type="button" data-action="menos" data-id="' + item.produto_id + '">-</button>' +
        '<span>' + item.quantidade + '</span>' +
        '<button type="button" data-action="mais" data-id="' + item.produto_id + '">+</button>' +
        '</div>' +
        '</div>' +
        '<div class="item-total">' +
        '<strong>R$ ' + (item.preco * item.quantidade).toFixed(2).replace('.', ',') + '</strong>' +
        '<button type="button" class="btn-remover" data-action="remover" data-id="' + item.produto_id + '">Remover</button>' +
        '</div>' +
        '</div>';
    }).join('');

    if (!container._delegado) {
      container.addEventListener('click', (e) => {
        const btn = e.target.closest('button[data-action]');
        if (!btn) return;
        const action = btn.dataset.action;
        const id = Number(btn.dataset.id);
        if (action === 'menos') {
          const item = this.itens().find(i => i.produto_id === id);
          if (item) this.alterarQtd(id, item.quantidade - 1);
        } else if (action === 'mais') {
          const item = this.itens().find(i => i.produto_id === id);
          if (item) this.alterarQtd(id, item.quantidade + 1);
        } else if (action === 'remover') {
          this.remover(id);
        }
      });
      container._delegado = true;
    }

    if (typeof carregarSugestoesCarrinho === 'function') {
      carregarSugestoesCarrinho();
    }
  }
};

async function carregarSugestoesCarrinho() {
  const cont = document.getElementById('carrinho-sugestoes');
  if (!cont) return;
  const itens = carrinho.itens();
  const idsNoCarrinho = new Set(itens.map(i => i.produto_id));
  try {
    const data = await apiFetch('/produtos/mais-pedidos?limit=10');
    const sugestoes = (data.produtos || []).filter(p => !idsNoCarrinho.has(p.id) && p.estoque > 0).slice(0, 3);
    if (sugestoes.length === 0) { cont.innerHTML = ''; return; }
    cont.innerHTML = '<h3 class="sugestoes-titulo">Quem pediu tamb\u00e9m gostou</h3>' +
      '<div class="sugestoes-grid">' +
      sugestoes.map(p =>
        '<button class="sugestao-card" data-sugestao-add="' + p.id + '" type="button">' +
        '<div class="sugestao-img"' + (p.imagem_url ? ' style="background-image:url(\'' + p.imagem_url + '\')"' : '') + '></div>' +
        '<div class="sugestao-nome">' + p.nome + '</div>' +
        '<div class="sugestao-preco">R$ ' + Number(p.preco).toFixed(2).replace('.', ',') + '</div>' +
        '</button>'
      ).join('') +
      '</div>';
    cont.querySelectorAll('[data-sugestao-add]').forEach(btn => {
      btn.addEventListener('click', () => {
        const id = Number(btn.dataset.sugestaoAdd);
        const prod = sugestoes.find(x => x.id === id);
        if (prod) {
          carrinho.adicionar(prod);
          if (typeof toast === 'function') toast(prod.nome + ' adicionado!');
          if (typeof bounceCounter === 'function') bounceCounter();
          carregarSugestoesCarrinho();
        }
      });
    });
  } catch (e) { cont.innerHTML = ''; }
}

window.carrinho = carrinho;
window.carregarSugestoesCarrinho = carregarSugestoesCarrinho;
'@

New-File "public/js/carrinho.js" $carrinhoJs

# === 2. CSS ===
Write-Host ""
Write-Host "=== 2. CSS ===" -ForegroundColor Cyan

$uixPath = "public\css\ui-extras.css"
$uix = Read-File $uixPath

if ($uix -notmatch '\.item-thumb') {
    $newCss = @'

/* === CARRINHO: THUMBNAILS === */
.item-thumb {
  width: 60px;
  height: 60px;
  border-radius: 10px;
  background: linear-gradient(135deg, #FFE4C4, #FFC9D9);
  background-size: cover;
  background-position: center;
  flex-shrink: 0;
  display: flex;
  align-items: center;
  justify-content: center;
  font-family: Fraunces, serif;
  font-weight: 900;
  color: #C9184A;
  font-size: .85rem;
  overflow: hidden;
}

/* === CROSS-SELL === */
.carrinho-sugestoes { padding: 1rem 1.25rem; border-top: 1px solid rgba(46, 26, 22, 0.08); background: white; }
.carrinho-sugestoes:empty { display: none; }
.sugestoes-titulo { font-family: Fraunces, serif; font-size: .95rem; color: #2E1A16; margin-bottom: .75rem; font-weight: 700; }
.sugestoes-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: .5rem; }
.sugestao-card {
  background: #FFF7EF; border-radius: 10px; padding: .5rem;
  border: 1px solid rgba(46, 26, 22, 0.08); cursor: pointer;
  display: flex; flex-direction: column; gap: .35rem;
  transition: transform .15s, border-color .15s;
  text-align: left;
}
.sugestao-card:hover { transform: translateY(-2px); border-color: #C9184A; }
.sugestao-img {
  width: 100%; aspect-ratio: 1; border-radius: 8px;
  background: linear-gradient(135deg, #FFE4C4, #FFC9D9);
  background-size: cover; background-position: center;
}
.sugestao-nome { font-size: .75rem; font-weight: 600; color: #2E1A16; line-height: 1.2; overflow: hidden; text-overflow: ellipsis; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; }
.sugestao-preco { font-size: .8rem; font-weight: 700; color: #E8892F; }

/* === CHECKOUT STEPS === */
.checkout-steps { display: flex; justify-content: center; gap: .75rem; margin-bottom: 2rem; flex-wrap: wrap; }
.checkout-step {
  display: flex; align-items: center; gap: .5rem;
  padding: .5rem 1rem; border-radius: 999px;
  background: white; border: 1px solid rgba(46, 26, 22, 0.08);
  opacity: .55; transition: all .25s;
}
.checkout-step.active { opacity: 1; border-color: #C9184A; box-shadow: 0 2px 8px rgba(201, 24, 74, .15); }
.checkout-step.done { opacity: 1; border-color: #2FA36B; }
.checkout-step.done .step-num { background: #2FA36B; color: white; }
.step-num {
  width: 24px; height: 24px; border-radius: 50%;
  background: rgba(46, 26, 22, 0.08); color: #2E1A16;
  display: flex; align-items: center; justify-content: center;
  font-weight: 700; font-size: .8rem;
}
.checkout-step.active .step-num { background: #C9184A; color: white; }
.step-label { font-size: .85rem; font-weight: 600; color: #2E1A16; }
@media (max-width: 640px) {
  .checkout-step { padding: .4rem .8rem; }
  .step-label { font-size: .75rem; }
  .step-num { width: 20px; height: 20px; font-size: .75rem; }
}

/* === PEDIDO: ETA === */
.pedido-eta {
  background: white;
  border-radius: 16px;
  padding: 1.25rem;
  margin-bottom: 1.5rem;
  text-align: center;
  box-shadow: 0 4px 16px rgba(46, 26, 22, 0.08);
  border-left: 4px solid #C9184A;
}
.eta-num { font-family: Fraunces, serif; font-size: 2rem; font-weight: 900; color: #C9184A; line-height: 1; margin-bottom: .35rem; }
.eta-label { font-size: .9rem; color: #8A6F68; font-weight: 600; }
'@
    Write-File $uixPath ($uix + $newCss)
    Write-Host "  OK  ui-extras.css (thumb + cross-sell + steps + eta)" -ForegroundColor Green
} else {
    Write-Host "  OK  CSS ja existe" -ForegroundColor DarkGray
}

# === 3. index.html: sugestoes no drawer ===
Write-Host ""
Write-Host "=== 3. index.html ===" -ForegroundColor Cyan

$idxPath = "public\index.html"
$idx = Read-File $idxPath
if ($idx -notmatch 'id="carrinho-sugestoes"') {
    $idx = $idx.Replace(
        '<div id="carrinho-itens" class="drawer-itens"></div>',
        '<div id="carrinho-itens" class="drawer-itens"></div>
    <div id="carrinho-sugestoes" class="carrinho-sugestoes"></div>'
    )
    Write-File $idxPath $idx
    Write-Host "  OK  index.html (carrinho-sugestoes)" -ForegroundColor Green
} else { Write-Host "  OK  ja tem" -ForegroundColor DarkGray }

# === 4. conta.html: sugestoes no drawer ===
Write-Host ""
Write-Host "=== 4. conta.html ===" -ForegroundColor Cyan

$contaPath = "public\conta.html"
$conta = Read-File $contaPath
if ($conta -notmatch 'id="carrinho-sugestoes"') {
    $conta = $conta.Replace(
        '<div id="carrinho-itens" class="drawer-itens"></div>',
        '<div id="carrinho-itens" class="drawer-itens"></div>
    <div id="carrinho-sugestoes" class="carrinho-sugestoes"></div>'
    )
    Write-File $contaPath $conta
    Write-Host "  OK  conta.html (carrinho-sugestoes)" -ForegroundColor Green
} else { Write-Host "  OK  ja tem" -ForegroundColor DarkGray }

# === 5. checkout.html: step indicator ===
Write-Host ""
Write-Host "=== 5. checkout.html ===" -ForegroundColor Cyan

$coPath = "public\checkout.html"
$co = Read-File $coPath
if ($co -notmatch 'checkout-steps') {
    $steps = @'
<div class="checkout-steps">
    <div class="checkout-step active"><div class="step-num">1</div><div class="step-label">Entrega</div></div>
    <div class="checkout-step"><div class="step-num">2</div><div class="step-label">Pagamento</div></div>
    <div class="checkout-step"><div class="step-num">3</div><div class="step-label">Confirmar</div></div>
  </div>

  <div class="checkout-grid">
'@
    $co = $co.Replace('<div class="checkout-grid">', $steps)
    if ($co -notmatch 'ui-extras\.css') {
        $co = $co.Replace('<link rel="stylesheet" href="/css/style.css">', '<link rel="stylesheet" href="/css/style.css">
  <link rel="stylesheet" href="/css/ui-extras.css">')
    }
    Write-File $coPath $co
    Write-Host "  OK  checkout.html (step indicator)" -ForegroundColor Green
} else { Write-Host "  OK  ja tem" -ForegroundColor DarkGray }

# === 6. pedido.html: ETA + WhatsApp ===
Write-Host ""
Write-Host "=== 6. pedido.html ===" -ForegroundColor Cyan

$pedPath = "public\pedido.html"
$ped = Read-File $pedPath

if ($ped -notmatch 'id="pedido-eta"') {
    $ped = $ped.Replace(
        '<h1 id="pedido-titulo">Pedido</h1>',
        '<h1 id="pedido-titulo">Pedido</h1>
    <div id="pedido-eta" class="pedido-eta hidden"></div>'
    )
    Write-Host "  OK  pedido-eta adicionado" -ForegroundColor Green
}

if ($ped -notmatch 'id="pedido-whatsapp"') {
    $ped = $ped.Replace(
        '<a href="/" class="btn btn-secundario">Voltar ao cardapio</a>',
        '<a id="pedido-whatsapp" class="btn btn-secundario hidden" target="_blank" rel="noopener" style="margin-right:.5rem">Falar no WhatsApp</a>
    <a href="/" class="btn btn-secundario">Voltar ao cardapio</a>'
    )
    Write-Host "  OK  pedido-whatsapp adicionado" -ForegroundColor Green
}

if ($ped -notmatch 'ui-extras\.css') {
    $ped = $ped.Replace('<link rel="stylesheet" href="/css/style.css">', '<link rel="stylesheet" href="/css/style.css">
  <link rel="stylesheet" href="/css/ui-extras.css">')
}

Write-File $pedPath $ped
Write-Host "  OK  pedido.html atualizado" -ForegroundColor Green

# === 7. pedido.js: renderEta + renderWhatsApp ===
Write-Host ""
Write-Host "=== 7. pedido.js ===" -ForegroundColor Cyan

$pedJsPath = "public\js\pedido.js"
$pedJs = Read-File $pedJsPath

if ($pedJs -notmatch 'function renderEta') {
    $etaFuncs = @'
async function renderEta(pedido) {
  const el = document.getElementById('pedido-eta');
  if (!el) return;
  if (pedido.status === 'ENTREGUE' || pedido.status === 'CANCELADO') {
    el.classList.add('hidden');
    return;
  }
  try {
    const cfg = await getConfig();
    const tipo = pedido.tipo_entrega === 'retirada' ? 'retirada' : 'entrega';
    const tempoTotal = Number(tipo === 'retirada' ? cfg.tempo_retirada_min : cfg.tempo_entrega_min) || 40;
    const criado = new Date(pedido.criado_em).getTime();
    const agora = Date.now();
    const minPassados = Math.floor((agora - criado) / 60000);
    const restante = tempoTotal - minPassados;
    if (restante > 0) {
      el.innerHTML = '<div class="eta-num">~' + restante + ' min</div><div class="eta-label">' + (tipo === 'retirada' ? 'para retirada' : 'para chegar') + '</div>';
    } else {
      el.innerHTML = '<div class="eta-num" style="color: var(--sucesso)">Chegando!</div><div class="eta-label">Logo menos</div>';
    }
    el.classList.remove('hidden');
  } catch (e) {}
}

async function renderWhatsApp(pedido) {
  const el = document.getElementById('pedido-whatsapp');
  if (!el) return;
  if (pedido.status === 'ENTREGUE' || pedido.status === 'CANCELADO') {
    el.classList.add('hidden');
    return;
  }
  try {
    const cfg = await getConfig();
    const numero = (cfg.whatsapp_loja || '').replace(/\D/g, '');
    if (!numero) { el.classList.add('hidden'); return; }
    const msg = 'Oi! Quero falar sobre meu pedido #' + pedido.id + '.';
    el.href = 'https://wa.me/' + numero + '?text=' + encodeURIComponent(msg);
    el.classList.remove('hidden');
  } catch (e) {}
}

'@
    $pedJs = $etaFuncs + $pedJs

    if ($pedJs.Contains('const p = data.pedido;')) {
        $pedJs = $pedJs.Replace('const p = data.pedido;', "const p = data.pedido;`n    renderEta(p);`n    renderWhatsApp(p);")
        Write-Host "  OK  chamadas renderEta/renderWhatsApp inseridas" -ForegroundColor Green
    } else {
        Write-Host "  AVISO  nao achei 'const p = data.pedido;' - verifica manualmente" -ForegroundColor Yellow
    }

    Write-File $pedJsPath $pedJs
    Write-Host "  OK  pedido.js atualizado" -ForegroundColor Green
} else { Write-Host "  OK  ja tem" -ForegroundColor DarkGray }

# === 8. Testes ===
Write-Host ""
Write-Host "=== 8. Testes ===" -ForegroundColor Cyan

New-File "tests/api-design-b.spec.js" @'
import { test, expect } from '@playwright/test';

test.describe('Design Phase 2', () => {
  test('carrinho mostra thumbnail do produto', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('.produto-card [data-add]', { timeout: 8000 });
    await page.locator('.produto-card [data-add]').first().click();
    await page.click('#btn-carrinho');
    await page.waitForSelector('.item-thumb', { timeout: 5000 });
    await expect(page.locator('.item-thumb').first()).toBeVisible();
  });

  test('carrinho tem secao de sugestoes', async ({ page }) => {
    await page.goto('/');
    await page.waitForSelector('.produto-card [data-add]', { timeout: 8000 });
    await page.locator('.produto-card [data-add]').first().click();
    await page.click('#btn-carrinho');
    await page.waitForSelector('#carrinho-sugestoes', { timeout: 3000 });
    const secao = page.locator('#carrinho-sugestoes');
    expect(await secao.count()).toBeGreaterThan(0);
  });

  test('checkout.html contem step indicator', async ({ request }) => {
    const r = await request.get('/checkout.html');
    const html = await r.text();
    expect(html).toContain('checkout-steps');
    expect(html).toContain('checkout-step');
  });

  test('pedido.html contem ETA e WhatsApp', async ({ request }) => {
    const r = await request.get('/pedido.html');
    const html = await r.text();
    expect(html).toContain('pedido-eta');
    expect(html).toContain('pedido-whatsapp');
  });

  test('carrinho.js exporta carregarSugestoesCarrinho e item-thumb', async ({ request }) => {
    const r = await request.get('/js/carrinho.js');
    const js = await r.text();
    expect(js).toContain('carregarSugestoesCarrinho');
    expect(js).toContain('item-thumb');
  });

  test('pedido.js exporta renderEta e renderWhatsApp', async ({ request }) => {
    const r = await request.get('/js/pedido.js');
    const js = await r.text();
    expect(js).toContain('renderEta');
    expect(js).toContain('renderWhatsApp');
  });
});
'@

Write-Host ""
Write-Host "================================================" -ForegroundColor Cyan
Write-Host "DESIGN PHASE 2 aplicada!" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. Thumbnails no carrinho (mini-fotos dos itens)" -ForegroundColor White
Write-Host "  2. Cross-sell no carrinho (Quem pediu tambem gostou)" -ForegroundColor White
Write-Host "  3. Checkout com step indicator visual" -ForegroundColor White
Write-Host "  4. Order tracking: ETA em destaque" -ForegroundColor White
Write-Host "  5. Order tracking: botao Falar no WhatsApp" -ForegroundColor White
Write-Host "  6. Empty state do carrinho mais amigavel" -ForegroundColor White
Write-Host "  7. Testes: +6 novos" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test (esperado: 90 passed)" -ForegroundColor Yellow
Write-Host "  3) Ctrl+Shift+R e teste visual" -ForegroundColor Yellow
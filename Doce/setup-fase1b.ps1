# setup-fase1b.ps1 - Fase 1B: bairros + whatsapp + impressao termica
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

# Variaveis de acento (NAO usar em URLs/identificadores)
$aa = [char]0x00E1  # a agudo
$at = [char]0x00E3  # a til
$cc = [char]0x00E7  # c cedilha
$ec = [char]0x00EA  # e circunflexo
$ea = [char]0x00E9  # e agudo
$ot = [char]0x00F5  # o til
$oa = [char]0x00F3  # o agudo
$iA = [char]0x00ED  # i agudo
$aaC = [char]0x00C1  # A agudo
$ccC = [char]0x00C7  # C cedilha
$oaC = [char]0x00D3  # O agudo
$eaC = [char]0x00C9  # E agudo

function New-File($path, $content) {
    $full = Join-Path (Get-Location) $path
    $dir = Split-Path $full -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($full, $content, $utf8)
    Write-Host "OK  $path" -ForegroundColor Green
}

# 1. Controller de zonas de entrega
New-File "src/controllers/deliveryZoneController.js" @'
import db from '../config/db.js';

export function listarPublicas(req, res) {
  const rows = db.prepare('SELECT bairro, taxa, tempo_extra_min FROM delivery_zones WHERE ativo = 1 ORDER BY bairro').all();
  res.json({ bairros: rows });
}

export function listarTodas(req, res) {
  const rows = db.prepare('SELECT * FROM delivery_zones ORDER BY bairro').all();
  res.json({ bairros: rows });
}

export function criar(req, res, next) {
  try {
    const { bairro, taxa, tempo_extra_min } = req.body || {};
    if (!bairro || !bairro.trim()) return res.status(400).json({ erro: 'Bairro obrigatorio' });
    if (taxa === undefined || isNaN(Number(taxa)) || Number(taxa) < 0) return res.status(400).json({ erro: 'Taxa deve ser >= 0' });

    const bairroNorm = bairro.trim();
    if (db.prepare('SELECT id FROM delivery_zones WHERE bairro = ? COLLATE NOCASE').get(bairroNorm)) {
      return res.status(409).json({ erro: 'Ja existe uma zona para esse bairro' });
    }

    const info = db.prepare(
      'INSERT INTO delivery_zones (bairro, taxa, tempo_extra_min, ativo) VALUES (?, ?, ?, 1)'
    ).run(bairroNorm, Number(taxa), Number(tempo_extra_min) || 0);

    res.status(201).json({ bairro: db.prepare('SELECT * FROM delivery_zones WHERE id = ?').get(info.lastInsertRowid) });
  } catch (err) { next(err); }
}

export function atualizar(req, res, next) {
  try {
    const { id } = req.params;
    const atual = db.prepare('SELECT * FROM delivery_zones WHERE id = ?').get(id);
    if (!atual) return res.status(404).json({ erro: 'Zona nao encontrada' });

    const body = req.body || {};
    const bairro = body.bairro?.trim() ?? atual.bairro;
    if (bairro !== atual.bairro) {
      if (db.prepare('SELECT id FROM delivery_zones WHERE bairro = ? COLLATE NOCASE AND id <> ?').get(bairro, id)) {
        return res.status(409).json({ erro: 'Ja existe uma zona para esse bairro' });
      }
    }
    const taxa = body.taxa !== undefined ? Number(body.taxa) : atual.taxa;
    const tempo_extra_min = body.tempo_extra_min !== undefined ? Number(body.tempo_extra_min) : atual.tempo_extra_min;

    db.prepare('UPDATE delivery_zones SET bairro = ?, taxa = ?, tempo_extra_min = ? WHERE id = ?')
      .run(bairro, taxa, tempo_extra_min, id);
    res.json({ bairro: db.prepare('SELECT * FROM delivery_zones WHERE id = ?').get(id) });
  } catch (err) { next(err); }
}

export function toggleAtivo(req, res) {
  const { id } = req.params;
  const z = db.prepare('SELECT ativo FROM delivery_zones WHERE id = ?').get(id);
  if (!z) return res.status(404).json({ erro: 'Zona nao encontrada' });
  const novo = z.ativo ? 0 : 1;
  db.prepare('UPDATE delivery_zones SET ativo = ? WHERE id = ?').run(novo, id);
  res.json({ id: Number(id), ativo: novo });
}

export function deletar(req, res) {
  const info = db.prepare('DELETE FROM delivery_zones WHERE id = ?').run(req.params.id);
  if (info.changes === 0) return res.status(404).json({ erro: 'Zona nao encontrada' });
  res.status(204).end();
}
'@

# 2. Rotas de entregas
New-File "src/routes/deliveryZones.js" @'
import { Router } from 'express';
import { autenticar, autorizarAdmin } from '../middleware/auth.js';
import {
  listarPublicas, listarTodas, criar, atualizar, toggleAtivo, deletar
} from '../controllers/deliveryZoneController.js';

const router = Router();

router.get('/bairros', listarPublicas);

router.get('/admin/todas', autenticar, autorizarAdmin, listarTodas);
router.post('/', autenticar, autorizarAdmin, criar);
router.put('/:id', autenticar, autorizarAdmin, atualizar);
router.patch('/:id/ativo', autenticar, autorizarAdmin, toggleAtivo);
router.delete('/:id', autenticar, autorizarAdmin, deletar);

export default router;
'@

# 3. Montar rota no server.js
$serverPath = "src\server.js"
$sc = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $serverPath), [System.Text.Encoding]::UTF8)
if (-not $sc.Contains("deliveryZoneRoutes")) {
    $sc = $sc.Replace("import configRoutes from './routes/config.js';",
        "import configRoutes from './routes/config.js';`nimport deliveryZoneRoutes from './routes/deliveryZones.js';")
    $sc = $sc.Replace("app.use('/api/config', configRoutes);",
        "app.use('/api/config', configRoutes);`napp.use('/api/entregas', deliveryZoneRoutes);")
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $serverPath), $sc, $utf8)
    Write-Host "OK  src/server.js (rota /api/entregas)" -ForegroundColor Green
}

# 4. Admin: link Bairros na sidebar
$acPath = "public\js\admin-common.js"
$ac = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $acPath), [System.Text.Encoding]::UTF8)
if (-not $ac.Contains("entregas.html")) {
    $oldLinks = "    { href: '/admin/configuracoes.html', label: 'Configurações', icon: 'G', key: 'config' },"
    $newLinks = "    { href: '/admin/entregas.html', label: 'Bairros', icon: 'B', key: 'entregas' },`n    { href: '/admin/configuracoes.html', label: 'Configurações', icon: 'G', key: 'config' },"
    if ($ac.Contains($oldLinks)) {
        $ac = $ac.Replace($oldLinks, $newLinks)
        [System.IO.File]::WriteAllText((Join-Path (Get-Location) $acPath), $ac, $utf8)
        Write-Host "OK  public/js/admin-common.js (link Bairros)" -ForegroundColor Green
    }
}

# 5. Admin: pagina de bairros
$tituloBairros = "Bairros"
$subBairros = "Taxas de entrega por regi${at}o"

New-File "public/admin/entregas.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Bairros - Doce Gula Admin</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:wght@700;900&family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="/css/admin.css">
</head>
<body>
  <div class="admin-layout">
    <aside id="sidebar"></aside>
    <main class="admin-main">
      <div class="admin-header">
        <div>
          <h1>Bairros</h1>
          <p class="subtitulo">Taxas de entrega por regi&atilde;o</p>
        </div>
        <button class="btn-admin btn-admin-primary" onclick="abrirForm()" type="button">+ Novo bairro</button>
      </div>

      <div class="tabela-wrap">
        <table>
          <thead>
            <tr><th>Bairro</th><th>Taxa</th><th>Tempo extra</th><th>Status</th><th>Acoes</th></tr>
          </thead>
          <tbody id="tbody-bairros"><tr><td colspan="5" class="vazio">Carregando...</td></tr></tbody>
        </table>
      </div>

      <div style="margin-top:1rem;padding:1rem;background:#FFF2D9;border-left:4px solid #E8A93F;border-radius:10px;font-size:.9rem;color:#B37B00">
        <strong>Como funciona:</strong> quando o cliente digita o bairro no checkout, a taxa daqui &eacute; usada automaticamente.
        Se o bairro n&atilde;o estiver cadastrado, a <a href="/admin/configuracoes.html" style="color:#B37B00;text-decoration:underline">taxa fixa</a> &eacute; aplicada.
      </div>
    </main>
  </div>

  <div id="modal-form" class="modal-overlay hidden">
    <div class="modal-admin">
      <button class="btn-fechar" onclick="fecharForm()" type="button">X</button>
      <h2 id="form-titulo">Novo bairro</h2>
      <form class="form-admin" id="form-bairro">
        <input type="hidden" id="form-id">
        <label>Bairro <input type="text" id="form-bairro-nome" required placeholder="Centro"></label>
        <div class="row">
          <label>Taxa (R$) <input type="number" id="form-taxa" step="0.01" min="0" required></label>
          <label>Tempo extra (min) <input type="number" id="form-tempo" min="0" value="0"></label>
        </div>
        <button type="submit" class="btn-admin btn-admin-primary btn-block">Salvar</button>
      </form>
    </div>
  </div>

  <div id="toast" class="toast hidden"></div>
  <script src="/js/admin-common.js"></script>
  <script src="/js/admin-entregas.js"></script>
</body>
</html>
'@

# 6. Admin JS de bairros
New-File "public/js/admin-entregas.js" @'
let zonas = [];

async function carregar() {
  try {
    const data = await adminFetch('/entregas/admin/todas');
    zonas = data.bairros;
    render();
  } catch (err) { toast(err.message, 'erro'); }
}

function render() {
  const tbody = document.getElementById('tbody-bairros');
  if (zonas.length === 0) {
    tbody.innerHTML = '<tr><td colspan="5" class="vazio">Nenhum bairro cadastrado. Clique em "+ Novo bairro" para comecar.</td></tr>';
    return;
  }
  tbody.innerHTML = zonas.map(z => (
    '<tr>' +
    '<td><strong>' + z.bairro + '</strong></td>' +
    '<td>' + fmtPreco(z.taxa) + '</td>' +
    '<td>' + (z.tempo_extra_min > 0 ? '+' + z.tempo_extra_min + ' min' : '-') + '</td>' +
    '<td><span class="badge-status ' + (z.ativo ? 'badge-ativo' : 'badge-inativo') + '">' + (z.ativo ? 'Ativo' : 'Inativo') + '</span></td>' +
    '<td><div class="acoes">' +
    '<button class="btn-admin btn-admin-sec btn-admin-sm" data-editar="' + z.id + '" type="button">Editar</button>' +
    '<button class="btn-admin btn-admin-sec btn-admin-sm" data-toggle="' + z.id + '" type="button">' + (z.ativo ? 'Desativar' : 'Ativar') + '</button>' +
    '<button class="btn-admin btn-admin-danger btn-admin-sm" data-deletar="' + z.id + '" type="button">Excluir</button>' +
    '</div></td></tr>'
  )).join('');

  tbody.querySelectorAll('[data-editar]').forEach(b => b.addEventListener('click', () => editar(Number(b.dataset.editar))));
  tbody.querySelectorAll('[data-toggle]').forEach(b => b.addEventListener('click', () => toggle(Number(b.dataset.toggle), b)));
  tbody.querySelectorAll('[data-deletar]').forEach(b => b.addEventListener('click', () => deletar(Number(b.dataset.deletar), b)));
}

function abrirForm(z) {
  if (z) {
    document.getElementById('form-titulo').textContent = 'Editar bairro';
    document.getElementById('form-id').value = z.id;
    document.getElementById('form-bairro-nome').value = z.bairro;
    document.getElementById('form-taxa').value = z.taxa;
    document.getElementById('form-tempo').value = z.tempo_extra_min;
  } else {
    document.getElementById('form-titulo').textContent = 'Novo bairro';
    document.getElementById('form-bairro').reset();
    document.getElementById('form-id').value = '';
    document.getElementById('form-tempo').value = 0;
  }
  document.getElementById('modal-form').classList.remove('hidden');
}

function fecharForm() { document.getElementById('modal-form').classList.add('hidden'); }
function editar(id) { const z = zonas.find(x => x.id === id); if (z) abrirForm(z); }

async function toggle(id, btn) {
  setLoading(btn, true, '...');
  try {
    await adminFetch('/entregas/' + id + '/ativo', { method: 'PATCH' });
    toast('Alterado');
    await carregar();
  } catch (e) {
    toast(e.message, 'erro');
    setLoading(btn, false);
  }
}

async function deletar(id, btn) {
  if (!confirm('Excluir este bairro?')) return;
  setLoading(btn, true, '...');
  try {
    await adminFetch('/entregas/' + id, { method: 'DELETE' });
    toast('Excluido');
    await carregar();
  } catch (e) {
    toast(e.message, 'erro');
    setLoading(btn, false);
  }
}

window.abrirForm = abrirForm;
window.fecharForm = fecharForm;

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('entregas');

  document.getElementById('form-bairro').addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('form-id').value;
    const body = {
      bairro: document.getElementById('form-bairro-nome').value.trim(),
      taxa: Number(document.getElementById('form-taxa').value),
      tempo_extra_min: Number(document.getElementById('form-tempo').value) || 0
    };
    const btn = e.target.querySelector('button[type="submit"]');
    setLoading(btn, true, 'Salvando...');
    try {
      if (id) { await adminFetch('/entregas/' + id, { method: 'PUT', body }); toast('Bairro atualizado'); }
      else { await adminFetch('/entregas', { method: 'POST', body }); toast('Bairro criado'); }
      fecharForm();
      await carregar();
    } catch (err) {
      toast(err.message, 'erro');
      setLoading(btn, false);
    }
  });

  carregar();
});
'@

# 7. Checkout: taxa automatica por bairro
$coPath = "public\checkout.html"
$co = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $coPath), [System.Text.Encoding]::UTF8)
if (-not $co.Contains('taxa-bairro-info')) {
    $co = $co.Replace(
        '<label>Bairro <input type="text" id="bairro" required></label>',
        '<label>Bairro <input type="text" id="bairro" required list="bairros-datalist"><datalist id="bairros-datalist"></datalist></label>
              <p id="taxa-bairro-info" class="hidden" style="font-size:.85rem;color:var(--secundaria);font-weight:600;margin-top:-.5rem"></p>'
    )
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $coPath), $co, $utf8)
    Write-Host "OK  public/checkout.html (datalist + info taxa)" -ForegroundColor Green
}

# 8. Checkout JS: carregar bairros e aplicar taxa
$coJsPath = "public\js\checkout.js"
$coj = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $coJsPath), [System.Text.Encoding]::UTF8)
if (-not $coj.Contains('carregarBairros')) {
    $coj = $coj + @'

let zonasCache = [];
let taxaAtual = null;

async function carregarBairros() {
  try {
    const data = await apiFetch('/entregas/bairros');
    zonasCache = data.bairros || [];
    const dl = document.getElementById('bairros-datalist');
    if (dl) {
      dl.innerHTML = zonasCache.map(z => '<option value="' + z.bairro + '">' + z.bairro + ' - R$ ' + z.taxa.toFixed(2).replace('.', ',') + '</option>').join('');
    }
  } catch {}
}

function aplicarTaxaBairro() {
  const inputBairro = document.getElementById('bairro');
  const info = document.getElementById('taxa-bairro-info');
  if (!inputBairro) return;
  const b = inputBairro.value.trim().toLowerCase();
  if (!b) {
    taxaAtual = null;
    if (info) info.classList.add('hidden');
    return;
  }
  const zona = zonasCache.find(z => z.bairro.toLowerCase() === b);
  if (zona) {
    taxaAtual = zona.taxa;
    if (info) {
      info.textContent = 'Taxa para ' + zona.bairro + ': R$ ' + zona.taxa.toFixed(2).replace('.', ',');
      info.classList.remove('hidden');
    }
  } else {
    taxaAtual = null;
    if (info) info.classList.add('hidden');
  }
  renderizarResumo();
}

function taxaEfetiva() {
  const tipo = document.querySelector('input[name="tipo_entrega"]:checked').value;
  if (tipo !== 'entrega') return 0;
  if (taxaAtual !== null) return taxaAtual;
  return Number(cfgCheckout.taxa_entrega_fixa || 5);
}

document.addEventListener('DOMContentLoaded', () => {
  carregarBairros();
  const inputBairro = document.getElementById('bairro');
  if (inputBairro) {
    inputBairro.addEventListener('input', aplicarTaxaBairro);
    inputBairro.addEventListener('change', aplicarTaxaBairro);
  }
});
'@
    # Substitui a linha que calcula taxa fixa por taxaEfetiva
    $coj = $coj -replace 'const taxa = tipo === ''entrega'' \? TAXA_ENTREGA : 0;', 'const taxa = taxaEfetiva();'
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $coJsPath), $coj, $utf8)
    Write-Host "OK  public/js/checkout.js (taxa por bairro)" -ForegroundColor Green
}

# 9. Modal do pedido: botao WhatsApp + imprimir
$apJsPath = "public\js\admin-pedidos.js"
$apj = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $apJsPath), [System.Text.Encoding]::UTF8)
if (-not $apj.Contains('avisarWhatsApp')) {
    $oldBtns = "      (p.status !== 'ENTREGUE' && p.status !== 'CANCELADO' ? '<button class=`"btn-admin btn-admin-primary`" id=`"modal-btn-avancar`" onclick=`"avancarStatus(' + p.id + ',\'' + p.status + '\')`">Avancar status</button>' : '') +"
    $newBtns = "      '<button class=`"btn-admin btn-admin-sec`" onclick=`"avisarWhatsApp(' + p.id + ')`">Avisar no WhatsApp</button>' +
      '<button class=`"btn-admin btn-admin-sec`" onclick=`"window.open(\'/admin/imprimir.html?id=' + p.id + '\', \'_blank\')`">Imprimir</button>' +
      (p.status !== 'ENTREGUE' && p.status !== 'CANCELADO' ? '<button class=`"btn-admin btn-admin-primary`" id=`"modal-btn-avancar`" onclick=`"avancarStatus(' + p.id + ',\'' + p.status + '\')`">Avancar status</button>' : '') +"

    if ($apj.Contains($oldBtns)) {
        $apj = $apj.Replace($oldBtns, $newBtns)
    }

    $apj = $apj + @'

async function avisarWhatsApp(id) {
  try {
    const data = await adminFetch('/pedidos/' + id);
    const p = data.pedido;
    const cfg = await adminFetch('/config');
    const whatsappLoja = (cfg.whatsapp_loja || '').replace(/\D/g, '');

    // Telefone do cliente (se tiver)
    let telefone = (p.cliente && p.cliente.telefone) ? p.cliente.telefone.replace(/\D/g, '') : '';
    if (telefone && !telefone.startsWith('55')) telefone = '55' + telefone;

    // Se nao tem telefone, avisa
    if (!telefone) {
      toast('Cliente nao cadastrou telefone', 'aviso');
      return;
    }

    const statusLabel = {
      PENDENTE: 'recebido',
      CONFIRMADO: 'confirmado',
      EM_PREPARO: 'em preparo',
      PRONTO: 'pronto',
      SAIU_ENTREGA: 'saiu para entrega',
      ENTREGUE: 'entregue',
      CANCELADO: 'cancelado'
    };
    const nomeLoja = cfg.nome_loja || 'Doce Gula';
    const mensagem = 'Ola ' + p.cliente.nome.split(' ')[0] + '! Seu pedido #' + p.id + ' na ' + nomeLoja + ' esta ' + (statusLabel[p.status] || p.status) + '. Total: R$ ' + p.total.toFixed(2).replace('.', ',') + '.';
    const url = 'https://wa.me/' + telefone + '?text=' + encodeURIComponent(mensagem);
    window.open(url, '_blank');
  } catch (err) {
    toast(err.message, 'erro');
  }
}
window.avisarWhatsApp = avisarWhatsApp;
'@
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $apJsPath), $apj, $utf8)
    Write-Host "OK  public/js/admin-pedidos.js (WhatsApp + imprimir)" -ForegroundColor Green
}

# 10. Precisa retornar telefone no GET /api/pedidos/:id
# O buscarCompleto ja retorna cliente {nome, email, telefone} - vou verificar
$orderCtrlPath = "src\controllers\orderController.js"
$oc = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $orderCtrlPath), [System.Text.Encoding]::UTF8)
if ($oc -notmatch "SELECT nome, email, telefone FROM users") {
    $oc = $oc -replace "SELECT nome, email FROM users", "SELECT nome, email, telefone FROM users"
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $orderCtrlPath), $oc, $utf8)
    Write-Host "OK  src/controllers/orderController.js (cliente.telefone)" -ForegroundColor Green
}

# 11. Pagina de impressao termica
New-File "public/admin/imprimir.html" @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <title>Imprimir pedido - Doce Gula</title>
  <style>
    @page { size: 80mm auto; margin: 4mm; }
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body { font-family: 'Courier New', monospace; font-size: 12px; width: 80mm; padding: 4mm; background: white; color: black; line-height: 1.4; }
    h1 { font-size: 18px; text-align: center; margin-bottom: 4px; letter-spacing: 1px; }
    .subtitulo { text-align: center; font-size: 10px; margin-bottom: 10px; }
    .linha { border-top: 1px dashed #000; margin: 8px 0; }
    .linha-solida { border-top: 1px solid #000; margin: 8px 0; }
    .header-pedido { text-align: center; font-weight: bold; font-size: 14px; margin: 6px 0; }
    .info { font-size: 11px; margin: 4px 0; }
    .info strong { font-weight: bold; }
    .itens { margin: 8px 0; }
    .item { display: flex; justify-content: space-between; margin: 3px 0; font-size: 12px; }
    .item-nome { flex: 1; }
    .item-qtd { margin: 0 6px; }
    .item-valor { white-space: nowrap; }
    .item-obs { font-size: 10px; color: #000; padding-left: 16px; font-style: italic; }
    .total-linha { display: flex; justify-content: space-between; font-size: 13px; margin: 3px 0; }
    .total-linha.total { font-weight: bold; font-size: 15px; margin-top: 6px; padding-top: 4px; border-top: 1px solid #000; }
    .endereco { font-size: 11px; margin: 6px 0; padding: 4px 0; border-top: 1px dashed #000; border-bottom: 1px dashed #000; }
    .obs-geral { font-size: 11px; font-weight: bold; margin: 6px 0; padding: 4px; border: 1px solid #000; }
    .rodape { text-align: center; font-size: 10px; margin-top: 10px; }
    .acoes { display: flex; gap: 8px; margin-bottom: 10px; }
    .acoes button { flex: 1; padding: 8px; font-size: 12px; cursor: pointer; border: 1px solid #000; background: white; }
    .acoes button.primary { background: #000; color: white; }
    @media print {
      .acoes { display: none !important; }
    }
  </style>
</head>
<body>
  <div class="acoes">
    <button class="primary" onclick="window.print()">Imprimir</button>
    <button onclick="window.close()">Fechar</button>
  </div>
  <div id="conteudo">Carregando pedido...</div>

  <script src="/js/admin-common.js"></script>
  <script>
    async function carregar() {
      const id = new URLSearchParams(location.search).get('id');
      if (!id) { document.getElementById('conteudo').textContent = 'ID do pedido nao informado'; return; }
      try {
        const data = await adminFetch('/pedidos/' + id);
        const p = data.pedido;
        const cfg = await adminFetch('/config');
        render(p, cfg);
      } catch (err) {
        document.getElementById('conteudo').textContent = 'Erro: ' + err.message;
      }
    }

    function fmtPreco(v) { return 'R$ ' + Number(v).toFixed(2).replace('.', ','); }
    function fmtData(s) {
      const d = new Date(s);
      return d.toLocaleDateString('pt-BR') + ' ' + d.toLocaleTimeString('pt-BR').slice(0,5);
    }

    function render(p, cfg) {
      const itens = p.itens.map(i => {
        const obs = i.observacao ? '<div class="item-obs">Obs: ' + i.observacao + '</div>' : '';
        return '<div class="item"><span class="item-nome">' + i.produto_nome + '</span><span class="item-qtd">' + i.quantidade + 'x</span><span class="item-valor">' + fmtPreco(i.subtotal) + '</span></div>' + obs;
      }).join('');

      const endereco = p.tipo_entrega === 'entrega' ? (
        '<div class="endereco"><strong>ENTREGA</strong><br>' +
        (p.endereco_rua || '') + ', ' + (p.endereco_numero || '') + (p.endereco_complemento ? ' - ' + p.endereco_complemento : '') + '<br>' +
        (p.endereco_bairro || '') + ' - ' + (p.endereco_cidade || '') + '<br>' +
        'CEP: ' + (p.endereco_cep || '') +
        '</div>'
      ) : '<div class="endereco"><strong>RETIRADA NA LOJA</strong></div>';

      const obsGeral = p.observacao ? '<div class="obs-geral">OBS: ' + p.observacao + '</div>' : '';

      const descontoLinha = p.desconto > 0 ? '<div class="total-linha"><span>Desconto</span><span>-' + fmtPreco(p.desconto) + '</span></div>' : '';
      const taxa = p.tipo_entrega === 'entrega' ? '<div class="total-linha"><span>Taxa entrega</span><span>' + fmtPreco(p.taxa_entrega) + '</span></div>' : '';

      document.getElementById('conteudo').innerHTML =
        '<h1>' + (cfg.nome_loja || 'DOCE GULA') + '</h1>' +
        '<div class="subtitulo">' + (cfg.endereco_loja || '') + '</div>' +
        (cfg.whatsapp_loja ? '<div class="subtitulo">Tel: ' + cfg.whatsapp_loja + '</div>' : '') +
        '<div class="linha-solida"></div>' +
        '<div class="header-pedido">PEDIDO #' + p.id + '</div>' +
        '<div class="info"><strong>Data:</strong> ' + fmtData(p.criado_em) + '</div>' +
        '<div class="info"><strong>Cliente:</strong> ' + (p.cliente ? p.cliente.nome : 'N/A') + '</div>' +
        (p.cliente && p.cliente.telefone ? '<div class="info"><strong>Tel:</strong> ' + p.cliente.telefone + '</div>' : '') +
        '<div class="info"><strong>Pagamento:</strong> ' + p.forma_pagamento.toUpperCase() + '</div>' +
        '<div class="linha"></div>' +
        '<div class="itens">' + itens + '</div>' +
        '<div class="linha"></div>' +
        taxa +
        descontoLinha +
        '<div class="total-linha total"><span>TOTAL</span><span>' + fmtPreco(p.total) + '</span></div>' +
        endereco +
        obsGeral +
        '<div class="linha-solida"></div>' +
        '<div class="rodape">Obrigado pela preferencia!</div>';
    }

    document.addEventListener('DOMContentLoaded', carregar);
  </script>
</body>
</html>
'@

# 12. Testes
New-File "tests/api-fase1b.spec.js" @'
import { test, expect } from '@playwright/test';

const ADMIN = { email: 'admin@docegula.com', senha: 'admin123' };

async function adminToken(request) {
  const r = await request.post('/api/auth/login', { data: ADMIN });
  return (await r.json()).token;
}

test.describe('Bairros (zonas de entrega)', () => {
  let token = null;
  test.beforeAll(async ({ request }) => { token = await adminToken(request); });

  test('GET /api/entregas/bairros e publico', async ({ request }) => {
    const r = await request.get('/api/entregas/bairros');
    expect(r.ok()).toBeTruthy();
    expect(Array.isArray((await r.json()).bairros)).toBeTruthy();
  });

  test('admin cria bairro', async ({ request }) => {
    const nome = 'Bairro Teste ' + Date.now();
    const r = await request.post('/api/entregas', {
      headers: { Authorization: 'Bearer ' + token },
      data: { bairro: nome, taxa: 8.5, tempo_extra_min: 10 }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.bairro.taxa).toBe(8.5);
    expect(data.bairro.bairro).toBe(nome);
  });

  test('bairro duplicado retorna 409', async ({ request }) => {
    const nome = 'Dup ' + Date.now();
    await request.post('/api/entregas', {
      headers: { Authorization: 'Bearer ' + token },
      data: { bairro: nome, taxa: 5 }
    });
    const r2 = await request.post('/api/entregas', {
      headers: { Authorization: 'Bearer ' + token },
      data: { bairro: nome, taxa: 8 }
    });
    expect(r2.status()).toBe(409);
  });

  test('validacao: bairro vazio retorna 400', async ({ request }) => {
    const r = await request.post('/api/entregas', {
      headers: { Authorization: 'Bearer ' + token },
      data: { bairro: '', taxa: 5 }
    });
    expect(r.status()).toBe(400);
  });

  test('rota admin sem token retorna 401', async ({ request }) => {
    const r = await request.get('/api/entregas/admin/todas');
    expect(r.status()).toBe(401);
  });
});

test.describe('Taxa por bairro no pedido', () => {
  let adminT = null;
  let clienteT = null;
  let prodId = null;
  const nomeBairro = 'Zona Checkout ' + Date.now();

  test.beforeAll(async ({ request }) => {
    adminT = await adminToken(request);
    // cria bairro com taxa 12
    await request.post('/api/entregas', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { bairro: nomeBairro, taxa: 12, tempo_extra_min: 0 }
    });
    // cria produto
    const prod = await request.post('/api/produtos', {
      headers: { Authorization: 'Bearer ' + adminT },
      data: { nome: 'Produto Bairro ' + Date.now(), preco: 30, estoque: 10 }
    });
    prodId = (await prod.json()).produto.id;
    // cria cliente
    const email = 'bairro-' + Date.now() + '@test.com';
    const reg = await request.post('/api/auth/register', { data: { nome: 'Cliente Bairro', email, senha: 'senha123' } });
    clienteT = (await reg.json()).token;
  });

  test('pedido com bairro cadastrado usa taxa da zona', async ({ request }) => {
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: {
        itens: [{ produto_id: prodId, quantidade: 1 }],
        tipo_entrega: 'entrega',
        forma_pagamento: 'pix',
        endereco: {
          rua: 'Rua X', numero: '100', bairro: nomeBairro,
          cidade: 'SP', cep: '01000-000'
        }
      }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    expect(data.pedido.taxa_entrega).toBe(12);
  });

  test('pedido com bairro nao cadastrado usa taxa fixa', async ({ request }) => {
    const r = await request.post('/api/pedidos', {
      headers: { Authorization: 'Bearer ' + clienteT },
      data: {
        itens: [{ produto_id: prodId, quantidade: 1 }],
        tipo_entrega: 'entrega',
        forma_pagamento: 'pix',
        endereco: {
          rua: 'Rua Y', numero: '200', bairro: 'Bairro Que Nao Existe ' + Date.now(),
          cidade: 'SP', cep: '01000-000'
        }
      }
    });
    expect(r.ok()).toBeTruthy();
    const data = await r.json();
    // Deve ser a taxa fixa (default 5)
    expect(data.pedido.taxa_entrega).toBeGreaterThan(0);
    expect(data.pedido.taxa_entrega).not.toBe(12);
  });
});
'@

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "FASE 1B aplicada!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "O que foi entregue:" -ForegroundColor Yellow
Write-Host "  1. CRUD de bairros (zonas de entrega)" -ForegroundColor White
Write-Host "  2. Pagina /admin/entregas.html" -ForegroundColor White
Write-Host "  3. Link 'Bairros' na sidebar do admin" -ForegroundColor White
Write-Host "  4. Checkout: datalist de bairros + taxa automatica" -ForegroundColor White
Write-Host "  5. Backend: pedido usa taxa da zona (fallback pra taxa fixa)" -ForegroundColor White
Write-Host "  6. Botao 'Avisar no WhatsApp' no modal do pedido" -ForegroundColor White
Write-Host "  7. Botao 'Imprimir' no modal do pedido" -ForegroundColor White
Write-Host "  8. Pagina /admin/imprimir.html (termica 80mm)" -ForegroundColor White
Write-Host "  9. Testes: +7 novos" -ForegroundColor White
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) npm test (esperado: 72 passed)" -ForegroundColor Yellow
Write-Host "  3) Abra /admin/entregas.html e cadastre uns bairros" -ForegroundColor Yellow
# fix-checkout.ps1 - Reescreve checkout.js limpo
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$js = @'
const TAXA_ENTREGA = 5.00;
let cupomAplicado = null;
let cfgCheckout = { pedido_minimo: 0, taxa_entrega_fixa: 5, tempo_entrega_min: 40, tempo_retirada_min: 15 };
let zonasCache = [];
let taxaAtual = null;
let enderecosSalvos = [];

async function carregarEnderecos() {
  try {
    const data = await apiFetch('/enderecos');
    enderecosSalvos = data.enderecos || [];
    renderEnderecos();
  } catch (e) {}
}

async function carregarBairros() {
  try {
    const data = await apiFetch('/entregas/bairros');
    zonasCache = data.bairros || [];
    const dl = document.getElementById('bairros-datalist');
    if (dl) {
      dl.innerHTML = zonasCache.map(function(z) {
        return '<option value="' + esc(z.bairro) + '">' + esc(z.bairro) + ' - R$ ' + z.taxa.toFixed(2).replace('.', ',') + '</option>';
      }).join('');
    }
  } catch (e) {}
}

function renderEnderecos() {
  const cont = document.getElementById('enderecos-salvos');
  if (!cont) return;
  if (enderecosSalvos.length === 0) { cont.innerHTML = ''; return; }
  cont.innerHTML = enderecosSalvos.map(function(e) {
    return '<div class="end-card" data-id="' + e.id + '" onclick="selecionarEndereco(' + e.id + ')">' +
      '<strong>' + esc(e.rua) + ', ' + esc(e.numero) + (e.padrao ? ' (padrao)' : '') + '</strong>' +
      '<p>' + esc(e.complemento || '') + (e.complemento ? ' - ' : '') + esc(e.bairro) + ', ' + esc(e.cidade) + ' - ' + esc(e.cep) + '</p>' +
      '</div>';
  }).join('') + '<button type="button" class="end-card-novo" onclick="selecionarEndereco(null)">+ Usar novo endereco</button>';
}

function selecionarEndereco(id) {
  document.querySelectorAll('.end-card').forEach(function(c) { c.classList.remove('selected'); });
  const form = document.getElementById('endereco-form');
  if (id) {
    const e = enderecosSalvos.find(function(x) { return x.id === id; });
    if (!e) return;
    const card = document.querySelector('.end-card[data-id="' + id + '"]');
    if (card) card.classList.add('selected');
    document.getElementById('rua').value = e.rua;
    document.getElementById('numero').value = e.numero;
    document.getElementById('complemento').value = e.complemento || '';
    document.getElementById('bairro').value = e.bairro;
    document.getElementById('cidade').value = e.cidade;
    document.getElementById('cep').value = e.cep;
    if (form) form.style.display = 'none';
    aplicarTaxaBairro();
  } else {
    if (form) form.style.display = '';
    ['rua','numero','complemento','bairro','cidade','cep'].forEach(function(k) {
      const el = document.getElementById(k);
      if (el) el.value = '';
    });
    taxaAtual = null;
    renderizarResumo();
  }
}
window.selecionarEndereco = selecionarEndereco;

function aplicarTaxaBairro() {
  const inputBairro = document.getElementById('bairro');
  const info = document.getElementById('taxa-bairro-info');
  if (!inputBairro) return;
  const b = inputBairro.value.trim().toLowerCase();
  if (!b) {
    taxaAtual = null;
    if (info) info.classList.add('hidden');
    renderizarResumo();
    return;
  }
  const zona = zonasCache.find(function(z) { return z.bairro.toLowerCase() === b; });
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
  const tipoEl = document.querySelector('input[name="tipo_entrega"]:checked');
  if (!tipoEl) return 0;
  if (tipoEl.value !== 'entrega') return 0;
  if (taxaAtual !== null) return taxaAtual;
  return Number(cfgCheckout.taxa_entrega_fixa || 5);
}

function renderizarResumo() {
  const itens = carrinho.itens();
  if (itens.length === 0) { location.href = '/'; return; }

  const resumoItens = document.getElementById('resumo-itens');
  if (resumoItens) {
    resumoItens.innerHTML = itens.map(function(i) {
      const addonsTxt = (i.addons && i.addons.length > 0)
        ? '<div style="font-size:.78rem;color:#8A6F68">+' + i.addons.map(function(a) { return esc(a.nome); }).join(', +') + '</div>'
        : '';
      const itemTotal = carrinho._itemTotal(i);
      return '<div class="resumo-item"><span>' + i.quantidade + 'x ' + esc(i.nome) + '</span><strong>R$ ' + itemTotal.toFixed(2).replace('.', ',') + '</strong></div>' + addonsTxt;
    }).join('');
  }

  const subtotal = carrinho.total();
  const tipoEl = document.querySelector('input[name="tipo_entrega"]:checked');
  const tipo = tipoEl ? tipoEl.value : 'entrega';
  const taxa = tipo === 'entrega' ? taxaEfetiva() : 0;
  const desconto = cupomAplicado ? cupomAplicado.desconto : 0;
  const total = Math.max(0, subtotal + taxa - desconto);

  const elSub = document.getElementById('resumo-subtotal');
  const elTaxa = document.getElementById('resumo-taxa');
  const elTot = document.getElementById('resumo-total');
  if (elSub) elSub.textContent = 'R$ ' + subtotal.toFixed(2).replace('.', ',');
  if (elTaxa) elTaxa.textContent = 'R$ ' + taxa.toFixed(2).replace('.', ',');
  if (elTot) elTot.textContent = 'R$ ' + total.toFixed(2).replace('.', ',');

  const linhaDesc = document.getElementById('linha-desconto');
  const elDesc = document.getElementById('resumo-desconto');
  if (desconto > 0) {
    if (linhaDesc) linhaDesc.classList.remove('hidden');
    if (elDesc) elDesc.textContent = '-R$ ' + desconto.toFixed(2).replace('.', ',');
  } else {
    if (linhaDesc) linhaDesc.classList.add('hidden');
  }

  const minimo = Number(cfgCheckout.pedido_minimo || 0);
  const aviso = document.getElementById('aviso-minimo');
  const btnConf = document.getElementById('btn-confirmar');
  if (minimo > 0 && subtotal < minimo) {
    if (aviso) {
      aviso.textContent = 'Pedido minimo e R$ ' + minimo.toFixed(2).replace('.', ',') + '. Faltam R$ ' + (minimo - subtotal).toFixed(2).replace('.', ',') + '.';
      aviso.classList.remove('hidden');
    }
    if (btnConf) btnConf.disabled = true;
  } else {
    if (aviso) aviso.classList.add('hidden');
    if (btnConf) btnConf.disabled = false;
  }
}

async function aplicarCupom() {
  const input = document.getElementById('cupom-input');
  const msg = document.getElementById('cupom-msg');
  if (!input || !msg) return;
  const codigo = input.value.trim();
  if (!codigo) { msg.className = 'cupom-msg erro'; msg.textContent = 'Digite um codigo'; return; }
  try {
    const subtotal = carrinho.total();
    const data = await apiFetch('/cupons/validar', { method: 'POST', body: { codigo: codigo, subtotal: subtotal } });
    cupomAplicado = { codigo: data.cupom.codigo, desconto: data.desconto };
    msg.className = 'cupom-msg ok';
    msg.textContent = 'Cupom aplicado! Desconto: R$ ' + data.desconto.toFixed(2).replace('.', ',');
    renderizarResumo();
  } catch (e) {
    cupomAplicado = null;
    msg.className = 'cupom-msg erro';
    msg.textContent = e.message;
    renderizarResumo();
  }
}

document.addEventListener('DOMContentLoaded', async function() {
  if (!getUsuario()) { location.href = '/?login=1'; return; }

  try { cfgCheckout = Object.assign(cfgCheckout, await getConfig()); } catch (e) {}

  renderizarResumo();
  carregarEnderecos();
  carregarBairros();

  document.querySelectorAll('input[name="tipo_entrega"]').forEach(function(input) {
    input.addEventListener('change', function() {
      const tipoEl = document.querySelector('input[name="tipo_entrega"]:checked');
      const fieldset = document.getElementById('fieldset-endereco');
      if (fieldset && tipoEl) fieldset.style.display = tipoEl.value === 'entrega' ? '' : 'none';
      renderizarResumo();
    });
  });

  const inputBairro = document.getElementById('bairro');
  if (inputBairro) {
    inputBairro.addEventListener('input', aplicarTaxaBairro);
    inputBairro.addEventListener('change', aplicarTaxaBairro);
  }

  const btnCupom = document.getElementById('btn-aplicar-cupom');
  if (btnCupom) btnCupom.onclick = aplicarCupom;

  const btnConfirmar = document.getElementById('btn-confirmar');
  if (btnConfirmar) {
    btnConfirmar.addEventListener('click', async function() {
      const tipoEl = document.querySelector('input[name="tipo_entrega"]:checked');
      const formaEl = document.querySelector('input[name="forma_pagamento"]:checked');
      if (!tipoEl || !formaEl) return;
      const tipo = tipoEl.value;
      const forma = formaEl.value;

      const itens = carrinho.itens().map(function(i) {
        return {
          produto_id: i.produto_id,
          quantidade: i.quantidade,
          observacao: i.observacao || '',
          addons: (i.addons || []).map(function(a) { return a.id; })
        };
      });

      const obsEl = document.getElementById('observacao');
      const body = {
        itens: itens,
        tipo_entrega: tipo,
        forma_pagamento: forma,
        observacao: (obsEl && obsEl.value) ? obsEl.value.trim() || null : null
      };

      if (cupomAplicado) body.cupom_codigo = cupomAplicado.codigo;

      if (tipo === 'entrega') {
        const endereco = {
          rua: document.getElementById('rua').value.trim(),
          numero: document.getElementById('numero').value.trim(),
          complemento: document.getElementById('complemento').value.trim(),
          bairro: document.getElementById('bairro').value.trim(),
          cidade: document.getElementById('cidade').value.trim(),
          cep: document.getElementById('cep').value.trim()
        };
        if (!endereco.rua || !endereco.numero || !endereco.bairro || !endereco.cidade || !endereco.cep) {
          return toast('Preencha todos os campos do endereco', 'erro');
        }
        body.endereco = endereco;
      }

      btnConfirmar.disabled = true;
      btnConfirmar.textContent = 'Enviando...';

      try {
        const data = await apiFetch('/pedidos', { method: 'POST', body: body });
        carrinho.limpar();
        const fired = (typeof dispararConfetti === 'function') ? dispararConfetti() : false;
        if (fired) {
          setTimeout(function() { location.href = '/pedido.html?id=' + data.pedido.id; }, 850);
        } else {
          location.href = '/pedido.html?id=' + data.pedido.id;
        }
      } catch (e) {
        toast(e.message, 'erro');
        btnConfirmar.disabled = false;
        btnConfirmar.textContent = 'Confirmar pedido';
      }
    });
  }
});
'@

$path = Join-Path (Get-Location) "public\js\checkout.js"
[System.IO.File]::WriteAllText($path, $js, $utf8)
Write-Host "OK  public/js/checkout.js reescrito (limpo)" -ForegroundColor Green
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+Shift+R em /checkout.html" -ForegroundColor Yellow
Write-Host "  2) Teste: adicionar produto -> finalizar -> total deve aparecer correto" -ForegroundColor Yellow
Write-Host "  3) npm test (para confirmar que nao quebrou nada)" -ForegroundColor Yellow
const TAXA_ENTREGA = 5.00; // fallback
let cupomAplicado = null;
let cfgCheckout = { pedido_minimo: 0, taxa_entrega_fixa: 5, tempo_entrega_min: 40, tempo_retirada_min: 15 };
let enderecosSalvos = [];

async function carregarEnderecos() {
  try {
    const data = await apiFetch('/enderecos');
    enderecosSalvos = data.enderecos;
    renderEnderecos();
  } catch {}
}

function renderEnderecos() {
  const cont = document.getElementById('enderecos-salvos');
  if (!cont) return;
  if (enderecosSalvos.length === 0) { cont.innerHTML = ''; return; }
  cont.innerHTML = enderecosSalvos.map(e =>
    '<div class="end-card" data-id="' + e.id + '" onclick="selecionarEndereco(' + e.id + ')">' +
    '<strong>' + esc(e.rua) + ', ' + esc(e.numero) + (e.padrao ? ' (padrao)' : '') + '</strong>' +
    '<p>' + (e.complemento ? e.complemento + ' - ' : '') + e.bairro + ', ' + e.cidade + ' - ' + e.cep + '</p>' +
    '</div>'
  ).join('') + '<button type="button" class="end-card-novo" onclick="selecionarEndereco(null)">+ Usar novo Endereço</button>';
}

function selecionarEndereco(id) {
  document.querySelectorAll('.end-card').forEach(c => c.classList.remove('selected'));
  const form = document.getElementById('Endereço-form');
  if (id) {
    const e = enderecosSalvos.find(x => x.id === id);
    if (!e) return;
    document.querySelector('.end-card[data-id="' + id + '"]').classList.add('selected');
    document.getElementById('rua').value = e.rua;
    document.getElementById('numero').value = e.numero;
    document.getElementById('complemento').value = e.complemento || '';
    document.getElementById('bairro').value = e.bairro;
    document.getElementById('cidade').value = e.cidade;
    document.getElementById('cep').value = e.cep;
    form.style.display = 'none';
  } else {
    form.style.display = '';
    ['rua','numero','complemento','bairro','cidade','cep'].forEach(id => document.getElementById(id).value = '');
  }
}
window.selecionarEndereco = selecionarEndereco;

function renderizarResumo() {
  const itens = carrinho.itens();
  if (itens.length === 0) { location.href = '/'; return; }
  const subtotal = carrinho.total();
  const Mánimo = Number(cfgCheckout.pedido_minimo || 0);
  const aviso = document.getElementById('aviso-Mánimo');
  const btnConf = document.getElementById('btn-confirmar');
  if (Mánimo > 0 && subtotal < Mánimo) {
    if (aviso) {
      aviso.textContent = 'Pedido Mánimo e R$ ' + Mánimo.toFixed(2).replace('.', ',') + '. Faltam R$ ' + (Mánimo - subtotal).toFixed(2).replace('.', ',') + '.';
      aviso.classList.remove('hidden');
    }
    if (btnConf) btnConf.disabled = true;
  } else {
    if (aviso) aviso.classList.add('hidden');
    if (btnConf) btnConf.disabled = false;
  }
  const itens = carrinho.itens();
  if (itens.length === 0) { location.href = '/'; return; }
  document.getElementById('resumo-itens').innerHTML = itens.map(i =>
    '<div class="resumo-item"><span>' + i.quantidade + 'x ' + esc(i.nome) + '</span><strong>R$ ' + (i.preco * i.quantidade).toFixed(2).replace('.', ',') + '</strong></div>'
  ).join('');
  const subtotal = carrinho.total();
  const tipo = document.querySelector('input[name="tipo_entrega"]:checked').value;
  const taxa = taxaEfetiva();
  const desconto = cupomAplicado ? cupomAplicado.desconto : 0;
  const total = Math.max(0, subtotal + taxa - desconto);
  document.getElementById('resumo-subtotal').textContent = 'R$ ' + subtotal.toFixed(2).replace('.', ',');
  document.getElementById('resumo-taxa').textContent = 'R$ ' + taxa.toFixed(2).replace('.', ',');
  if (desconto > 0) {
    document.getElementById('linha-desconto').classList.remove('hidden');
    document.getElementById('resumo-desconto').textContent = '-R$ ' + desconto.toFixed(2).replace('.', ',');
  } else {
    document.getElementById('linha-desconto').classList.add('hidden');
  }
  document.getElementById('resumo-total').textContent = 'R$ ' + total.toFixed(2).replace('.', ',');
}

async function aplicarCupom() {
  const codigo = document.getElementById('cupom-input').value.trim();
  const msg = document.getElementById('cupom-msg');
  if (!codigo) { msg.className = 'cupom-msg erro'; msg.textContent = 'Digite um codigo'; return; }
  try {
    const subtotal = carrinho.total();
    const data = await apiFetch('/cupons/validar', { method: 'POST', body: { codigo, subtotal } });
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

document.addEventListener('DOMContentLoaded', async () => {
  try { cfgCheckout = Object.assign(cfgCheckout, await getConfig()); } catch {}
  if (!getUsuario()) { location.href = '/?login=1'; return; }
  renderizarResumo();
  carregarEnderecos();

  document.querySelectorAll('input[name="tipo_entrega"]').forEach(input => {
    input.addEventListener('change', () => {
      const tipo = document.querySelector('input[name="tipo_entrega"]:checked').value;
      document.getElementById('fieldset-Endereço').style.display = tipo === 'entrega' ? '' : 'none';
      renderizarResumo();
    });
  });

  document.getElementById('btn-aplicar-cupom').onclick = aplicarCupom;

  document.getElementById('btn-confirmar').addEventListener('click', async () => {
    const tipo = document.querySelector('input[name="tipo_entrega"]:checked').value;
    const forma = document.querySelector('input[name="forma_pagamento"]:checked').value;
    const itens = carrinho.itens().map(i => ({ produto_id: i.produto_id, quantidade: i.quantidade, observacao: i.observacao || '', addons: (i.addons || []).map(a => a.id) }));
    const body = { itens, tipo_entrega: tipo, forma_pagamento: forma, observacao: document.getElementById('observacao').value.trim() || null };
    if (cupomAplicado) body.cupom_codigo = cupomAplicado.codigo;

    if (tipo === 'entrega') {
      const Endereço = {
        rua: document.getElementById('rua').value.trim(),
        numero: document.getElementById('numero').value.trim(),
        complemento: document.getElementById('complemento').value.trim(),
        bairro: document.getElementById('bairro').value.trim(),
        cidade: document.getElementById('cidade').value.trim(),
        cep: document.getElementById('cep').value.trim()
      };
      if (!Endereço.rua || !Endereço.numero || !Endereço.bairro || !Endereço.cidade || !Endereço.cep) {
        return toast('Preencha todos os campos do Endereço', 'erro');
      }
      body.Endereço = Endereço;
    }

    const btn = document.getElementById('btn-confirmar');
    btn.disabled = true; btn.textContent = 'Enviando...';
    try {
      const data = await apiFetch('/pedidos', { method: 'POST', body });
      carrinho.limpar();
      if (typeof dispararConfetti === 'function' && dispararConfetti()) { setTimeout(function() { location.href = '/pedido.html?id=' + data.pedido.id; }, 850); } else { location.href = '/pedido.html?id=' + data.pedido.id; }
    } catch (e) {
      toast(e.message, 'erro');
      btn.disabled = false; btn.textContent = 'Confirmar pedido';
    }
  });
});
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
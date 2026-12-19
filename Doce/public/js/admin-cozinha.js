const STATUS_PRIORIDADE = { PENDENTE: 0, CONFIRMADO: 1, EM_PREPARO: 2, PRONTO: 3 };
const STATUS_LABEL = { PENDENTE: 'Novo', CONFIRMADO: 'Confirmado', EM_PREPARO: 'Em preparo', PRONTO: 'Pronto' };
const PROXIMO = { PENDENTE: 'CONFIRMADO', CONFIRMADO: 'EM_PREPARO', EM_PREPARO: 'PRONTO', PRONTO: 'SAIU_ENTREGA' };

let audioCtx = null;
let ultimoPendentes = null;
let timer = null;

function tempoMinutos(data) {
  return Math.floor((Date.now() - new Date(data).getTime()) / 60000);
}

function classeTempo(data) {
  const min = tempoMinutos(data);
  if (min >= 15) return 'cz-tempo-vermelho';
  if (min >= 8) return 'cz-tempo-amarelo';
  return 'cz-tempo-verde';
}

function tocarSom() {
  if (!audioCtx) return;
  const osc = audioCtx.createOscillator();
  const gain = audioCtx.createGain();
  osc.connect(gain); gain.connect(audioCtx.destination);
  osc.frequency.value = 880; osc.type = 'sine';
  gain.gain.setValueAtTime(0.3, audioCtx.currentTime);
  gain.gain.exponentialRampToValueAtTime(0.001, audioCtx.currentTime + 0.6);
  osc.start(); osc.stop(audioCtx.currentTime + 0.6);
}

async function carregar(silencioso) {
  try {
    const data = await adminFetch('/pedidos?por_pagina=500');
    const ativos = data.pedidos
      .filter(p => ['PENDENTE', 'CONFIRMADO', 'EM_PREPARO', 'PRONTO'].includes(p.status))
      .sort((a, b) => {
        const pa = STATUS_PRIORIDADE[a.status] !== undefined ? STATUS_PRIORIDADE[a.status] : 9;
        const pb = STATUS_PRIORIDADE[b.status] !== undefined ? STATUS_PRIORIDADE[b.status] : 9;
        if (pa !== pb) return pa - pb;
        return new Date(a.criado_em) - new Date(b.criado_em);
      });

    const pendentes = ativos.filter(p => p.status === 'PENDENTE').length;
    if (!silencioso && ultimoPendentes !== null && pendentes > ultimoPendentes) {
      tocarSom();
      toast('Novo pedido na cozinha!', 'aviso');
    }
    ultimoPendentes = pendentes;

    renderizar(ativos);
  } catch (err) {
    if (!silencioso) document.getElementById('cz-lista').innerHTML = '<p class="cz-loading">Erro: ' + err.message + '</p>';
  }
}

function renderizar(pedidos) {
  document.getElementById('cz-resumo').textContent = pedidos.length + ' pedido' + (pedidos.length === 1 ? '' : 's') + ' ativo' + (pedidos.length === 1 ? '' : 's');
  const lista = document.getElementById('cz-lista');
  if (pedidos.length === 0) {
    lista.innerHTML = '<div class="cz-vazio"><div class="cz-vazio-icone">\u2713</div><h2>Tudo em dia!</h2><p>Nenhum pedido ativo no momento.</p></div>';
    return;
  }
  lista.innerHTML = pedidos.map(p => renderCard(p)).join('');
}

function renderCard(p) {
  const min = tempoMinutos(p.criado_em);
  const classe = classeTempo(p.criado_em);
  const itens = (p.itens && p.itens.length > 0)
    ? p.itens.map(i => { const ad = (i.addons && i.addons.length > 0) ? ' <em>+' + i.addons.map(a => esc(a.addon_nome)).join(', +') + '</em>' : ''; const obs = i.observacao ? ' <em>(' + i.observacao + ')</em>' : ''; return '<li><strong>' + i.quantidade + 'x</strong> ' + i.produto_nome + ad + obs + '</li>'; }).join('')
    : '<li style="opacity:.5">Sem itens</li>';
  const obs = p.observacao ? '<p class="cz-card-obs">Obs: ' + esc(p.observacao) + '</p>' : '';
  const proxLabel = p.status === 'PRONTO' ? 'Saiu pra entrega' : 'Avan\u00e7ar';
  return '<div class="cz-card ' + classe + '" data-pedido="' + p.id + '">' +
    '<div class="cz-card-top">' +
    '<span class="cz-card-numero">#' + p.id + '</span>' +
    '<span class="cz-card-tempo">' + min + 'min</span>' +
    '</div>' +
    '<span class="cz-card-status cz-status-' + p.status + '">' + (STATUS_LABEL[p.status] || p.status) + '</span>' +
    '<p class="cz-card-cliente">' + esc(p.cliente_nome || 'Cliente') + ' \u00b7 ' + (p.tipo_entrega === 'retirada' ? 'Retirada' : 'Entrega') + '</p>' +
    '<ul class="cz-card-itens">' + itens + '</ul>' +
    obs +
    '<div class="cz-card-acoes">' +
    '<button class="cz-btn-avancar" onclick="avancar(' + p.id + ',\'' + p.status + '\')">' + proxLabel + ' \u2192</button>' +
    '<button class="cz-btn-cancelar" onclick="cancelarPedido(' + p.id + ')">Cancelar</button>' +
    '</div></div>';
}

async function avancar(id, status) {
  const proximo = PROXIMO[status];
  if (!proximo) return;
  try {
    const r = await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: proximo } });
    if (r && r.cupons_fidelidade && r.cupons_fidelidade.length > 0) {
      toast('Cliente ganhou ' + r.cupons_fidelidade.length + ' cupom(ns) de fidelidade!', 'sucesso');
    } else {
      toast('Pedido #' + id + ' avan\u00e7ado');
    }
    await carregar(true);
  } catch (err) { toast(err.message, 'erro'); }
}
window.avancar = avancar;

async function cancelarPedido(id) {
  if (!confirm('Cancelar pedido #' + id + '?')) return;
  try {
    await adminFetch('/pedidos/' + id + '/cancelar', { method: 'PATCH' });
    toast('Pedido cancelado');
    await carregar(true);
  } catch (err) { toast(err.message, 'erro'); }
}
window.cancelarPedido = cancelarPedido;

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;

  const btnSom = document.getElementById('cz-som');
  const somAtivo = localStorage.getItem('cz_som_ativo') === '1';
  btnSom.textContent = 'Som: ' + (somAtivo ? 'ON' : 'OFF');
  if (somAtivo) {
    try { audioCtx = new (window.AudioContext || window.webkitAudioContext)(); } catch (e) {}
  }
  btnSom.onclick = () => {
    if (localStorage.getItem('cz_som_ativo') === '1') {
      localStorage.setItem('cz_som_ativo', '0');
      btnSom.textContent = 'Som: OFF';
      audioCtx = null;
    } else {
      try {
        audioCtx = new (window.AudioContext || window.webkitAudioContext)();
        localStorage.setItem('cz_som_ativo', '1');
        btnSom.textContent = 'Som: ON';
        tocarSom();
        toast('Som ativado');
      } catch (e) { toast('N\u00e3o foi poss\u00edvel ativar o som', 'erro'); }
    }
  };

  document.getElementById('cz-fullscreen').onclick = () => {
    if (!document.fullscreenElement) {
      document.documentElement.requestFullscreen().catch(() => {});
    } else {
      document.exitFullscreen().catch(() => {});
    }
  };

  carregar(true);
  timer = setInterval(() => carregar(true), 10000);
});
const COLUNAS = [
  { key: 'PENDENTE', label: 'Novo' },
  { key: 'CONFIRMADO', label: 'Confirmado' },
  { key: 'EM_PREPARO', label: 'Em preparo' },
  { key: 'PRONTO', label: 'Pronto' },
  { key: 'SAIU_ENTREGA', label: 'Saiu entrega' },
  { key: 'ENTREGUE', label: 'Entregue' }
];

const PROXIMO = {
  PENDENTE: 'CONFIRMADO',
  CONFIRMADO: 'EM_PREPARO',
  EM_PREPARO: 'PRONTO',
  PRONTO: 'SAIU_ENTREGA',
  SAIU_ENTREGA: 'ENTREGUE'
};

const LABEL_PROXIMO = {
  PENDENTE: 'Confirmar',
  CONFIRMADO: 'Iniciar preparo',
  EM_PREPARO: 'Marcar pronto',
  PRONTO: 'Saiu pra entrega',
  SAIU_ENTREGA: 'Marcar entregue'
};

let pedidosCache = [];
let audioCtx = null;
let arrastando = false;
let contagemAnteriorPendentes = null;

function tempoDesde(data) {
  const diff = Math.floor((Date.now() - new Date(data).getTime()) / 1000);
  if (diff < 60) return diff + 's';
  if (diff < 3600) return Math.floor(diff / 60) + 'min';
  return Math.floor(diff / 3600) + 'h ' + Math.floor((diff % 3600) / 60) + 'min';
}

function classeTempo(data, status) {
  if (status === 'ENTREGUE' || status === 'CANCELADO') return '';
  const min = (Date.now() - new Date(data).getTime()) / 60000;
  if (min > 15) return 'velho';
  if (min > 8) return 'medio';
  return '';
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

function renderSkeletonKanban() {
  const kanban = document.getElementById('kanban');
  if (!kanban) return;
  let html = '<div class="kanban-skeleton">';
  for (let c = 0; c < 6; c++) {
    html += '<div class="kanban-skeleton-col">' +
      '<div class="kanban-skeleton-header"></div>' +
      '<div class="kanban-skeleton-card"><div class="kanban-skeleton-line mid"></div><div class="kanban-skeleton-line short"></div></div>' +
      '<div class="kanban-skeleton-card"><div class="kanban-skeleton-line mid"></div><div class="kanban-skeleton-line short"></div></div>' +
      '</div>';
  }
  html += '</div>';
  kanban.innerHTML = html;
}

async function carregarPedidos(silencioso) {
  if (!silencioso) renderSkeletonKanban();
  try {
    const data = await adminFetch('/pedidos?por_pagina=500');
    const novos = data.pedidos;
    const pendentes = novos.filter(p => p.status === 'PENDENTE').length;
    if (!silencioso && contagemAnteriorPendentes !== null && pendentes > contagemAnteriorPendentes) {
      tocarSom();
      toast('Novo pedido chegou!', 'aviso');
    }
    contagemAnteriorPendentes = pendentes;
    pedidosCache = novos;
    renderKanban();
    renderMobile();
  } catch (err) {
    if (!silencioso) toast(err.message, 'erro');
  }
}

function renderKanban() {
  const kanban = document.getElementById('kanban');
  if (!kanban) return;
  kanban.innerHTML = COLUNAS.map(col => {
    const items = pedidosCache.filter(p => p.status === col.key);
    return '<div class="kanban-col" data-status="' + col.key + '">' +
      '<div class="kanban-col-header">' + col.label + '<span class="kanban-col-count">' + items.length + '</span></div>' +
      '<div class="kanban-col-body" data-status="' + col.key + '">' +
      (items.length === 0 ? '<p style="text-align:center;color:#999;font-size:.8rem;padding:1rem">Vazio</p>' :
        items.map(p => renderCard(p)).join('')) +
      '</div></div>';
  }).join('');

  kanban.querySelectorAll('.kanban-quick-btn').forEach(btn => {
    btn.addEventListener('click', (e) => {
      e.stopPropagation();
      quickAdvance(Number(btn.dataset.quickId), btn.dataset.quickStatus, btn);
    });
  });

  kanban.querySelectorAll('.kanban-card').forEach(card => {
    card.addEventListener('dragstart', (e) => {
      arrastando = true;
      card.classList.add('arrastando');
      e.dataTransfer.setData('text/plain', card.dataset.id);
      e.dataTransfer.effectAllowed = 'move';
    });
    card.addEventListener('dragend', () => {
      arrastando = false;
      card.classList.remove('arrastando');
    });
    card.addEventListener('click', () => abrirModal(Number(card.dataset.id)));
  });

  kanban.querySelectorAll('.kanban-col-body').forEach(col => {
    col.addEventListener('dragover', (e) => { e.preventDefault(); col.classList.add('drag-over'); });
    col.addEventListener('dragleave', () => col.classList.remove('drag-over'));
    col.addEventListener('drop', async (e) => {
      e.preventDefault();
      col.classList.remove('drag-over');
      const id = Number(e.dataTransfer.getData('text/plain'));
      const novoStatus = col.dataset.status;
      const pedido = pedidosCache.find(p => p.id === id);
      if (!pedido || pedido.status === novoStatus) return;
      try {
        await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: novoStatus } });
        toast('Pedido #' + id + ' movido');
        await carregarPedidos(true);
      } catch (err) { toast(err.message, 'erro'); }
    });
  });
}

function renderCard(p) {
  const cls = classeTempo(p.criado_em, p.status);
  const proximo = PROXIMO[p.status];
  const labelProx = LABEL_PROXIMO[p.status] || 'Avan\u00e7ar';
  const quickBtn = proximo
    ? '<button class="kanban-quick-btn" data-quick-id="' + p.id + '" data-quick-status="' + p.status + '" type="button">' + labelProx + ' \u2192</button>'
    : '';
  return '<div class="kanban-card tempo-' + cls + '" draggable="true" data-id="' + p.id + '">' +
    '<div class="kanban-card-top"><span class="kanban-card-id">#' + p.id + '</span><span class="kanban-card-tempo ' + cls + '">' + tempoDesde(p.criado_em) + '</span></div>' +
    '<div class="kanban-card-cliente">' + esc(p.cliente_nome || 'Cliente') + '</div>' +
    '<div class="kanban-card-valor">' + fmtPreco(p.total) + '</div>' +
    '<div class="kanban-card-itens">' + (p.tipo_entrega === 'retirada' ? 'Retirada' : 'Entrega') + ' - ' + p.forma_pagamento + '</div>' +
    quickBtn +
    '</div>';
}

async function quickAdvance(id, status, btn) {
  const proximo = PROXIMO[status];
  if (!proximo) return;
  setLoading(btn, true, '');
  try {
    const r = await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: proximo } });
    if (r && r.cupons_fidelidade && r.cupons_fidelidade.length > 0) {
      toast('Pedido #' + id + ' avan\u00e7ado! Cliente ganhou cupom de fidelidade.');
    } else {
      toast('Pedido #' + id + ' \u2192 ' + (LABEL_PROXIMO[status] || proximo));
    }
    await carregarPedidos(true);
  } catch (err) {
    toast(err.message, 'erro');
    setLoading(btn, false);
  }
}
window.quickAdvance = quickAdvance;

function renderMobile() {
  const container = document.getElementById('kanban-mobile');
  if (!container) return;
  const ativos = pedidosCache
    .filter(p => ['PENDENTE', 'CONFIRMADO', 'EM_PREPARO', 'PRONTO', 'SAIU_ENTREGA'].includes(p.status))
    .sort((a, b) => {
      const prio = { PENDENTE: 0, CONFIRMADO: 1, EM_PREPARO: 2, PRONTO: 3, SAIU_ENTREGA: 4 };
      const pa = prio[a.status] ?? 9;
      const pb = prio[b.status] ?? 9;
      if (pa !== pb) return pa - pb;
      return new Date(a.criado_em) - new Date(b.criado_em);
    });

  if (ativos.length === 0) {
    container.innerHTML = '<p class="kanban-mobile-vazio">Nenhum pedido ativo no momento.</p>';
    return;
  }

  container.innerHTML = ativos.map(p => {
    const cls = classeTempo(p.criado_em, p.status);
    const col = COLUNAS.find(c => c.key === p.status);
    const labelStatus = col ? col.label : p.status;
    const proximo = PROXIMO[p.status];
    const labelProximo = LABEL_PROXIMO[p.status] || 'Avancar';
    return '<div class="kanban-mobile-card tempo-' + cls + '" data-id="' + p.id + '">' +
      '<div class="kanban-mobile-header">' +
      '<span class="kanban-mobile-id">#' + p.id + '</span>' +
      '<span class="kanban-mobile-tempo">' + tempoDesde(p.criado_em) + '</span>' +
      '</div>' +
      '<span class="kanban-mobile-status">' + labelStatus + '</span>' +
      '<p class="kanban-mobile-info"><strong>' + (p.cliente_nome || 'Cliente') + '</strong> - ' + fmtPreco(p.total) + '</p>' +
      '<p class="kanban-mobile-info">' + (p.tipo_entrega === 'retirada' ? 'Retirada' : 'Entrega') + '</p>' +
      '<div class="kanban-mobile-acoes">' +
      (proximo ? '<button class="btn-admin btn-admin-primary" data-avancar="' + p.id + '" data-status="' + p.status + '">' + labelProximo + '</button>' : '') +
      '<button class="btn-admin btn-admin-sec" data-detalhes="' + p.id + '">Detalhes</button>' +
      '</div></div>';
  }).join('');

  container.querySelectorAll('[data-avancar]').forEach(btn => {
    btn.addEventListener('click', async () => {
      const id = Number(btn.dataset.avancar);
      const status = btn.dataset.status;
      const proximo = PROXIMO[status];
      if (!proximo) return;
      setLoading(btn, true, 'Salvando...');
      try {
        await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: proximo } });
        toast('Pedido #' + id + ' avancado');
        await carregarPedidos(true);
      } catch (err) {
        toast(err.message, 'erro');
        setLoading(btn, false);
      }
    });
  });

  container.querySelectorAll('[data-detalhes]').forEach(btn => {
    btn.addEventListener('click', () => abrirModal(Number(btn.dataset.detalhes)));
  });
}

async function abrirModal(id) {
  try {
    const data = await adminFetch('/pedidos/' + id);
    const p = data.pedido;
    document.getElementById('modal-titulo').textContent = 'Pedido #' + p.id;
    const itensHtml = p.itens.map(i => { const ad = (i.addons && i.addons.length > 0) ? '<div style="padding-left:1rem;font-size:.78rem;color:#8A6F68">+' + i.addons.map(a => a.addon_nome).join(', +') + '</div>' : ''; const obs = i.observacao ? '<div style="padding-left:1rem;font-size:.78rem;color:#8A6F68;font-style:italic">Obs: ' + i.observacao + '</div>' : ''; return '<div style="display:flex;justify-content:space-between;padding:.4rem 0;font-size:.9rem"><span>' + i.quantidade + 'x ' + i.produto_nome + '</span><strong>' + fmtPreco(i.subtotal) + '</strong></div>' + ad + obs; }).join('');
    const endereco = p.tipo_entrega === 'entrega' ?
      '<p style="margin:.5rem 0"><strong>Endereco:</strong><br>' + (p.endereco_rua || '') + ', ' + (p.endereco_numero || '') + (p.endereco_complemento ? ' - ' + p.endereco_complemento : '') + '<br>' + (p.endereco_bairro || '') + ' - ' + (p.endereco_cidade || '') + '<br>CEP: ' + (p.endereco_cep || '') + '</p>' :
      '<p style="margin:.5rem 0"><strong>Retirada na loja</strong></p>';

    document.getElementById('modal-conteudo').innerHTML =
      '<p style="margin-bottom:1rem;color:#666"><strong>' + (p.cliente ? p.cliente.nome : 'Cliente') + '</strong> - ' + fmtData(p.criado_em) + '</p>' +
      '<p><strong>Status:</strong> ' + p.status + '</p>' +
      '<p><strong>Pagamento:</strong> ' + p.forma_pagamento + '</p>' +
      endereco +
      (p.observacao ? '<p style="margin:.5rem 0"><strong>Obs:</strong> ' + esc(p.observacao) + '</p>' : '') +
      '<hr style="margin:1rem 0;border:none;border-top:1px solid #eee">' +
      itensHtml +
      '<hr style="margin:1rem 0;border:none;border-top:1px solid #eee">' +
      '<div style="display:flex;justify-content:space-between;font-size:1.1rem"><strong>Total</strong><strong style="color:#C9184A">' + fmtPreco(p.total) + '</strong></div>' +
      '<div style="display:flex;gap:.5rem;margin-top:1.5rem;flex-wrap:wrap">' +
      '<button class="btn-admin btn-admin-sec" onclick="avisarWhatsApp(' + p.id + ')">Avisar no WhatsApp</button>' +
      '<button class="btn-admin btn-admin-sec" onclick="window.open(\'/admin/imprimir.html?id=' + p.id + '\', \'_blank\')">Imprimir</button>' +
      (p.status !== 'ENTREGUE' && p.status !== 'CANCELADO' ? '<button class="btn-admin btn-admin-primary" id="modal-btn-avancar" onclick="avancarStatus(' + p.id + ',\'' + p.status + '\')">Avancar status</button>' : '') +
      (p.status !== 'ENTREGUE' && p.status !== 'CANCELADO' && p.status !== 'SAIU_ENTREGA' ? '<button class="btn-admin btn-admin-danger" id="modal-btn-cancelar" onclick="cancelarPedido(' + p.id + ')">Cancelar</button>' : '') +
      '</div>';
    document.getElementById('modal-pedido').classList.remove('hidden');
  } catch (err) { toast(err.message, 'erro'); }
}

async function avancarStatus(id, statusAtual) {
  const proximo = PROXIMO[statusAtual];
  if (!proximo) return;
  const btn = document.getElementById('modal-btn-avancar');
  setLoading(btn, true, 'Salvando...');
  try {
    await adminFetch('/pedidos/' + id + '/status', { method: 'PATCH', body: { status: proximo } });
    toast('Pedido #' + id + ' avancado');
    fecharModal();
    await carregarPedidos(true);
  } catch (err) {
    toast(err.message, 'erro');
    setLoading(btn, false);
  }
}

async function cancelarPedido(id) {
  if (!confirm('Cancelar pedido #' + id + '? O estoque sera devolvido.')) return;
  const btn = document.getElementById('modal-btn-cancelar');
  setLoading(btn, true, 'Cancelando...');
  try {
    await adminFetch('/pedidos/' + id + '/cancelar', { method: 'PATCH' });
    toast('Pedido cancelado');
    fecharModal();
    await carregarPedidos(true);
  } catch (err) {
    toast(err.message, 'erro');
    setLoading(btn, false);
  }
}

function fecharModal() { document.getElementById('modal-pedido').classList.add('hidden'); }
window.fecharModal = fecharModal;
window.avancarStatus = avancarStatus;
window.cancelarPedido = cancelarPedido;

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('pedidos');

  const btnSom = document.getElementById('btn-som');
  const somAtivo = localStorage.getItem('som_ativo') === '1';
  btnSom.textContent = 'Som: ' + (somAtivo ? 'ON' : 'OFF');
  if (somAtivo) {
    try { audioCtx = new (window.AudioContext || window.webkitAudioContext)(); } catch {}
  }
  btnSom.onclick = () => {
    if (localStorage.getItem('som_ativo') === '1') {
      localStorage.setItem('som_ativo', '0');
      btnSom.textContent = 'Som: OFF';
      audioCtx = null;
    } else {
      try {
        audioCtx = new (window.AudioContext || window.webkitAudioContext)();
        localStorage.setItem('som_ativo', '1');
        btnSom.textContent = 'Som: ON';
        tocarSom();
        toast('Som ativado!');
      } catch { toast('Nao foi possivel ativar o som', 'erro'); }
    }
  };

  carregarPedidos(true);
  setInterval(() => { if (!arrastando) carregarPedidos(true); }, 15000);
});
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
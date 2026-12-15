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
const STEPS = [
  { key: 'PENDENTE', label: 'Recebido', icon: '1' },
  { key: 'CONFIRMADO', label: 'Confirmado', icon: '2' },
  { key: 'EM_PREPARO', label: 'Em preparo', icon: '3' },
  { key: 'PRONTO', label: 'Pronto', icon: '4' },
  { key: 'SAIU_ENTREGA', label: 'Saiu p/ entrega', icon: '5' },
  { key: 'ENTREGUE', label: 'Entregue', icon: '6' }
];
let statusAnterior = null;
let intervalId = null;

async function carregarPedido() {
  const id = new URLSearchParams(location.search).get('id');
  if (!id) { location.href = '/'; return; }
  if (!getUsuario()) { location.href = '/?login=1'; return; }
  try {
    const data = await apiFetch('/pedidos/' + id);
    const p = data.pedido;
    renderEta(p);
    renderWhatsApp(p);

    if (statusAnterior !== null && statusAnterior !== p.status) {
      toast('Status atualizado: ' + p.status, 'sucesso');
      if (p.status === 'ENTREGUE') {
        if (intervalId) { clearInterval(intervalId); intervalId = null; }
        document.getElementById('live-badge').textContent = 'Finalizado';
        document.getElementById('live-badge').className = 'live-badge done';
      }
    }
    statusAnterior = p.status;

    document.getElementById('pedido-titulo').textContent = 'Pedido #' + p.id;
    const idx = STEPS.findIndex(s => s.key === p.status);
    const cancelado = p.status === 'CANCELADO';
    document.getElementById('pedido-status').innerHTML = STEPS.map((s, i) =>
      '<div class="step ' + (i <= idx ? 'concluido' : '') + ' ' + (i === idx ? 'atual' : '') + '"><div class="step-icon">' + s.icon + '</div><div class="step-label">' + s.label + '</div></div>'
    ).join('');

    const itens = p.itens.map(i =>
      '<div class="resumo-item"><span>' + i.quantidade + 'x ' + i.produto_nome + '</span><strong>R$ ' + i.subtotal.toFixed(2).replace('.', ',') + '</strong></div>'
    ).join('');
    const descontoHtml = p.desconto > 0 ? '<div class="resumo-linha" style="color:#2FA36B"><span>Desconto</span><span>-R$ ' + p.desconto.toFixed(2).replace('.', ',') + '</span></div>' : '';
    document.getElementById('pedido-resumo').innerHTML =
      '<h2>Resumo</h2>' + itens +
      '<hr><div class="resumo-linha"><span>Taxa de entrega</span><span>R$ ' + p.taxa_entrega.toFixed(2).replace('.', ',') + '</span></div>' +
      descontoHtml +
      '<div class="resumo-linha total"><span>Total</span><strong>R$ ' + p.total.toFixed(2).replace('.', ',') + '</strong></div>' +
      (cancelado ? '<p style="text-align:center;color:#D64545;font-weight:700;margin-top:1rem">Pedido cancelado</p>' : '');
  } catch (e) { toast(e.message, 'erro'); }
}

document.addEventListener('DOMContentLoaded', () => {
  carregarPedido();
  // Polling 15s; para quando entregue/cancelado
  intervalId = setInterval(() => {
    if (statusAnterior === 'ENTREGUE' || statusAnterior === 'CANCELADO') {
      clearInterval(intervalId); intervalId = null; return;
    }
    carregarPedido();
  }, 15000);
});
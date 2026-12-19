document.addEventListener('DOMContentLoaded', async () => {
  if (!getUsuario()) { location.href = '/?login=1'; return; }
  await verificarBannerEmail();
  configurarTabs();
  carregarPedidos();
  carregarEnderecos();
  carregarPerfil();
  carregarFidelidade();
  configurarCarrinho();
  configurarEndereco();
});

function configurarTabs() {
  document.querySelectorAll('.tab').forEach(t => {
    t.addEventListener('click', () => {
      document.querySelectorAll('.tab').forEach(x => x.classList.remove('active'));
      document.querySelectorAll('.tab-content').forEach(x => x.classList.remove('active'));
      t.classList.add('active');
      document.getElementById('tab-' + t.dataset.tab).classList.add('active');
    });
  });
}

function configurarCarrinho() {
  const drawer = document.getElementById('carrinho-drawer');
  const overlay = document.getElementById('carrinho-overlay');
  const abrir = () => { drawer.classList.remove('hidden'); overlay.classList.remove('hidden'); carrinho.atualizarUI(); };
  const fechar = () => { drawer.classList.add('hidden'); overlay.classList.add('hidden'); };
  document.getElementById('btn-carrinho').onclick = abrir;
  document.getElementById('fechar-carrinho').onclick = fechar;
  overlay.onclick = fechar;
  carrinho.atualizarUI();
}

const STATUS_LABEL = {
  PENDENTE: 'Recebido', CONFIRMADO: 'Confirmado', EM_PREPARO: 'Em preparo',
  PRONTO: 'Pronto', SAIU_ENTREGA: 'Saiu p/ entrega', ENTREGUE: 'Entregue', CANCELADO: 'Cancelado'
};

async function carregarPedidos() {
  try {
    const lista = document.getElementById('lista-pedidos');
    if (lista && typeof renderSkeletonRows === 'function') lista.innerHTML = renderSkeletonRows(3);
    const data = await apiFetch('/pedidos/meus');
    if (data.pedidos.length === 0) {
      lista.innerHTML = '<p class="pedido-vazio">Você ainda não fez pedidos. <a href="/" style="color:var(--primaria);font-weight:600">Ver cardápio</a></p>';
      return;
    }
    lista.innerHTML = data.pedidos.map(p =>
      '<div class="pedido-card">' +
      '<div class="pedido-card-header">' +
      '<span class="pedido-card-id">Pedido #' + p.id + '</span>' +
      '<span class="pedido-status status-' + p.status + '">' + (STATUS_LABEL[p.status] || p.status) + '</span>' +
      '</div>' +
      '<p class="pedido-card-data">' + new Date(p.criado_em).toLocaleString('pt-BR') + '</p>' +
      '<div class="pedido-footer">' +
      '<strong class="pedido-total">R$ ' + p.total.toFixed(2).replace('.', ',') + '</strong>' +
      '<div class="pedido-acoes">' +
      '<a href="/pedido.html?id=' + p.id + '" class="btn-mini">Acompanhar</a>' +
      (p.status !== 'CANCELADO' ? '<button class="btn-mini" onclick="pedirNovamente(' + p.id + ')">Pedir novamente</button>' : '') +
      '</div></div></div>'
    ).join('');
  } catch (e) { document.getElementById('lista-pedidos').innerHTML = '<p class="pedido-vazio">Erro: ' + e.message + '</p>'; }
}

async function pedirNovamente(id) {
  try {
    const data = await apiFetch('/pedidos/' + id);
    const pedido = data.pedido;
    carrinho.limpar();
    for (const it of pedido.itens) {
      if (!it.produto_id) continue;
      try {
        const prod = await apiFetch('/produtos/' + it.produto_id);
        if (prod.produto.estoque >= it.quantidade) {
          const addonsToApply = [];
          if (it.addons && it.addons.length > 0 && prod.produto.addons) {
            for (const snap of it.addons) {
              const match = prod.produto.addons.find(a => a.nome === snap.addon_nome);
              if (match) addonsToApply.push(match);
            }
          }
          carrinho.adicionar(prod.produto, it.quantidade, addonsToApply);
        } else toast('Estoque insuficiente para ' + it.produto_nome, 'erro');
      } catch { toast('Produto ' + it.produto_nome + ' indisponível', 'erro'); }
    }
    toast('Carrinho recriado! Revise e finalize.');
    setTimeout(() => { location.href = '/checkout.html'; }, 800);
  } catch (e) { toast(e.message, 'erro'); }
}
window.pedirNovamente = pedirNovamente;

async function carregarFidelidade() {
  try {
    const data = await apiFetch('/fidelidade');
    const progresso = data.proximo_marco > 0 ? (data.total_gasto - data.marcos_conquistados) / data.regra.marco * 100 : 0;
    document.getElementById('fid-bar').style.width = Math.min(100, Math.max(0, progresso)) + '%';
    if (data.quanto_falta > 0) {
      document.getElementById('fid-texto').textContent =
        'R$ ' + data.total_gasto.toFixed(2).replace('.', ',') + ' gastos · faltam R$ ' +
        data.quanto_falta.toFixed(2).replace('.', ',') + ' para o próximo cupom de R$ ' + data.regra.valor_cupom.toFixed(2).replace('.', ',');
    } else {
      document.getElementById('fid-texto').textContent = 'Você já conquistou todos os cupons disponíveis!';
    }

    const cont = document.getElementById('fid-cupons');
    if (!data.cupons || data.cupons.length === 0) {
      cont.innerHTML = '<p class="pedido-vazio">Nenhum cupom conquistado ainda. Continue pedindo!</p>';
      return;
    }
    cont.innerHTML = data.cupons.map(c =>
      '<div class="fid-cupom-card">' +
      '<div><strong>' + esc(c.cupom_codigo) + '</strong>' +
      '<small>Cupom de R$ ' + c.valor.toFixed(2).replace('.', ',') + ' (mínimo R$ ' + c.minimo_compra.toFixed(2).replace('.', ',') + ') · conquistado em ' + new Date(c.criado_em).toLocaleDateString('pt-BR') + '</small></div>' +
      '<span class="badge-status ' + (c.ativo ? 'badge-ativo' : 'badge-inativo') + '" style="padding:.3rem .7rem;border-radius:999px;font-size:.75rem;font-weight:600;background:' + (c.ativo ? '#D9F2E4;color:#2FA36B' : '#F5E5E5;color:#D64545') + '">' + (c.ativo ? 'Ativo' : 'Inativo') + '</span>' +
      '</div>'
    ).join('');
  } catch (e) { document.getElementById('fid-texto').textContent = 'Erro: ' + e.message; }
}

async function carregarEnderecos() {
  try {
    const data = await apiFetch('/enderecos');
    const lista = document.getElementById('lista-enderecos');
    if (data.enderecos.length === 0) { lista.innerHTML = '<p class="pedido-vazio">Nenhum endereço salvo.</p>'; return; }
    lista.innerHTML = data.enderecos.map(e =>
      '<div class="endereco-card">' +
      '<div class="info"><strong>' + esc(e.rua) + ', ' + esc(e.numero) + (e.padrao ? '<span class="badge-padrao">Padrão</span>' : '') + '</strong>' +
      '<p>' + (e.complemento || '') + (e.complemento ? ' - ' : '') + e.bairro + ', ' + e.cidade + ' - CEP ' + e.cep + '</p></div>' +
      '<div class="acoes">' +
      (e.padrao ? '' : '<button class="btn-mini" onclick="definirPadrao(' + e.id + ')">Tornar padrão</button>') +
      '<button class="btn-mini" onclick="editarEndereco(' + e.id + ')">Editar</button>' +
      '<button class="btn-mini btn-mini-danger" onclick="deletarEndereco(' + e.id + ')">Excluir</button>' +
      '</div></div>'
    ).join('');
  } catch (e) { toast(e.message, 'erro'); }
}

let enderecosCache = [];

function configurarEndereco() {
  document.getElementById('btn-novo-endereco').onclick = () => abrirEndereco();
  document.getElementById('form-endereco').addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('end-id').value;
    const body = {
      rua: document.getElementById('end-rua').value.trim(),
      numero: document.getElementById('end-numero').value.trim(),
      complemento: document.getElementById('end-complemento').value.trim(),
      bairro: document.getElementById('end-bairro').value.trim(),
      cidade: document.getElementById('end-cidade').value.trim(),
      cep: document.getElementById('end-cep').value.trim(),
      padrao: document.getElementById('end-padrao').checked
    };
    try {
      if (id) await apiFetch('/enderecos/' + id, { method: 'PUT', body });
      else await apiFetch('/enderecos', { method: 'POST', body });
      toast('Endereço salvo');
      fecharEndereco();
      await carregarEnderecos();
    } catch (err) { toast(err.message, 'erro'); }
  });
}

async function abrirEndereco(id) {
  try {
    const data = await apiFetch('/enderecos');
    enderecosCache = data.enderecos;
  } catch {}
  const e = id ? enderecosCache.find(x => x.id === id) : null;
  document.getElementById('end-titulo').textContent = e ? 'Editar endereço' : 'Novo endereço';
  document.getElementById('end-id').value = e?.id || '';
  document.getElementById('end-rua').value = e?.rua || '';
  document.getElementById('end-numero').value = e?.numero || '';
  document.getElementById('end-complemento').value = e?.complemento || '';
  document.getElementById('end-bairro').value = e?.bairro || '';
  document.getElementById('end-cidade').value = e?.cidade || '';
  document.getElementById('end-cep').value = e?.cep || '';
  document.getElementById('end-padrao').checked = !!e?.padrao;
  document.getElementById('modal-endereco').classList.remove('hidden');
}

function fecharEndereco() { document.getElementById('modal-endereco').classList.add('hidden'); }
window.fecharEndereco = fecharEndereco;
async function editarEndereco(id) { await abrirEndereco(id); }
window.editarEndereco = editarEndereco;
async function definirPadrao(id) { try { await apiFetch('/enderecos/' + id + '/padrao', { method: 'PATCH' }); toast('Endereço padrão atualizado'); await carregarEnderecos(); } catch (e) { toast(e.message, 'erro'); } }
window.definirPadrao = definirPadrao;
async function deletarEndereco(id) { if (!confirm('Excluir este endereço?')) return; try { await apiFetch('/enderecos/' + id, { method: 'DELETE' }); toast('Excluído'); await carregarEnderecos(); } catch (e) { toast(e.message, 'erro'); } }
window.deletarEndereco = deletarEndereco;

function carregarPerfil() {
  const u = getUsuario();
  if (!u) return;
  document.getElementById('perfil-info').innerHTML =
    '<label>Nome <span>' + u.nome + '</span></label>' +
    '<label>Email <span>' + u.email + '</span></label>' +
    '<label>Telefone <span>' + (u.telefone || 'não informado') + '</span></label>' +
    '<label>Tipo de conta <span>' + (u.role === 'admin' ? 'Administrador' : 'Cliente') + '</span></label>' +
    '<button class="btn btn-secundario" onclick="if(confirm(\'Sair da conta?\')){logout();location.href=\'/\'}">Sair da conta</button>';
}
async function verificarBannerEmail() {
  try {
    const data = await apiFetch('/auth/me');
    if (data.user.email_verificado) return;
    const banner = document.getElementById('verify-banner');
    if (!banner) return;
    banner.classList.remove('hidden');
    document.getElementById('btn-reenviar').addEventListener('click', async (e) => {
      const btn = e.target;
      btn.disabled = true; btn.textContent = 'Enviando...';
      try {
        const r = await apiFetch('/auth/reenviar-verificacao', { method: 'POST' });
        if (r.debug_token) {
          toast('Email reenviado (dev: link no console do servidor)');
        } else {
          toast('Email reenviado! Verifique sua caixa.');
        }
        btn.textContent = 'Enviado';
      } catch (err) {
        toast(err.message, 'erro');
        btn.disabled = false; btn.textContent = 'Reenviar email';
      }
    });
  } catch {}
}
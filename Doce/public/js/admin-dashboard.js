let chartVendas = null;
let chartTop = null;
let chartCats = null;

async function carregarDashboard(periodo) {
  try {
    const dias = periodo === 'hoje' ? 1 : (periodo === '7d' ? 7 : 30);
    const [kpis, vendas, top, cats] = await Promise.all([
      adminFetch('/admin/stats/kpis?periodo=' + periodo),
      adminFetch('/admin/stats/vendas-por-dia?dias=' + dias),
      adminFetch('/admin/stats/top-produtos?limit=5'),
      adminFetch('/admin/stats/por-categoria')
    ]);

    document.getElementById('kpi-pedidos').textContent = kpis.pedidos_hoje;
    document.getElementById('kpi-faturamento').textContent = fmtPreco(kpis.faturamento_hoje);
    document.getElementById('kpi-ticket').textContent = fmtPreco(kpis.ticket_medio);
    document.getElementById('kpi-andamento').textContent = kpis.em_andamento;

    const labelsDias = vendas.dias.length ? vendas.dias.map(d => {
      const p = d.dia.split('-');
      return p[2] + '/' + p[1];
    }) : ['Sem dados'];
    const dataVendas = vendas.dias.length ? vendas.dias.map(d => d.faturamento) : [0];

    if (chartVendas) {
      chartVendas.data.labels = labelsDias;
      chartVendas.data.datasets[0].data = dataVendas;
      chartVendas.update();
    } else {
      chartVendas = new Chart(document.getElementById('chart-vendas'), {
        type: 'line',
        data: {
          labels: labelsDias,
          datasets: [{
            label: 'Faturamento (R$)',
            data: dataVendas,
            borderColor: '#C9184A',
            backgroundColor: 'rgba(201,24,74,0.12)',
            fill: true, tension: 0.3, borderWidth: 3,
            pointBackgroundColor: '#C9184A', pointRadius: 5
          }]
        },
        options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } } }
      });
    }

    const labelsTop = top.produtos.length ? top.produtos.map(p => p.nome.length > 20 ? p.nome.slice(0,20) + '...' : p.nome) : ['Sem dados'];
    const dataTop = top.produtos.length ? top.produtos.map(p => p.quantidade) : [0];

    if (chartTop) {
      chartTop.data.labels = labelsTop;
      chartTop.data.datasets[0].data = dataTop;
      chartTop.update();
    } else {
      chartTop = new Chart(document.getElementById('chart-top'), {
        type: 'bar',
        data: {
          labels: labelsTop,
          datasets: [{ label: 'Quantidade vendida', data: dataTop, backgroundColor: '#E8892F', borderRadius: 8 }]
        },
        options: { responsive: true, maintainAspectRatio: false, plugins: { legend: { display: false } } }
      });
    }

    const labelsCats = cats.categorias.length ? cats.categorias.map(c => c.categoria) : ['Sem dados'];
    const dataCats = cats.categorias.length ? cats.categorias.map(c => c.total) : [1];

    if (chartCats) {
      chartCats.data.labels = labelsCats;
      chartCats.data.datasets[0].data = dataCats;
      chartCats.update();
    } else {
      chartCats = new Chart(document.getElementById('chart-categorias'), {
        type: 'doughnut',
        data: {
          labels: labelsCats,
          datasets: [{
            data: dataCats,
            backgroundColor: ['#C9184A', '#E8892F', '#FFC43D', '#8B0F33', '#2FA36B', '#6E6E73']
          }]
        },
        options: { responsive: true, maintainAspectRatio: false }
      });
    }
  } catch (err) { toast(err.message, 'erro'); }
}

document.addEventListener('DOMContentLoaded', () => {
  if (!guardAdmin()) return;
  renderSidebar('dashboard');

  const sel = document.getElementById('periodo');
  let periodo = localStorage.getItem('dash_periodo') || 'hoje';
  if (sel) {
    sel.value = periodo;
    sel.addEventListener('change', () => {
      periodo = sel.value;
      localStorage.setItem('dash_periodo', periodo);
      carregarDashboard(periodo);
    });
  }
  carregarDashboard(periodo);
});
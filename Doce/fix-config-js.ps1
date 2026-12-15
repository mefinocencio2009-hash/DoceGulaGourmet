# fix-config-js.ps1 - Reescreve admin-configuracoes.js limpo
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$js = @'
document.addEventListener('DOMContentLoaded', async () => {
  if (!guardAdmin()) return;
  renderSidebar('config');

  const campos = ['nome_loja', 'endereco_loja', 'whatsapp_loja', 'tempo_entrega_min', 'tempo_retirada_min', 'pedido_minimo', 'taxa_entrega_fixa', 'promo_titulo', 'promo_subtitulo', 'promo_cor', 'sobre_titulo', 'sobre_texto'];
  const checkboxes = ['promo_ativo', 'sobre_ativo'];

  try {
    const data = await adminFetch('/config');
    for (const k of campos) {
      const el = document.getElementById(k);
      if (el && data[k] !== undefined && data[k] !== null) el.value = data[k];
    }
    for (const k of checkboxes) {
      const el = document.getElementById(k);
      if (el) el.checked = String(data[k]) === '1';
    }
  } catch (err) {
    toast(err.message, 'erro');
  }

  const form = document.getElementById('form-config');
  if (!form) return;

  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    const body = {};
    for (const k of campos) {
      const el = document.getElementById(k);
      if (el) body[k] = el.value;
    }
    for (const k of checkboxes) {
      const el = document.getElementById(k);
      if (el) body[k] = el.checked ? '1' : '0';
    }
    const btn = form.querySelector('button[type="submit"]');
    setLoading(btn, true, 'Salvando...');
    try {
      await adminFetch('/config', { method: 'PUT', body });
      toast('Configura\u00e7\u00f5es salvas');
    } catch (err) {
      toast(err.message, 'erro');
    }
    setLoading(btn, false);
  });
});
'@

$path = Join-Path (Get-Location) "public\js\admin-configuracoes.js"
[System.IO.File]::WriteAllText($path, $js, $utf8)
Write-Host "OK  public/js/admin-configuracoes.js reescrito (limpo)" -ForegroundColor Green
Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Fix aplicado!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) Abra F12 (Console) no navegador" -ForegroundColor Yellow
Write-Host "  3) Va em /admin/configuracoes.html com Ctrl+Shift+R" -ForegroundColor Yellow
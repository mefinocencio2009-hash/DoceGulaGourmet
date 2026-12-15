// Registra SW + botao de instalar
if ('serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('/sw.js').catch(() => {});
  });
}

// Banner "Instalar app" (so aparece se o navegador permitir)
let promptInstalar = null;
window.addEventListener('beforeinstallprompt', (e) => {
  e.preventDefault();
  promptInstalar = e;
  const banner = document.getElementById('pwa-banner');
  if (banner) banner.classList.remove('hidden');
});

function instalarPWA() {
  if (!promptInstalar) return;
  promptInstalar.prompt();
  promptInstalar.userChoice.then(() => {
    promptInstalar = null;
    const banner = document.getElementById('pwa-banner');
    if (banner) banner.classList.add('hidden');
  });
}
window.instalarPWA = instalarPWA;
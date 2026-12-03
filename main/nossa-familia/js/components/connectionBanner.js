// =====================================================================
// components/connectionBanner.js — aviso de falta de internet
//
// Mostra uma faixa fixa enquanto o navegador estiver offline e avisa
// (toast) quando a conexão voltar. Atende ao requisito de tratar falhas
// de conexão com feedback ao usuário.
// =====================================================================
import { h } from '../utils/dom.js';
import { icon } from './icons.js';
import { toast } from './toast.js';

export function initConnectionBanner() {
  const banner = h('div', { class: 'connection-banner', role: 'status', hidden: true },
    icon('wifi-off', { size: 18 }),
    h('span', null, 'Sem conexão. Algumas ações só funcionam com internet.'));

  document.body.prepend(banner);

  const update = () => { banner.hidden = navigator.onLine; };

  window.addEventListener('offline', update);
  window.addEventListener('online', () => {
    update();
    toast.success('Conexão restabelecida.');
  });

  update();
}

// =====================================================================
// components/toast.js — notificações temporárias
//
//   toast.success('Publicado!')
//   toast.error('Não foi possível salvar.')
//   toast.info('Link copiado', { action: { label: 'Desfazer', onClick: fn } })
//
// - No máximo 3 visíveis ao mesmo tempo; a mais antiga sai.
// - Mensagens idênticas não se acumulam (o tempo reinicia).
// - O relógio pausa com o mouse/foco em cima (dá tempo de ler/clicar).
// - Erros usam role="alert" (anunciados na hora); os demais, role="status".
// =====================================================================
import { h } from '../utils/dom.js';
import { icon } from './icons.js';

const MAX_VISIBLE = 3;
const DURATIONS = { success: 4000, info: 4500, error: 7000 };
const ICONS = { success: 'check-circle', info: 'info', error: 'alert' };
const LEAVE_MS = 220;

function getRegion() {
  let region = document.getElementById('toast-region');
  if (!region) {
    region = h('div', { class: 'toast-region', id: 'toast-region', popover: 'manual' });
    document.body.append(region);
  }
  return region;
}

/**
 * Mantém a região de toasts na camada superior do navegador (Popover API).
 * Um <dialog> modal também usa essa camada e, sem isto, esconderia os toasts
 * (ex.: erro de validação exibido de dentro de um formulário em modal).
 * Se um modal estiver aberto, reabrimos a região para ela ficar por cima.
 */
function ensureOnTop(region) {
  if (typeof region.showPopover !== 'function') return; // navegador antigo: usa só z-index
  const isOpen = region.matches(':popover-open');
  const modalOpen = document.querySelector('dialog[open]') !== null;
  if (isOpen && !modalOpen) return;
  if (isOpen) region.hidePopover();
  region.showPopover();
}

/**
 * @param {string} message
 * @param {{type?: 'success'|'info'|'error', duration?: number,
 *          action?: {label: string, onClick: () => void}}} [options]
 */
export function showToast(message, { type = 'info', duration, action } = {}) {
  const region = getRegion();
  const total = duration ?? DURATIONS[type];

  // Evita empilhar a mesma mensagem: reinicia a existente
  const duplicate = [...region.children].find(
    (node) => node.dataset.message === message && node.dataset.type === type
              && !node.classList.contains('is-leaving'));
  if (duplicate) {
    duplicate.restart();
    return duplicate.api;
  }

  // Limita a quantidade visível
  const visible = [...region.children].filter((n) => !n.classList.contains('is-leaving'));
  while (visible.length >= MAX_VISIBLE) visible.shift().api.dismiss();

  let remaining = total;
  let startedAt = 0;
  let timer = 0;
  let paused = false;
  let leaving = false;

  const element = h('div', {
    class: `toast toast--${type}`,
    role: type === 'error' ? 'alert' : 'status',
    dataset: { message, type },
  },
    h('span', { class: 'toast__icon' }, icon(ICONS[type], { size: 20 })),
    h('p', { class: 'toast__message' }, message));

  const dismiss = () => {
    if (leaving) return;
    leaving = true;
    clearTimeout(timer);
    element.classList.add('is-leaving');
    setTimeout(() => element.remove(), LEAVE_MS);
  };

  if (action) {
    element.append(h('button', {
      class: 'btn btn--ghost btn--sm toast__action',
      type: 'button',
      onclick: () => { action.onClick(); dismiss(); },
    }, action.label));
  }

  element.append(h('button', {
    class: 'btn btn--ghost btn--icon btn--sm',
    type: 'button',
    'aria-label': 'Fechar notificação',
    onclick: dismiss,
  }, icon('x', { size: 18 })));

  const start = () => { startedAt = Date.now(); timer = setTimeout(dismiss, remaining); };
  const pause = () => {
    if (paused || leaving) return;
    paused = true;
    clearTimeout(timer);
    remaining -= Date.now() - startedAt;
  };
  const resume = () => {
    if (!paused || leaving) return;
    paused = false;
    if (remaining > 0) start(); else dismiss();
  };

  element.addEventListener('mouseenter', pause);
  element.addEventListener('mouseleave', resume);
  element.addEventListener('focusin', pause);
  element.addEventListener('focusout', resume);

  element.restart = () => {
    clearTimeout(timer);
    remaining = total;
    paused = false;
    start();
  };
  element.api = { dismiss };

  region.append(element);
  ensureOnTop(region);
  start();
  return element.api;
}

export const toast = {
  success: (message, options) => showToast(message, { ...options, type: 'success' }),
  error:   (message, options) => showToast(message, { ...options, type: 'error' }),
  info:    (message, options) => showToast(message, { ...options, type: 'info' }),
};

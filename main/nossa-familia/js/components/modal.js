// =====================================================================
// components/modal.js — janelas modais (diálogos e "bottom sheets")
//
// Usa o elemento nativo <dialog>, que já entrega de graça:
//   - foco preso dentro da janela e fundo inerte
//   - tecla Esc para fechar
//   - devolução do foco ao elemento que abriu a janela
//
//   const modal = openModal({ title, body, actions, size, dismissible });
//   const resultado = await modal.closed;      // valor da ação clicada
//
//   if (await confirmDialog({ title: 'Excluir?', danger: true })) { ... }
// =====================================================================
import { h } from '../utils/dom.js';
import { icon } from './icons.js';
import { setBusy } from './loading.js';
import { handleError } from '../core/errors.js';

const CLOSE_ANIMATION_MS = 160;
const openModals = new Set();
let idCounter = 0;

function prefersReducedMotion() {
  return window.matchMedia('(prefers-reduced-motion: reduce)').matches;
}

function syncScrollLock() {
  document.documentElement.classList.toggle('has-modal', openModals.size > 0);
}

function getRoot() {
  let root = document.getElementById('modal-root');
  if (!root) {
    root = h('div', { id: 'modal-root' });
    document.body.append(root);
  }
  return root;
}

/**
 * @param {object} options
 * @param {string} options.title
 * @param {Node|string|Array} [options.body]
 * @param {{label: string, variant?: 'primary'|'secondary'|'danger'|'ghost',
 *          value?: any, autofocus?: boolean, closeOnClick?: boolean,
 *          onClick?: () => (void|false|Promise<void|false>)}[]} [options.actions]
 *        onClick pode ser assíncrono; se devolver false, a janela continua aberta.
 * @param {'sm'|'md'|'lg'} [options.size]
 * @param {boolean} [options.dismissible]  false = não fecha com Esc/fundo/X
 * @param {boolean} [options.alert]        true = confirmação curta (centralizada no celular)
 * @returns {{element: HTMLDialogElement, close: (value?: any) => void, closed: Promise<any>}}
 */
export function openModal({
  title,
  body = null,
  actions = [],
  size = 'md',
  dismissible = true,
  alert = false,
} = {}) {
  const titleId = `modal-title-${++idCounter}`;
  let result;
  let closing = false;
  let resolveClosed;
  const closed = new Promise((resolve) => { resolveClosed = resolve; });

  const dialog = h('dialog', {
    class: `modal modal--${size}${alert ? ' modal--alert' : ''}`,
    'aria-labelledby': titleId,
  });

  function close(value) {
    if (closing) return;
    closing = true;
    result = value;
    if (prefersReducedMotion()) {
      dialog.close();
    } else {
      dialog.classList.add('is-closing');
      setTimeout(() => dialog.close(), CLOSE_ANIMATION_MS);
    }
  }

  const buttons = actions.map((action) => {
    const button = h('button', {
      type: 'button',
      class: `btn btn--${action.variant ?? 'secondary'}`,
      autofocus: action.autofocus ?? false,
    }, action.label);

    button.addEventListener('click', async () => {
      if (action.onClick) {
        setBusy(button, true);
        try {
          if ((await action.onClick()) === false) return; // mantém aberta
        } catch (error) {
          handleError(error);
          return;
        } finally {
          setBusy(button, false);
        }
      }
      if (action.closeOnClick !== false) close(action.value);
    });
    return button;
  });

  dialog.append(h('div', { class: 'modal__panel' },
    h('header', { class: 'modal__header' },
      h('h2', { class: 'modal__title', id: titleId }, title),
      dismissible
        ? h('button', {
            type: 'button',
            class: 'btn btn--ghost btn--icon btn--sm',
            'aria-label': 'Fechar',
            onclick: () => close(undefined),
          }, icon('x', { size: 20 }))
        : null),
    h('div', { class: 'modal__body' }, body),
    buttons.length ? h('footer', { class: 'modal__footer' }, buttons) : null));

  // Esc: o navegador dispara "cancel"; bloqueamos se a janela não é dispensável
  dialog.addEventListener('cancel', (event) => {
    if (!dismissible) event.preventDefault();
  });

  // Clique no fundo escurecido (o alvo é o próprio <dialog>, fora do painel)
  dialog.addEventListener('click', (event) => {
    if (event.target === dialog && dismissible) close(undefined);
  });

  dialog.addEventListener('close', () => {
    openModals.delete(api);
    syncScrollLock();
    dialog.remove();
    resolveClosed(result);
  });

  const api = { element: dialog, close, closed };

  getRoot().append(dialog);
  dialog.showModal();
  openModals.add(api);
  syncScrollLock();

  return api;
}

/**
 * Pergunta "tem certeza?". Resolve true se confirmou, false caso contrário.
 * O foco inicial fica em "Cancelar" (o caminho seguro).
 */
export async function confirmDialog({
  title,
  message,
  confirmLabel = 'Confirmar',
  cancelLabel = 'Cancelar',
  danger = false,
} = {}) {
  const modal = openModal({
    title,
    size: 'sm',
    alert: true,
    body: h('p', { class: 'modal__text' }, message),
    actions: [
      { label: cancelLabel, variant: 'secondary', value: false, autofocus: true },
      { label: confirmLabel, variant: danger ? 'danger' : 'primary', value: true },
    ],
  });
  return (await modal.closed) === true;
}

/** Fecha todos os modais abertos (usado ao trocar de página). */
export function closeAllModals() {
  for (const modal of [...openModals]) modal.close(undefined);
}

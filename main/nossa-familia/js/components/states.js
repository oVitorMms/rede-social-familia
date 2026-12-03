// =====================================================================
// components/states.js — estados vazio e de erro
//
//   emptyState({ icon, title, text, badge, action })
//   errorState({ title, text, onRetry })
// Nunca deixe uma lista sem resposta: se não há itens, use emptyState.
// =====================================================================
import { h } from '../utils/dom.js';
import { icon } from './icons.js';

function actionButton(action) {
  if (!action) return null;
  const variant = action.variant ?? 'primary';
  const className = `btn btn--${variant}`;
  return h('div', { class: 'state__action' },
    action.href
      ? h('a', { class: className, href: action.href }, action.label)
      : h('button', { class: className, type: 'button', onclick: action.onClick }, action.label));
}

export function emptyState({ icon: iconName = 'info', title, text, badge, action } = {}) {
  return h('section', { class: 'state' },
    h('div', { class: 'state__icon' }, icon(iconName, { size: 28 })),
    h('h2', { class: 'state__title' }, title),
    text ? h('p', { class: 'state__text' }, text) : null,
    badge ? h('span', { class: 'chip chip--primary' }, badge) : null,
    actionButton(action));
}

export function errorState({
  title = 'Não foi possível carregar',
  text = 'Verifique sua conexão e tente de novo.',
  onRetry,
} = {}) {
  return h('section', { class: 'state state--error', role: 'alert' },
    h('div', { class: 'state__icon' }, icon('alert', { size: 28 })),
    h('h2', { class: 'state__title' }, title),
    h('p', { class: 'state__text' }, text),
    onRetry ? actionButton({ label: 'Tentar novamente', onClick: onRetry, variant: 'secondary' }) : null);
}

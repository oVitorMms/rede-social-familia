// =====================================================================
// components/pageHeader.js — título da página e sub-navegação
// =====================================================================
import { h } from '../utils/dom.js';

/** Cabeçalho padrão. O <h1> recebe foco ao trocar de página (acessibilidade). */
export function pageHeader({ title, subtitle, actions } = {}) {
  return h('header', { class: 'page-header' },
    h('div', null,
      h('h1', { tabindex: '-1' }, title),
      subtitle ? h('p', { class: 'page-header__subtitle' }, subtitle) : null),
    actions ? h('div', { class: 'page-header__actions' }, actions) : null);
}

/**
 * Sub-navegação em "pílulas" (ex.: abas da área Família).
 * São links de verdade (#/rota): funcionam com o botão Voltar e o teclado.
 * @param {{path: string, label: string}[]} items
 * @param {string} currentPath
 * @param {string} label  descrição para leitores de tela
 */
export function subnav(items, currentPath, label) {
  return h('nav', { class: 'subnav', 'aria-label': label },
    h('ul', { role: 'list' },
      items.map((item) =>
        h('li', null,
          h('a', {
            class: 'subnav__link',
            href: `#${item.path}`,
            'aria-current': item.path === currentPath ? 'page' : null,
          }, item.label)))));
}

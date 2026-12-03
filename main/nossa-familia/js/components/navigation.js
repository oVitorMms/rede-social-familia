// =====================================================================
// components/navigation.js — barra lateral (desktop), barra superior e
// barra inferior (celular)
//
// Os três são gerados a partir da MESMA lista (NAV_ITEMS em core/routes.js),
// então nunca ficam fora de sincronia. O CSS decide qual aparece
// (css/layout.css: breakpoint em 900px).
// =====================================================================
import { h } from '../utils/dom.js';
import { icon } from './icons.js';
import { logoMark } from './logo.js';

function brandLink(brand, size) {
  return h('a', {
    class: 'brand',
    href: '#/inicio',
    'aria-label': `${brand.name} — ir para o início`,
  }, logoMark({ size }), h('span', { class: 'brand__name' }, brand.name));
}

/**
 * @param {{sidebar: HTMLElement, topbar: HTMLElement, bottomNav: HTMLElement,
 *          brand: {name: string}, items: {key: string, label: string, icon: string, path: string}[]}} options
 */
export function renderNavigation({ sidebar, topbar, bottomNav, brand, items }) {
  sidebar.replaceChildren(
    brandLink(brand, 36),
    h('nav', { class: 'sidebar__nav', 'aria-label': 'Navegação principal' },
      h('ul', { role: 'list' },
        items.map((item) =>
          h('li', null,
            h('a', { class: 'sidebar__link', href: `#${item.path}`, dataset: { navKey: item.key } },
              icon(item.icon, { size: 22 }),
              h('span', null, item.label)))))),
    // Espaço reservado para ações futuras (ex.: Modo Dia de Festa, Etapa 6)
    h('div', { class: 'sidebar__footer', dataset: { slot: 'sidebar-footer' } }));

  topbar.replaceChildren(
    brandLink(brand, 32),
    h('div', { class: 'topbar__actions', dataset: { slot: 'topbar-actions' } }));

  bottomNav.replaceChildren(
    ...items.map((item) =>
      h('a', { class: 'bottom-nav__link', href: `#${item.path}`, dataset: { navKey: item.key } },
        icon(item.icon, { size: 24 }),
        h('span', null, item.label))));
}

/** Marca o item ativo nas três barras (aria-current também serve a leitores de tela). */
export function setActiveNav(key) {
  for (const link of document.querySelectorAll('[data-nav-key]')) {
    if (link.dataset.navKey === key) link.setAttribute('aria-current', 'page');
    else link.removeAttribute('aria-current');
  }
}

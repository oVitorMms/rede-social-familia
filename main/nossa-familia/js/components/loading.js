// =====================================================================
// components/loading.js — estados de carregamento
//
//   skeletonCard(), skeletonList(n), skeletonPage()  → "esqueletos" de conteúdo
//   spinner()                                        → indicador giratório
//   setBusy(button, true/false)                      → botão em andamento
//   withBusy(button, async () => {...})              → atalho para o padrão acima
// =====================================================================
import { h } from '../utils/dom.js';

/** Bloco cinza animado. width/height aceitam qualquer unidade CSS. */
export function skeleton({ width = '100%', height = '1rem', circle = false } = {}) {
  const node = h('span', { class: circle ? 'skeleton skeleton--circle' : 'skeleton', 'aria-hidden': 'true' });
  node.style.setProperty('--sk-w', width);
  node.style.setProperty('--sk-h', height);
  return node;
}

/** Envolve esqueletos com o aviso "Carregando…" para leitores de tela. */
function loadingRegion(className, ...children) {
  return h('div', { class: className, 'aria-busy': 'true' },
    h('span', { class: 'visually-hidden', role: 'status' }, 'Carregando…'),
    ...children);
}

export function skeletonCard() {
  return loadingRegion('skeleton-card',
    h('div', { class: 'skeleton-card__head' },
      skeleton({ width: '2.75rem', height: '2.75rem', circle: true }),
      h('div', { class: 'skeleton-stack' },
        skeleton({ width: '40%', height: '0.9rem' }),
        skeleton({ width: '25%', height: '0.7rem' }))),
    h('div', { class: 'skeleton-stack' },
      skeleton({ height: '0.9rem' }),
      skeleton({ width: '85%', height: '0.9rem' })),
    skeleton({ height: '11rem' }));
}

export function skeletonList(count = 3) {
  return h('div', { class: 'skeleton-stack' },
    Array.from({ length: count }, () => skeletonCard()));
}

/** Esqueleto de página inteira (título + cartões); usado pelo roteador. */
export function skeletonPage() {
  return h('div', { class: 'page', 'aria-busy': 'true' },
    h('span', { class: 'visually-hidden', role: 'status' }, 'Carregando página…'),
    h('div', { class: 'skeleton-stack' },
      skeleton({ width: '55%', height: '2rem' }),
      skeleton({ width: '35%', height: '1rem' })),
    h('div', { style: { height: '1.25rem' } }),
    skeletonList(2));
}

export function spinner() {
  return h('span', { class: 'spinner', 'aria-hidden': 'true' });
}

/**
 * Coloca/retira um botão do estado "em andamento": desabilita (evita
 * cliques duplos), mostra um spinner e informa leitores de tela.
 */
export function setBusy(button, busy) {
  if (busy) {
    if (button.getAttribute('aria-busy') === 'true') return;
    button.setAttribute('aria-busy', 'true');
    button.disabled = true;
    button.prepend(spinner());
  } else {
    button.removeAttribute('aria-busy');
    button.disabled = false;
    button.querySelector(':scope > .spinner')?.remove();
  }
}

/** Executa uma tarefa assíncrona mostrando o botão como ocupado. */
export async function withBusy(button, task) {
  setBusy(button, true);
  try {
    return await task();
  } finally {
    setBusy(button, false);
  }
}

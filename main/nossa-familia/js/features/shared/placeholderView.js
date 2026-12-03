// =====================================================================
// features/shared/placeholderView.js — tela "Em construção"
//
// Usada pelas rotas cujas funcionalidades ainda não foram implementadas.
// Ela NÃO exibe dados de exemplo: apenas diz, com clareza, o que vai
// aparecer ali e em qual etapa do desenvolvimento será ativado.
// =====================================================================
import { h } from '../../utils/dom.js';
import { pageHeader, subnav } from '../../components/pageHeader.js';
import { emptyState } from '../../components/states.js';
import { SUBNAVS } from '../../core/routes.js';

/**
 * @param {HTMLElement} container
 * @param {{route: object, path: string}} ctx
 * @param {{title: string, subtitle?: string, icon: string, stage: number, description: string}} options
 */
export function mountPlaceholder(container, ctx, options) {
  const sub = ctx.route.section ? SUBNAVS[ctx.route.section] : null;

  container.append(h('div', { class: 'page' },
    pageHeader({ title: options.title, subtitle: options.subtitle }),
    sub ? subnav(sub.items, ctx.path, sub.label) : null,
    emptyState({
      icon: options.icon,
      title: 'Em construção',
      text: options.description,
      badge: `Será ativado na Etapa ${options.stage}`,
    })));
}

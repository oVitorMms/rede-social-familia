// =====================================================================
// features/shared/notFoundView.js — endereço inexistente (404 interno)
// =====================================================================
import { h } from '../../utils/dom.js';
import { pageHeader } from '../../components/pageHeader.js';
import { emptyState } from '../../components/states.js';

export function mount(container) {
  container.append(h('div', { class: 'page' },
    pageHeader({ title: 'Página não encontrada' }),
    emptyState({
      icon: 'search',
      title: 'Não achamos essa página',
      text: 'O endereço pode estar errado ou a página foi movida.',
      action: { label: 'Voltar ao início', href: '#/inicio' },
    })));
}

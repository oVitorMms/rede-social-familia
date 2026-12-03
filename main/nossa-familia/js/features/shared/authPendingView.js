// =====================================================================
// features/shared/authPendingView.js — aviso temporário (Etapa 3)
//
// Exibida quando previewMode está desligado mas o login ainda não foi
// implementado. Desaparece na Etapa 4, quando o login real entrar.
// =====================================================================
import { h } from '../../utils/dom.js';
import { emptyState } from '../../components/states.js';

export function mount(container) {
  container.append(h('div', { class: 'page' },
    h('h1', { tabindex: '-1', class: 'visually-hidden' }, 'Acesso'),
    emptyState({
      icon: 'lock',
      title: 'Login ainda não disponível',
      text: 'A autenticação será implementada na Etapa 4. Para ver a interface agora, ligue "previewMode" em js/config.js.',
    })));
}

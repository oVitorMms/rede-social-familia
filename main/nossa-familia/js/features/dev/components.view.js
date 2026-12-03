// =====================================================================
// features/dev/components.view.js — galeria do design system
//
// Rota: #/componentes (não aparece na navegação).
// Serve para conferir visualmente cada componente e testar interações
// (toasts, modais, confirmação, carregamento) em qualquer tamanho de tela.
// Os nomes e textos aqui são EXEMPLOS de interface, não dados reais.
// =====================================================================
import { h } from '../../utils/dom.js';
import { icon, iconNames } from '../../components/icons.js';
import { pageHeader } from '../../components/pageHeader.js';
import { avatar } from '../../components/avatar.js';
import { emptyState, errorState } from '../../components/states.js';
import { skeletonCard, skeletonList, withBusy } from '../../components/loading.js';
import { toast } from '../../components/toast.js';
import { openModal, confirmDialog } from '../../components/modal.js';

const COLOR_TOKENS = [
  'primary', 'primary-soft', 'success', 'warning', 'danger', 'info',
  'bg', 'surface', 'surface-2', 'border', 'text', 'text-muted',
];

function section(title, ...children) {
  return h('section', { class: 'gallery-section' }, h('h2', null, title), ...children);
}

function row(...children) {
  return h('div', { class: 'gallery-row' }, ...children);
}

function button(label, variant, onclick, extra = {}) {
  return h('button', { type: 'button', class: `btn btn--${variant}${extra.size ? ` btn--${extra.size}` : ''}`, onclick, disabled: extra.disabled }, label);
}

function colorsSection() {
  return section('Cores',
    h('div', { class: 'swatches' },
      COLOR_TOKENS.map((token) => {
        const color = h('span', { class: 'swatch__color' });
        color.style.setProperty('--swatch', `var(--color-${token})`);
        return h('div', { class: 'swatch' }, color, h('span', null, token));
      })));
}

function typographySection() {
  return section('Tipografia',
    h('div', { class: 'type-sample' },
      h('h1', null, 'Título principal (h1)'),
      h('h2', null, 'Título de seção (h2)'),
      h('h3', null, 'Título menor (h3)'),
      h('p', null, 'Texto de parágrafo com tamanho padrão, pensado para leitura confortável no celular.'),
      h('p', { class: 'text-muted' }, 'Texto secundário em cor suave, usado para apoio e metadados.')));
}

function buttonsSection() {
  const loadingButton = h('button', { type: 'button', class: 'btn btn--primary' }, 'Salvar');
  loadingButton.addEventListener('click', () =>
    withBusy(loadingButton, () => new Promise((resolve) => setTimeout(resolve, 1500))));

  return section('Botões',
    row(
      button('Principal', 'primary'),
      button('Secundário', 'secondary'),
      button('Discreto', 'ghost'),
      button('Perigo', 'danger')),
    row(
      button('Pequeno', 'primary', null, { size: 'sm' }),
      button('Grande', 'primary', null, { size: 'lg' }),
      button('Desabilitado', 'primary', null, { disabled: true }),
      h('button', { type: 'button', class: 'btn btn--secondary btn--icon', 'aria-label': 'Adicionar' }, icon('plus')),
      h('button', { type: 'button', class: 'btn btn--ghost btn--icon', 'aria-label': 'Curtir' }, icon('thumbs-up'))),
    row(loadingButton, h('span', { class: 'text-muted' }, '← clique para ver o estado de carregamento')));
}

function fieldsSection() {
  const emailInput = h('input', {
    class: 'input', id: 'demo-email', type: 'email', placeholder: 'voce@exemplo.com',
    'aria-describedby': 'demo-email-feedback', autocomplete: 'off',
  });
  const emailField = h('div', { class: 'field' },
    h('label', { class: 'field__label', for: 'demo-email' }, 'E-mail (validação ao sair do campo)'),
    emailInput,
    h('span', { class: 'field__hint', id: 'demo-email-feedback' }, 'Digite um e-mail válido.'));

  const feedback = emailField.querySelector('#demo-email-feedback');
  emailInput.addEventListener('blur', () => {
    const valid = /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(emailInput.value);
    emailField.classList.toggle('field--error', !valid);
    emailInput.setAttribute('aria-invalid', String(!valid));
    feedback.className = valid ? 'field__hint' : 'field__error';
    feedback.textContent = valid ? 'Parece bom!' : 'Informe um e-mail válido.';
  });

  return section('Campos de formulário',
    h('div', { class: 'gallery-grid' },
      emailField,
      h('div', { class: 'field' },
        h('label', { class: 'field__label', for: 'demo-text' }, 'Mensagem'),
        h('textarea', { class: 'textarea', id: 'demo-text', placeholder: 'Escreva algo…' })),
      h('div', { class: 'field' },
        h('label', { class: 'field__label', for: 'demo-select' }, 'Categoria'),
        h('select', { class: 'select', id: 'demo-select' },
          h('option', null, 'Churrasco'), h('option', null, 'Viagem'), h('option', null, 'Aniversário'))),
      h('div', { class: 'field field--error' },
        h('label', { class: 'field__label', for: 'demo-error' }, 'Campo com erro'),
        h('input', { class: 'input', id: 'demo-error', 'aria-invalid': 'true', value: 'valor inválido' }),
        h('span', { class: 'field__error' }, 'Mensagem de erro de exemplo.'))));
}

function cardsSection() {
  return section('Cartões, chips e avatares',
    h('div', { class: 'gallery-grid' },
      h('article', { class: 'card' },
        h('h3', null, 'Cartão simples'),
        h('p', { class: 'text-muted' }, 'Superfície com borda suave, cantos arredondados e sombra discreta.')),
      h('article', { class: 'card card--interactive' },
        h('h3', null, 'Cartão interativo'),
        h('p', { class: 'text-muted' }, 'Passe o mouse: ele se eleva levemente.'))),
    row(
      h('span', { class: 'chip' }, 'Padrão'),
      h('span', { class: 'chip chip--primary' }, 'Marca'),
      h('span', { class: 'chip chip--success' }, 'Confirmado'),
      h('span', { class: 'chip chip--warning' }, 'Talvez'),
      h('span', { class: 'chip chip--info' }, 'Novo')),
    row(
      avatar({ name: 'Ana Souza', size: 'sm' }),
      avatar({ name: 'Bruno Lima' }),
      avatar({ name: 'Carla Dias', size: 'lg' }),
      avatar({ name: 'Daniel Alves', size: 'xl' }),
      avatar({ name: 'Elisa' }),
      avatar({ name: 'Fábio Rocha' }),
      avatar({ name: 'Gabi Nunes' }),
      avatar({ name: 'Heitor Matos' })));
}

function feedbackSection() {
  const result = h('p', { class: 'text-muted', role: 'status' }, 'Resultado da última confirmação aparece aqui.');

  const openSimple = () => openModal({
    title: 'Janela simples',
    body: h('p', { class: 'modal__text' }, 'Feche com o botão, a tecla Esc ou clicando fora. O foco volta ao botão que abriu a janela.'),
    actions: [{ label: 'Entendi', variant: 'primary' }],
  });

  const openForm = () => {
    const input = h('input', { class: 'input', id: 'sheet-name', placeholder: 'Ex.: Churrasco de domingo' });
    return openModal({
      title: 'Janela com formulário',
      body: h('div', { class: 'form-stack' },
        h('p', { class: 'modal__text' }, 'No celular esta janela sobe do rodapé (bottom sheet).'),
        h('div', { class: 'field' },
          h('label', { class: 'field__label', for: 'sheet-name' }, 'Nome do evento'),
          input)),
      actions: [
        { label: 'Cancelar', variant: 'secondary' },
        {
          label: 'Salvar', variant: 'primary', value: 'salvo',
          onClick: async () => {
            if (!input.value.trim()) { toast.error('Informe um nome.'); input.focus(); return false; }
            await new Promise((resolve) => setTimeout(resolve, 800));
            toast.success('Salvo com sucesso!');
          },
        },
      ],
    });
  };

  const openLocked = () => openModal({
    title: 'Janela obrigatória',
    dismissible: false,
    body: h('p', { class: 'modal__text' }, 'Esc, fundo e X não fecham esta janela. Só o botão.'),
    actions: [{ label: 'Continuar', variant: 'primary' }],
  });

  const askDelete = async () => {
    const confirmed = await confirmDialog({
      title: 'Excluir publicação?',
      message: 'Essa ação não pode ser desfeita.',
      confirmLabel: 'Excluir',
      danger: true,
    });
    result.textContent = confirmed ? 'Você confirmou a exclusão.' : 'Você cancelou.';
  };

  return section('Feedback: toasts e modais',
    row(
      button('Toast de sucesso', 'secondary', () => toast.success('Publicado com sucesso!')),
      button('Toast de erro', 'secondary', () => toast.error('Não foi possível salvar. Tente de novo.')),
      button('Toast informativo', 'secondary', () => toast.info('Link copiado.')),
      button('Toast com ação', 'secondary', () =>
        toast.info('Comentário removido.', { action: { label: 'Desfazer', onClick: () => toast.success('Ação desfeita.') } }))),
    row(
      button('Janela simples', 'secondary', openSimple),
      button('Janela com formulário', 'secondary', openForm),
      button('Janela obrigatória', 'secondary', openLocked),
      button('Confirmar exclusão', 'danger', askDelete)),
    result);
}

function statesSection() {
  return section('Carregamento e estados',
    h('div', { class: 'gallery-grid' }, skeletonCard(), skeletonList(1)),
    emptyState({
      icon: 'image', title: 'Nenhuma foto ainda',
      text: 'Quando alguém publicar, as fotos aparecem aqui.',
      action: { label: 'Criar publicação', onClick: () => toast.info('Exemplo de ação do estado vazio.') },
    }),
    errorState({ onRetry: () => toast.info('Tentando novamente…') }));
}

function iconsSection() {
  return section('Ícones',
    h('div', { class: 'icon-grid' },
      iconNames.map((name) =>
        h('div', { class: 'icon-grid__cell' }, icon(name, { size: 26 }), h('span', null, name)))));
}

export function mount(container) {
  container.append(h('div', { class: 'page page--wide' },
    pageHeader({
      title: 'Galeria de componentes',
      subtitle: 'Ferramenta de desenvolvimento do design system. Nomes e textos aqui são exemplos.',
    }),
    colorsSection(),
    typographySection(),
    buttonsSection(),
    fieldsSection(),
    cardsSection(),
    feedbackSection(),
    statesSection(),
    iconsSection()));
}

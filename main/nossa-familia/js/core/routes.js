// =====================================================================
// core/routes.js — mapa de rotas e itens de navegação
//
// Cada rota tem:
//   path      endereço (após o #). Ex.: '/familia/membros'. Aceita :parametros.
//   nav       qual item da navegação principal fica destacado
//   title     título da aba do navegador
//   load      função que importa a view sob demanda (carregamento tardio)
//   redirect  (opcional) leva para outra rota
//
// Uma view é um módulo que exporta  mount(container, ctx)  e pode
// devolver uma função (ou { unmount }) chamada ao sair da página — é
// onde as assinaturas Realtime serão encerradas (Etapa 5).
// =====================================================================

export const DEFAULT_PATH = '/inicio';

/** Itens exibidos na navegação principal (sidebar e barra inferior). */
export const NAV_ITEMS = [
  { key: 'inicio',     label: 'Início',     icon: 'home',     path: '/inicio' },
  { key: 'familia',    label: 'Família',    icon: 'users',    path: '/familia/membros' },
  { key: 'calendario', label: 'Calendário', icon: 'calendar', path: '/calendario' },
  { key: 'filmes',     label: 'Filmes',     icon: 'film',     path: '/filmes/rodada' },
  { key: 'perfil',     label: 'Perfil',     icon: 'user',     path: '/perfil' },
];

/** Sub-navegação de cada seção. */
export const SUBNAVS = {
  familia: {
    label: 'Seções da família',
    items: [
      { path: '/familia/membros',       label: 'Membros' },
      { path: '/familia/pets',          label: 'Pets' },
      { path: '/familia/profissionais', label: 'Profissionais' },
      { path: '/familia/boletim',       label: 'Boletim' },
    ],
  },
  filmes: {
    label: 'Seções de filmes',
    items: [
      { path: '/filmes/rodada',     label: 'Filme da semana' },
      { path: '/filmes/assistidos', label: 'Já assistimos' },
    ],
  },
};

/**
 * Cria o carregador de uma tela ainda não implementada. Ela mostra um
 * estado "Em construção" EXPLÍCITO (nada de dados falsos) e diz em qual
 * etapa a funcionalidade será ativada.
 */
function placeholder(options) {
  return () => import('../features/shared/placeholderView.js')
    .then((module) => ({ mount: (container, ctx) => module.mountPlaceholder(container, ctx, options) }));
}

export const ROUTES = [
  {
    path: '/inicio', nav: 'inicio', title: 'Início',
    load: placeholder({
      title: 'Início', icon: 'home', stage: 5,
      subtitle: 'O que a família anda compartilhando.',
      description: 'Aqui aparecerá o feed da família: publicações com fotos e vídeos, enquetes, curtidas e comentários em tempo real.',
    }),
  },

  { path: '/familia', redirect: '/familia/membros' },
  {
    path: '/familia/membros', nav: 'familia', section: 'familia', title: 'Membros',
    load: placeholder({
      title: 'Família', icon: 'users', stage: 4,
      subtitle: 'Quem faz parte do nosso grupo.',
      description: 'Aqui aparecerão os integrantes da família, com foto, aniversário e tamanhos (úteis para presentes).',
    }),
  },
  {
    path: '/familia/pets', nav: 'familia', section: 'familia', title: 'Pets',
    load: placeholder({
      title: 'Família', icon: 'paw', stage: 6,
      subtitle: 'Os bichinhos da casa.',
      description: 'Aqui aparecerão os perfis dos pets, com foto, curiosidades e manias de cada um.',
    }),
  },
  {
    path: '/familia/profissionais', nav: 'familia', section: 'familia', title: 'Profissionais',
    load: placeholder({
      title: 'Família', icon: 'briefcase', stage: 6,
      subtitle: 'Indicações de confiança.',
      description: 'Aqui aparecerá o guia de profissionais recomendados pela família, com busca e filtro por categoria.',
    }),
  },
  {
    path: '/familia/boletim', nav: 'familia', section: 'familia', title: 'Boletim',
    load: placeholder({
      title: 'Família', icon: 'newspaper', stage: 6,
      subtitle: 'O jornalzinho do mês.',
      description: 'Aqui aparecerá o boletim mensal: aniversariantes, eventos, publicações mais curtidas e o filme vencedor, com dados reais.',
    }),
  },

  {
    path: '/calendario', nav: 'calendario', title: 'Calendário',
    load: placeholder({
      title: 'Calendário', icon: 'calendar', stage: 5,
      subtitle: 'Encontros, festas e aniversários.',
      description: 'Aqui aparecerá o calendário mensal da família, com eventos, confirmação de presença e lista de itens para levar.',
    }),
  },

  { path: '/filmes', redirect: '/filmes/rodada' },
  {
    path: '/filmes/rodada', nav: 'filmes', section: 'filmes', title: 'Filme da semana',
    load: placeholder({
      title: 'Filmes', icon: 'film', stage: 5,
      subtitle: 'O que vamos assistir no fim de semana?',
      description: 'Aqui aparecerá a rodada atual: sugestões com pôster (busca no TMDB), votação e contagem regressiva para o encerramento.',
    }),
  },
  {
    path: '/filmes/assistidos', nav: 'filmes', section: 'filmes', title: 'Já assistimos',
    load: placeholder({
      title: 'Filmes', icon: 'star', stage: 5,
      subtitle: 'A galeria da família.',
      description: 'Aqui aparecerá a galeria de filmes já assistidos, com a média das notas dadas pela família.',
    }),
  },

  {
    path: '/perfil', nav: 'perfil', title: 'Perfil',
    load: placeholder({
      title: 'Perfil', icon: 'user', stage: 4,
      subtitle: 'Seus dados e suas publicações.',
      description: 'Aqui você poderá editar seu perfil, ver suas publicações e sair da conta.',
    }),
  },

  // Ferramenta de desenvolvimento: fora da navegação, acessível por #/componentes
  {
    path: '/componentes', nav: null, title: 'Galeria de componentes',
    load: () => import('../features/dev/components.view.js'),
  },
];

/** Rota exibida quando o endereço não existe. */
export const NOT_FOUND_ROUTE = {
  path: '*', nav: null, title: 'Página não encontrada',
  load: () => import('../features/shared/notFoundView.js'),
};

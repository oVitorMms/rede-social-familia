// =====================================================================
// main.js — ponto de entrada do app
//
// Monta a navegação, instala os tratadores globais de erro e inicia o
// roteador. Nenhuma regra de negócio mora aqui: cada tela vive em
// js/features/<módulo>.
// =====================================================================
import { config } from './config.js';
import { ROUTES, NOT_FOUND_ROUTE, NAV_ITEMS, DEFAULT_PATH } from './core/routes.js';
import { createRouter } from './core/router.js';
import { getAccessState } from './core/session.js';
import { installGlobalErrorHandlers } from './core/errors.js';
import { renderNavigation, setActiveNav } from './components/navigation.js';
import { initConnectionBanner } from './components/connectionBanner.js';
import { closeAllModals } from './components/modal.js';

function boot() {
  installGlobalErrorHandlers();

  document.title = config.brand.name;

  renderNavigation({
    sidebar: document.getElementById('sidebar'),
    topbar: document.getElementById('topbar'),
    bottomNav: document.getElementById('bottom-nav'),
    brand: config.brand,
    items: NAV_ITEMS,
  });

  initConnectionBanner();

  const router = createRouter({
    routes: ROUTES,
    notFoundRoute: NOT_FOUND_ROUTE,
    defaultPath: DEFAULT_PATH,
    outlet: document.getElementById('view'),
    announcer: document.getElementById('route-announcer'),
    titleSuffix: config.brand.name,

    // Guarda de acesso. Etapa 3: só bloqueia se o preview estiver desligado.
    // Etapa 4: passará a exigir sessão válida e pertencimento à família.
    guard: () => (getAccessState().status === 'auth-not-implemented'
      ? import('./features/shared/authPendingView.js')
      : null),

    // Fecha janelas abertas ao trocar de página (ex.: botão Voltar)
    onBeforeRender: closeAllModals,
    onRoute: (route) => setActiveNav(route.nav),
  });

  router.start();
}

boot();

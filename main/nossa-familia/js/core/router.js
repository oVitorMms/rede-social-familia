// =====================================================================
// core/router.js — roteador por hash (#/rota)
//
// Por que hash? O GitHub Pages é um site estático: um endereço como
// /familia daria erro 404 ao recarregar a página. Com #/familia o
// servidor sempre entrega o index.html e o JavaScript decide a tela.
//
// O que ele faz a cada navegação:
//   1. encerra a view anterior (chama o "unmount": fecha Realtime etc.)
//   2. aplica a guarda de acesso (login/permissão — Etapa 4)
//   3. carrega a view sob demanda, com esqueleto se demorar
//   4. mostra erro com "Tentar novamente" se a view falhar
//   5. atualiza título, item ativo da navegação e anuncia a página
//      para leitores de tela; move o foco para o <h1>
//
// Navegações rápidas e sobrepostas são seguras: só a mais recente vence.
// =====================================================================
import { skeletonPage } from '../components/loading.js';
import { errorState } from '../components/states.js';

/** Converte '/familia/pets/:id' em uma expressão regular + lista de parâmetros. */
function compilePath(path) {
  const keys = [];
  const pattern = path
    .split('/')
    .map((segment) => {
      if (segment.startsWith(':')) {
        keys.push(segment.slice(1));
        return '([^/]+)';
      }
      return segment.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    })
    .join('/');
  return { regex: new RegExp(`^${pattern}$`), keys };
}

/** Lê o hash atual: '#/familia/pets?x=1' → { path: '/familia/pets', query: { x: '1' } } */
function parseHash() {
  const raw = window.location.hash.replace(/^#/, '');
  const [pathPart, queryPart = ''] = raw.split('?');
  const path = `/${pathPart.replace(/^\/+/, '')}`.replace(/\/+$/, '') || '/';
  return { path, query: Object.fromEntries(new URLSearchParams(queryPart)) };
}

/**
 * @param {object} options
 * @param {object[]} options.routes
 * @param {object} options.notFoundRoute
 * @param {string} options.defaultPath
 * @param {HTMLElement} options.outlet            onde as views são montadas
 * @param {HTMLElement} options.announcer         região aria-live
 * @param {string} options.titleSuffix            ex.: 'Nossa Família'
 * @param {(route) => ({mount: Function}|null)} [options.guard]  devolve uma view substituta para bloquear
 * @param {() => void} [options.onBeforeRender]
 * @param {(route, ctx) => void} [options.onRoute]
 */
export function createRouter({
  routes, notFoundRoute, defaultPath, outlet, announcer, titleSuffix,
  guard, onBeforeRender, onRoute,
}) {
  const compiled = routes
    .filter((route) => route.path !== '*')
    .map((route) => ({ route, ...compilePath(route.path) }));

  let currentView = null;   // o que a view devolveu de mount()
  let renderToken = 0;      // identifica a navegação mais recente
  let firstRender = true;

  function match(path) {
    for (const { route, regex, keys } of compiled) {
      const result = regex.exec(path);
      if (result) {
        const params = Object.fromEntries(keys.map((key, i) => [key, decodeURIComponent(result[i + 1])]));
        return { route, params };
      }
    }
    return null;
  }

  async function unmountCurrent() {
    const view = currentView;
    currentView = null;
    try {
      if (typeof view === 'function') await view();
      else if (view && typeof view.unmount === 'function') await view.unmount();
    } catch (error) {
      console.error('Erro ao encerrar a view anterior', error);
    }
  }

  function navigate(path, { replace = false } = {}) {
    if (replace) {
      window.history.replaceState(null, '', `#${path}`);
      render();
    } else {
      window.location.hash = path; // dispara "hashchange" → render()
    }
  }

  async function render() {
    const token = ++renderToken;
    const { path, query } = parseHash();

    if (path === '/') {
      navigate(defaultPath, { replace: true });
      return;
    }

    const found = match(path);
    const route = found ? found.route : notFoundRoute;
    const params = found ? found.params : {};

    if (route.redirect) {
      navigate(route.redirect, { replace: true });
      return;
    }

    onBeforeRender?.();
    await unmountCurrent();
    if (token !== renderToken) return;

    const ctx = { route, params, query, path, navigate };
    outlet.setAttribute('aria-busy', 'true');
    outlet.replaceChildren();

    // Só mostra o esqueleto se o carregamento demorar (evita "piscar")
    const skeletonTimer = setTimeout(() => {
      if (token === renderToken) outlet.replaceChildren(skeletonPage());
    }, 150);

    try {
      const blockedView = await guard?.(route); // a guarda pode ser assíncrona
      const view = blockedView ?? (await route.load());
      if (token !== renderToken) return;

      clearTimeout(skeletonTimer);
      outlet.replaceChildren();
      const result = await view.mount(outlet, ctx);

      if (token !== renderToken) {
        // Outra navegação começou enquanto esta montava: descarta
        currentView = result ?? null;
        await unmountCurrent();
        return;
      }
      currentView = result ?? null;
    } catch (error) {
      clearTimeout(skeletonTimer);
      if (token !== renderToken) return;
      console.error(`Erro ao abrir a rota ${path}`, error);
      outlet.replaceChildren(errorState({ onRetry: () => render() }));
    } finally {
      clearTimeout(skeletonTimer);
      if (token === renderToken) outlet.removeAttribute('aria-busy');
    }

    if (token !== renderToken) return;

    // Acabamento da navegação
    const title = `${route.title} · ${titleSuffix}`;
    document.title = title;
    announcer.textContent = '';
    announcer.textContent = route.title;
    onRoute?.(route, ctx);

    window.scrollTo(0, 0);
    if (!firstRender) {
      // Leva o foco ao título da nova página (teclado e leitores de tela)
      const heading = outlet.querySelector('h1');
      (heading ?? outlet).focus({ preventScroll: true });
    }
    firstRender = false;
  }

  function start() {
    window.addEventListener('hashchange', render);
    return render();
  }

  return { start, navigate, render };
}

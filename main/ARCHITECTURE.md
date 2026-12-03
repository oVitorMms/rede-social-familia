# ARCHITECTURE — Nossa Família

Este documento explica **onde cada coisa mora e como as peças se falam**.
Ele cobre o que existe até a Etapa 3 e será ampliado a cada etapa (autenticação,
dados, Realtime, imagens). Seções marcadas **(planejado)** ainda não existem.

## Visão geral

```text
Navegador (GitHub Pages: arquivos estáticos)
   index.html ── carrega ──► js/main.js
                               │
        ┌──────────────────────┼───────────────────────┐
        ▼                      ▼                       ▼
   core/router.js      components/navigation.js   core/errors.js
   (qual tela?)        (menus: lateral/inferior)  (erros → mensagens)
        │
        ▼  carrega sob demanda
   features/<módulo>/view.js ──usa──► components/* (modal, toast, ...)
        │
        ▼  (planejado, Etapa 4+)
   data/*.repo.js ──► Supabase (Auth, Postgres+RLS, Storage, Realtime)
```

Princípio central: **a interface nunca é a camada de segurança**. Tudo que
importa (quem vê o quê, um voto por pessoa, papéis) é garantido pelo banco
(`supabase/`). O JavaScript apenas apresenta dados e melhora a experiência.

## Pastas e arquivos

### Raiz
| Arquivo | Responsabilidade |
|---|---|
| `index.html` | Esqueleto da página: áreas (sidebar, topbar, `main`, bottom nav), regiões de toast e modal, **Content-Security-Policy** e ordem dos CSS. Só carrega `js/main.js`. |
| `.nojekyll` | Impede o GitHub Pages de processar o site com Jekyll. |
| `.gitignore` | Evita versionar segredos e capturas de teste. |

### `css/` (ordem de carregamento importa)
| Arquivo | Responsabilidade |
|---|---|
| `tokens.css` | **Design system**: cores (claro/escuro), tipografia, espaçamento, raios, sombras, movimento. Para mudar a identidade visual, edite aqui. |
| `reset.css` | Normaliza navegadores; respeita `prefers-reduced-motion`. |
| `base.css` | Estilos globais de elementos, foco visível, `.visually-hidden`, animações-base. |
| `layout.css` | Estrutura do app: celular (topbar + bottom nav) e desktop (sidebar), breakpoint em 900px. |
| `components.css` | Botões, campos, cartões, chips, avatar, sub-navegação, estados vazio/erro, skeleton, toast, modal, banner de conexão. |
| `features/*.css` | Estilos específicos de um módulo (hoje só `gallery.css`). |

### `js/core/` — infraestrutura
| Arquivo | Responsabilidade |
|---|---|
| `routes.js` | **Mapa de rotas** e itens do menu. Para criar uma tela nova, adicione uma entrada aqui. |
| `router.js` | Roteador por hash (`#/rota`). Carrega views sob demanda, encerra a anterior, mostra esqueleto/erro, atualiza título e foco. |
| `session.js` | Estado de acesso. Etapa 3: apenas `previewMode`. **(Etapa 4: sessão real do Supabase.)** |
| `errors.js` | Converte erros técnicos em frases amigáveis; captura erros não tratados. |

### `js/components/` — blocos reutilizáveis
| Arquivo | Uso |
|---|---|
| `icons.js` | `icon('home')` — SVG inline. Adicione ícones em `PATHS`. |
| `logo.js` | Logotipo (troque aqui e em `assets/icons/favicon.svg`). |
| `navigation.js` | Gera sidebar, topbar e bottom nav a partir de `NAV_ITEMS`; `setActiveNav()`. |
| `pageHeader.js` | `pageHeader({title, subtitle, actions})` e `subnav(items, path, label)`. |
| `modal.js` | `openModal()`, `confirmDialog()`, `closeAllModals()` sobre `<dialog>` nativo. |
| `toast.js` | `toast.success/error/info()`. |
| `loading.js` | `skeletonCard/List/Page()`, `spinner()`, `setBusy()`, `withBusy()`. |
| `states.js` | `emptyState()` e `errorState()`. |
| `avatar.js` | `avatar({name, src, size})` com iniciais como alternativa. |
| `connectionBanner.js` | Aviso de falta de internet. |

### `js/features/` — telas
Cada módulo terá sua pasta (`feed/`, `calendar/`, `movies/`...). Hoje:
`shared/` (tela "Em construção", 404, aviso de login pendente) e `dev/`
(galeria de componentes em `#/componentes`).

### `js/utils/dom.js`
`h(tag, props, ...filhos)` cria elementos **sem `innerHTML`**: textos viram nós
de texto, então conteúdo de usuários nunca é interpretado como HTML (proteção
contra XSS). Regra do projeto: **nunca montar HTML com texto de usuário em string**.

## Como uma tela é aberta (fluxo de navegação)

1. O usuário clica em um link `href="#/familia/pets"` (ou usa Voltar/Avançar).
2. O navegador dispara `hashchange` → `router.render()`.
3. O roteador lê o hash, encontra a rota em `routes.js` (ou usa a de 404).
4. Fecha modais abertos (`closeAllModals`) e chama o *unmount* da view anterior.
5. Aplica a **guarda** (`guard` em `main.js`).
6. `route.load()` importa o módulo da view; se demorar >150 ms, mostra esqueleto.
7. Chama `view.mount(container, ctx)`. Se falhar, mostra `errorState` com "Tentar novamente".
8. Atualiza `document.title`, anuncia a página a leitores de tela, destaca o item de menu e move o foco para o `<h1>`.

Navegações rápidas e sobrepostas são seguras: um "token" garante que só a mais recente prevalece.

### Contrato de uma view
```js
export function mount(container, ctx) {
  // ctx = { route, params, query, path, navigate }
  container.append(/* ...elementos criados com h()... */);
  return () => { /* unmount: encerrar Realtime, timers, listeners */ };
}
```

## Responsividade

- **Mobile-first.** Abaixo de 900px: topbar + bottom nav fixa com áreas seguras (notch).
- **≥ 900px:** sidebar fixa, conteúdo centralizado (`--content-width`).
- Modais viram *bottom sheet* no celular (confirmações curtas ficam centralizadas).
- Com um modal aberto no celular, toasts sobem para o topo para não cobrir botões.
- Os três menus vêm da mesma lista, nunca ficam diferentes entre si.

## Acessibilidade (já implementada)

Link "Pular para o conteúdo"; landmarks (`aside`, `header`, `main`, `nav`);
`aria-current` nos menus; foco visível; foco movido ao `<h1>` ao navegar;
região `aria-live` anunciando a página; modais nativos (foco preso, Esc,
retorno do foco); toasts com `role` correto; respeito a
`prefers-reduced-motion` e `prefers-color-scheme`; contraste ≥ 4,5:1 nos pares
principais do design system.

## Segurança do front-end (já implementada)

- **CSP** em `index.html`: só scripts/estilos do próprio site; Supabase, TMDB e
  incorporação de vídeo explicitamente liberados. Atributos `style=""` e scripts
  inline são bloqueados, por isso o código usa CSSOM (`el.style...`) e `h()`.
  **Ao adicionar um serviço externo, inclua o domínio na CSP.**
- `config.js` é público: sem segredos.
- Sem `innerHTML` com dados de usuário (`icons.js` e `logo.js` usam constantes internas).

## Planejado (próximas etapas)

- **Autenticação e autorização (Etapa 4):** `core/session.js` passa a ler a sessão
  do Supabase (PKCE); a guarda redireciona não autenticados; quem não resgatou o
  código da família vê só a tela do código (`redeem_family_code`); papel
  (`member`/`admin`) vem de `family_members`, nunca do navegador.
- **Acesso a dados (Etapa 4+):** pasta `js/data/` com um repositório por tabela;
  **somente ela** conversa com o Supabase. Views chamam repositórios.
- **Realtime (Etapa 5):** cada módulo abre um canal ao montar e o fecha no *unmount*.
- **Imagens (Etapa 5):** compressão por Canvas (1080px, JPEG 0,80) + miniatura;
  buckets privados com URLs assinadas.

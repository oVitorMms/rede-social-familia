# Nossa Família

Plataforma social **privada** para a família: feed, enquetes, calendário de
eventos, filme do fim de semana, boletim mensal, pets e guia de profissionais.

> **Estado atual: Etapa 3 concluída (interface e navegação).** O banco de dados
> (Etapa 2) está escrito e aguarda você executá-lo. Login e funcionalidades
> reais chegam nas Etapas 4–6. Veja `docs/PROJECT_STATUS.md`.

## Tecnologias

HTML5, CSS3 e JavaScript puro (ES Modules) no navegador; Supabase (PostgreSQL,
Auth, Storage, Realtime, RLS) como backend; GitHub Pages para hospedar.
Sem frameworks, sem bundler, sem Node no servidor.

## Ver a interface agora (modo pré-visualização)

Módulos ES **não funcionam** abrindo o `index.html` com duplo clique
(`file://`): o navegador bloqueia. É preciso um servidor local. Na pasta do
projeto, no terminal:

```bash
python3 -m http.server 8080
```

Depois abra <http://localhost:8080>. (Alternativa no VS Code: extensão
**Live Server**, botão "Go Live".)

- O app abre em **modo pré-visualização** (`previewMode: true` em
  `js/config.js`): mostra a navegação e as telas, mas as áreas ainda não
  implementadas dizem "Em construção" e em qual etapa serão ativadas.
- Galeria do design system (botões, campos, modais, toasts, cores, ícones):
  <http://localhost:8080/#/componentes>

## Estrutura

```text
index.html              ponto de entrada (estrutura, CSP, links de CSS/JS)
css/                    tokens.css (design system), reset, base, layout, components
js/main.js              inicialização
js/config.js            configuração PÚBLICA (nome, URL e chave publishable)
js/core/                roteador, rotas, sessão, tratamento de erros
js/components/          modal, toast, loading, estados, avatar, navegação, ícones
js/features/            uma pasta por módulo (telas)
js/utils/               utilitários (dom.js)
supabase/               banco de dados (migrations, testes de RLS) — Etapa 2
docs/                   PROJECT_STATUS.md, ARCHITECTURE.md
tests/ui/e2e_ui.py      testes automatizados de interface (opcional)
```

Mais detalhes em `docs/ARCHITECTURE.md`.

## Segurança em uma frase

O site é público (GitHub Pages), mas **os dados são protegidos no banco**
(RLS). Nunca coloque chave `service_role`, código da família ou chave do TMDB
em arquivos do projeto.

## Testes de interface (opcional)

Veja o cabeçalho de `tests/ui/e2e_ui.py` (usa Playwright + Chromium).

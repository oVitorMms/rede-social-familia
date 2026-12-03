# PROJECT_STATUS — Nossa Família

Última atualização: **Etapa 3 (estrutura visual) entregue e testada em navegador automatizado. Etapa 2 (banco) segue aguardando execução e validação pelo usuário.**

> Este arquivo permite retomar o projeto em qualquer conversa nova: cole-o
> junto com o prompt mestre e diga em que etapa estamos.

## Legenda de estados

- **Escrito**: o código existe, revisado de forma estática, **nunca executado**.
- **Testado**: executado de verdade com resultado conferido (ver "Testes realizados" para o ambiente exato).
- **Depende de você**: exige conta, chave ou configuração que só o usuário pode fazer.

Situação: a **interface (Etapa 3)** foi testada em um Chromium automatizado.
O **banco (Etapa 2)** continua só "Escrito": o ambiente de desenvolvimento não
tem PostgreSQL nem acesso ao seu Supabase.

## Etapas

| Etapa | Descrição | Estado |
|------:|-----------|--------|
| 1 | Planejamento e arquitetura | Concluída (aprovada; recomendações adotadas) |
| 2 | Banco de dados (SQL, RLS, Storage) | **Escrita — falta você executar e rodar os testes** |
| 3 | Estrutura visual | **Concluída e testada em Chromium** (falta Safari/Firefox e celular real) |
| 4 | Autenticação e integração | Pendente |
| 5 | Funcionalidades principais | Pendente |
| 6 | Funcionalidades complementares | Pendente |
| 7 | Testes e refinamento | Pendente |
| 8 | Entrega | Pendente |

## Requisitos de banco (Etapa 2)

| Requisito | Estado | Observação |
|-----------|--------|-----------|
| RF01.1 cadastro/login (dados de suporte) | Escrito | Trigger cria perfil; Auth em si é config do Supabase (Etapa 4) |
| RF01.2 código secreto validado no servidor | Escrito | `redeem_family_code`, hash bcrypt, limite de tentativas |
| RF01.3 perfil (campos e permissões) | Escrito | Só o dono edita; data de entrada vem de `family_members.joined_at` |
| RF02.1 publicações com imagens/vídeo | Escrito | Tabelas + RLS; upload/embed na Etapa 5 |
| RF02.2 enquetes (2–5 opções, 1 voto) | Escrito | Resultados em tempo real via Realtime (0007) |
| RF02.3 curtir/descurtir atômico | Escrito | `set_reaction` + PK (post, usuário) |
| RF02.4 comentários | Escrito | |
| RF02.5 editar/excluir publicação | Escrito | Edição só do texto, só o autor; admin pode excluir |
| RF03.1–3.4 calendário, eventos, presença, lista | Escrito | Aniversários derivados de `profiles.birth_date` |
| RF04.1–4.2 sugestões e votação | Escrito | Dados do TMDB + cadastro manual possível |
| RF04.3 encerramento (manual/automático, empate) | Escrito | `admin_close_round`, `auto_close_due_rounds`, `admin_resolve_tie`; cron em 0008 |
| RF04.4 galeria e notas 1–5 | Escrito | View `watched_movies_with_stats` |
| Módulo 5 boletim | **Pendente** | Migração 0009 na Etapa 6 |
| Módulo 6 pets | Escrito | |
| Módulo 7 profissionais | Escrito | |
| Módulo 8 modo festa | Pendente | Só front-end |
| Permissões membro/admin | Escrito | `family_members.role`; funções `admin_*` |
| Storage seguro e econômico | Escrito | Buckets privados, limite 1–2 MB, só JPEG, políticas por pasta |
| Realtime | Escrito | Tabelas na publicação; assinaturas no JS (Etapa 5) |

## Requisitos de interface (Etapa 3)

| Item | Estado | Observação |
|------|--------|-----------|
| HTML principal e estrutura | Testado (Chromium) | `index.html`, landmarks, CSP |
| Navegação interna sem recarregar | Testado (Chromium) | Roteador por hash; Voltar, recarregar rota profunda, redirects, 404 |
| Sidebar (desktop) / bottom nav (celular) | Testado (Chromium) | Breakpoint 900px; item ativo; áreas seguras |
| Design system | Testado (Chromium) | `tokens.css`, claro/escuro, galeria em `#/componentes` |
| Modais (diálogo e bottom sheet), confirmação | Testado (Chromium) | Esc, foco, não-dispensável, onClick assíncrono |
| Toasts | Testado (Chromium) | Limite de 3, sem duplicar, acima de modais |
| Loading (skeleton, botão ocupado), vazio, erro | Testado (Chromium) | |
| Banner de falta de conexão | Testado (Chromium) | |
| Acessibilidade básica | Parcial | Teclado/foco/ARIA testados no que é automatizável; **leitor de tela real não testado** |
| Modo festa, boletim, pets, profissionais (telas) | Pendente | Etapa 6; hoje mostram "Em construção" |
| Telas de login/cadastro/código | Pendente | Etapa 4 |
| PWA (manifest, service worker) | Pendente | Planejado para a Etapa 7/8, para não atrapalhar o desenvolvimento com cache |
| Fontes e ícones hospedados localmente | Parcial | Ícones: sim. Fontes: pilha do sistema (sem arquivo de fonte); trocar é opcional |

**Telas "Em construção"** exibem explicitamente o que virá e em qual etapa, sem dados falsos.

## Decisões técnicas tomadas

1. **Código da família**: resgate após o cadastro, comparado em SQL (sem Edge Function). Ninguém acessa dados sem ele.
2. **Papéis** em `family_members` (não em `profiles`), sem política de escrita para o cliente.
3. **Remoção de membro** = `status 'removed'`; conteúdo preservado e atribuído como "ex-membro".
4. **Último admin** não pode ser removido nem rebaixado.
5. **Buckets privados** + URLs assinadas; miniaturas geradas no navegador.
6. **Pôsteres do TMDB não são copiados**: guardamos `poster_path` e usamos o CDN do TMDB (economiza Storage). Pôster manual vai em `movies/{user_id}/...`.
7. **Encerramento de rodadas**: cron a cada 15 min fecha rodadas com `closes_at` vencido (idempotente). Horário em `family_settings` (sábado 15:00, America/Sao_Paulo).
8. **Empate**: rodada vira `tied`, nova rodada abre, admin resolve depois. **Sem votos**: fecha sem vencedor.
9. **Voto de filme** pode ser trocado enquanto a rodada está aberta; pode votar no próprio filme.
10. **Votos de enquete públicos** entre membros; definitivos.
11. **Pets**: qualquer membro cadastra/edita; exclui o autor ou admin. **Profissionais**: o autor ou admin edita/exclui.
12. **Edge Functions em JavaScript** (respeita "sem TypeScript"). Só haverá uma: proxy do TMDB (Etapa 5).
13. Migrações **numeradas** em vez de um `schema.sql` único; `policies.sql` separado foi dispensado porque as políticas ficam junto das tabelas que protegem.
14. Desvio do exemplo do prompt: pasta `movies/` usa o id do **usuário** (não do filme) para que a política consiga validar a posse.
15. **Roteamento por hash** (`#/rota`), compatível com GitHub Pages; views carregadas sob demanda (`import()`).
16. **Organização por funcionalidade** (`js/features/<módulo>`) e camada `js/data/` futura como único ponto de acesso ao Supabase.
17. **Modais com `<dialog>` nativo** (foco, Esc e inércia do fundo vêm do navegador) e **toasts na camada superior (Popover API)** para aparecerem acima de modais; com modal aberto no celular, toasts vão ao topo.
18. **CSP por `<meta>`** no `index.html` (GitHub Pages não permite cabeçalhos). Sem `innerHTML` com dados de usuário: elementos criados por `h()`.
19. **Fontes do sistema** em vez de Google Fonts (sem requisição externa, mais rápido e privado). Os ícones são SVG inline próprios.
20. **`previewMode`** em `js/config.js` permite ver a interface antes do login existir; deve ser desligado na Etapa 4.

## Testes realizados

| Verificação | Resultado |
|-------------|-----------|
| Todas as 21 tabelas com RLS ligada e acesso do `anon` revogado | OK (script estático) |
| Blocos `$$` e parênteses balanceados nos 8 arquivos | OK |
| Toda função `SECURITY DEFINER` com `search_path` fixo | OK |
| Políticas só referenciam tabelas existentes; grants só de funções existentes | OK |
| Execução real das migrações no Supabase | **Não feito (depende de você)** |
| **Interface:** 83 verificações automatizadas em Chromium headless (celular 390×844 e desktop 1280×800) | **83/83 passaram** |
| Interface: modo escuro e `prefers-reduced-motion` | OK (Chromium) |
| Interface: zero erros de console e zero requisições falhas **com a CSP ligada** | OK (Chromium) |
| Interface: 238 quadros amostrados durante navegação (sem destaque inconsistente nem flash em branco) | OK |
| Interface: inspeção visual de capturas (celular, desktop, escuro, bottom sheet, toast sobre modal) | OK |
| Interface em Safari, Firefox e celular real | **Não feito (depende de você)** |
| Interface com leitor de tela (VoiceOver/TalkBack/NVDA) | **Não feito** |
| `supabase/tests/rls_tests.sql` (116 verificações de segurança e regras) | **Escrito, não executado (depende de você)** |

## O que depende de você agora

1. Criar o projeto no Supabase.
2. Executar as migrações 0001 → 0007 (e 0008 após ligar o pg_cron), na ordem.
3. Executar `tests/rls_tests.sql` e me enviar o relatório (ou as mensagens de erro).
4. Definir o código secreto da família (seção 3.1 do `supabase/README.md`).

Você pode me enviar o resultado dos testes mesmo que haja falhas: é para isso que eles existem.

## Problemas conhecidos / riscos

- SQL nunca executado: podem existir erros de sintaxe ou de permissão específicos do Supabase (por exemplo, políticas em `storage.objects`, que variam um pouco entre versões). Serão corrigidos com base nas mensagens que você enviar.
- O teste de Storage insere linhas direto em `storage.objects`; se a sua versão do Supabase restringir isso, alguns itens T11 podem falhar por esse motivo (não por falha de segurança).
- O e-mail padrão do Supabase tem limites muito baixos: será preciso SMTP próprio na Etapa 4.
- O plano gratuito pausa o projeto após 7 dias sem atividade: a rotina de keep-alive (GitHub Actions) será entregue com a publicação.
- Não há backup automático no plano gratuito: procedimento manual no guia.

## Problemas encontrados e corrigidos na Etapa 3

- Parêntese sobrando em `navigation.js` impedia o app inteiro de carregar (pego pelo teste no navegador; a checagem de sintaxe do Node não o detectou porque tratava os arquivos como CommonJS).
- A guarda de acesso assíncrona do roteador não era aguardada (corrigido antes de qualquer uso).
- Toasts ficavam **escondidos atrás do fundo de um modal**; depois de corrigido com a Popover API, passaram a **cobrir os botões** da bottom sheet no celular; corrigido movendo-os ao topo enquanto há modal.

## Limitações conhecidas da interface

- Toasts exibidos enquanto um modal está aberto não são clicáveis (o navegador torna inerte tudo fora do modal); somem sozinhos.
- Popover API exige navegadores de 2024 em diante (Chrome 114+, Safari 17+, Firefox 125+). Em navegador mais antigo os toasts continuam funcionando, mas podem ficar atrás de um modal.
- `color-mix()` exige Safari 16.2+ / Chrome 111+ / Firefox 113+.
- Não há seletor manual de tema: segue a preferência do sistema.

## Próximas tarefas

1. **Você**: ver a interface (`python3 -m http.server 8080` na pasta do projeto) e dizer se o visual agrada; executar a Etapa 2 e validar com os testes.
2. **Etapa 4** (exige o projeto Supabase configurado e o banco da Etapa 2 executado): cliente Supabase, cadastro/login/recuperação (PKCE), SMTP, tela do código da família, perfis, controle de papéis; desligar `previewMode`.
3. **Etapa 5**: feed, enquetes, reações, comentários, calendário, eventos, filmes + TMDB (Edge Function em JS), galeria.

## Arquivos entregues

### Etapa 3 (interface)
```text
index.html · .nojekyll · .gitignore · README.md
assets/icons/favicon.svg
css/  tokens.css · reset.css · base.css · layout.css · components.css · features/gallery.css
js/   main.js · config.js · config.example.js
      core/        routes.js · router.js · session.js · errors.js
      components/  icons.js · logo.js · navigation.js · pageHeader.js · modal.js
                   toast.js · loading.js · states.js · avatar.js · connectionBanner.js
      utils/       dom.js
      features/    shared/ (placeholderView, notFoundView, authPendingView) · dev/components.view.js
tests/ui/e2e_ui.py
docs/ARCHITECTURE.md
```

### Etapa 2 (banco)
```text
supabase/
├── README.md
├── migrations/
│   ├── 0001_core.sql
│   ├── 0002_feed.sql
│   ├── 0003_calendar.sql
│   ├── 0004_movies.sql
│   ├── 0005_pets_professionals.sql
│   ├── 0006_storage.sql
│   ├── 0007_realtime.sql
│   └── 0008_cron.sql
└── tests/
    └── rls_tests.sql
docs/
└── PROJECT_STATUS.md
```

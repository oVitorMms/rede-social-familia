1. Requisitos Funcionais (O que o sistema faz)


RF01. Autenticação e Perfis

• RF01.1: Cadastro e login com e-mail e senha (ou Magic Link) via Supabase Auth.
• RF01.2: Para evitar estranhos, o cadastro pode exigir um "Código Secreto da Família" validado antes de liberar o acesso.
• RF01.3: Edição de perfil contendo: Nome/Apelido, Foto de Avatar, Data de Nascimento (para o calendário) e Tamanho de Roupa/Calçado.

RF02. Feed Social (Posts e Enquetes)

• RF02.1: Criar postagens de texto, foto (upload para o Supabase Storage) ou link de vídeo (YouTube/Instagram/TikTok para economizar espaço gratuito).
• RF02.2: Criar enquetes dentro do feed (1 pergunta + 2 a 5 opções) onde cada usuário pode votar uma única vez e ver a porcentagem em tempo real.
• RF02.3: Interagir nas postagens com botões de Curtir e Descurtir (um usuário não pode curtir e descurtir ao mesmo tempo; clicar novamente remove o voto).
• RF02.4: Adicionar, visualizar e excluir os próprios comentários em qualquer postagem.

RF03. Calendário e Eventos

• RF03.1: Visualização mensal em grade de calendário com destaque nos dias que possuem eventos ou aniversários.
• RF03.2: Criar eventos informando: Título, Data, Hora, Local, Descrição e Categoria (ex: Churrasco, Aniversário, Viagem).
• RF03.3: Confirmação de presença (RSVP) dentro do evento com botões: Vou, Não Vou e Talvez.
• RF03.4: Lista colaborativa opcional dentro do evento (ex: "Quem leva o quê") onde o usuário adiciona um item com seu nome.

RF04. Filme do Fim de Semana

• RF04.1: Área para sugerir filmes para a rodada atual (Título, Gênero, Onde assistir e Link/Pôster opcional). Limite de 1 sugestão por pessoa por rodada.
• RF04.2: Sistema de votação onde cada membro da família vota no seu favorito da semana.
• RF04.3: Encerramento da rodada (manual por um administrador ou automático no sábado à tarde), movendo o filme vencedor para a galeria "Já Assistimos", onde todos podem dar nota de 1 a 5 estrelas.

2. Requisitos Não-Funcionais (Qualidade e Limites Técnicos)

• RNF01. Responsividade (Mobile-First): Como a família vai acessar principalmente pelo celular, o layout em CSS (Flexbox/Grid) deve priorizar telas pequenas, com barra de navegação inferior estilo app.
• RNF02. Segurança (RLS - Row Level Security): Configurar as políticas do Supabase para que apenas usuários logados leiam os dados e cada usuário só possa editar/apagar os próprios posts, comentários e eventos.
• RNF03. Otimização de Mídia (Plano Gratuito Supabase = 1GB): Comprimir imagens no front-end via JavaScript (<canvas>) antes de enviar ao Supabase Storage (ex: reduzir largura máxima para 1080px em JPEG qualidade 80%) para o espaço gratuito durar anos.
• RNF04. Arquitetura Modular (Vanilla JS): Separar o código JS por responsabilidades (supabaseClient.js, auth.js, feed.js, calendar.js, movies.js) usando ES Modules (type="module") para não virar um arquivo gigante impossível de manter.

IDEIAS
Boletim Mensal da Família: Um "jornalzinho" automático resumindo quem fez aniversário, fotos mais curtidas e campeões do mês.
58. Perfil dos Pets: Páginas exclusivas para os cachorros e gatos da família com idade, manias e fotos.
Guia de Profissionais de Confiança: Contatos de encanadores, eletricistas e mecânicos recomendados pelos parentes.
Modo "Dia de Festa": Um botão que muda o tema visual do site inteiro com confetes, música de fundo e destaque para os jogos.

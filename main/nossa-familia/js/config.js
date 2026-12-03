// =====================================================================
// config.js — configuração pública do app
//
// IMPORTANTE: tudo aqui é PÚBLICO (vai para o navegador e para o GitHub).
// Nunca coloque neste arquivo: chave SERVICE_ROLE, código da família,
// chave do TMDB ou qualquer segredo. A chave "publishable/anon" do
// Supabase é pública por natureza: quem protege os dados é a RLS.
//
// Este arquivo é versionado (o GitHub Pages precisa dele publicado).
// Veja também config.example.js.
// =====================================================================

export const config = Object.freeze({
  // Identidade: troque à vontade (nome, descrição). O logotipo está em
  // js/components/logo.js e assets/icons/favicon.svg.
  brand: {
    name: 'Nossa Família',
    description: 'Um cantinho digital só da nossa família.',
  },

  // Preencha na Etapa 4 (Supabase > Project Settings > API)
  supabase: {
    url: '',
    publishableKey: '',
  },

  // MODO PRÉ-VISUALIZAÇÃO (Etapa 3): mostra a interface sem exigir login,
  // porque a autenticação só é implementada na Etapa 4.
  // Será removido/desligado quando o login estiver pronto.
  previewMode: true,
});

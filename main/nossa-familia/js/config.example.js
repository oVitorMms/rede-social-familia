// =====================================================================
// config.example.js — modelo do config.js, SEM credenciais reais
//
// Para configurar: copie este arquivo para config.js e preencha.
// A URL e a chave "publishable" estão em
//   Supabase > Project Settings > API
// =====================================================================

export const config = Object.freeze({
  brand: {
    name: 'Nossa Família',
    description: 'Um cantinho digital só da nossa família.',
  },
  supabase: {
    url: 'https://SEU-PROJETO.supabase.co',
    publishableKey: 'SUA-CHAVE-PUBLISHABLE-OU-ANON',
  },
  previewMode: false,
});

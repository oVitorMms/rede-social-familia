// =====================================================================
// core/session.js — estado de acesso do usuário
//
// ETAPA 3: ainda não existe autenticação. Este módulo só decide se a
// interface pode ser exibida:
//   - previewMode ligado  → mostra o app (pré-visualização)
//   - previewMode desligado → mostra aviso "login ainda não implementado"
//
// ETAPA 4: será substituído pela sessão real do Supabase Auth
// (usuário, papel, membro/não-membro) mantendo esta mesma interface.
// =====================================================================
import { config } from '../config.js';

/** @returns {{status: 'preview'|'auth-not-implemented'}} */
export function getAccessState() {
  return { status: config.previewMode ? 'preview' : 'auth-not-implemented' };
}

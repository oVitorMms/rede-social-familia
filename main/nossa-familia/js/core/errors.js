// =====================================================================
// core/errors.js — tratamento central de erros
//
// Regra do projeto: o usuário NUNCA vê mensagens técnicas. O detalhe vai
// para o console (útil para você depurar); a tela mostra uma frase clara.
//
//   getErrorMessage(error)  → frase amigável em português
//   handleError(error)      → registra no console e mostra um toast
// =====================================================================
import { toast } from '../components/toast.js';

const NETWORK_PATTERN = /failed to fetch|networkerror|load failed|network request failed/i;
const GLOBAL_TOAST_INTERVAL_MS = 5000;
let lastGlobalToast = 0;

export function getErrorMessage(error) {
  const message = String(error?.message ?? error ?? '');
  const code = String(error?.code ?? '');

  if (!navigator.onLine || NETWORK_PATTERN.test(message)) {
    return 'Não foi possível conectar. Verifique sua internet e tente de novo.';
  }
  // Códigos do PostgreSQL/PostgREST (ver supabase/README.md)
  if (code === '42501' || /row-level security|permission denied/i.test(message)) {
    return 'Você não tem permissão para fazer isso.';
  }
  if (code === '23505') return 'Esse registro já existe.';
  if (code === '23514' || code === '22023') return 'Os dados enviados não são válidos.';
  if (code === '23503') return 'Esse item não está mais disponível.';
  if (error?.status === 429) return 'Muitas tentativas seguidas. Aguarde um pouco e tente de novo.';

  return 'Algo deu errado. Tente novamente.';
}

/**
 * @param {unknown} error
 * @param {{silent?: boolean, fallback?: string}} [options]
 * @returns {string} a mensagem mostrada ao usuário
 */
export function handleError(error, { silent = false, fallback } = {}) {
  console.error(error);
  const message = fallback ?? getErrorMessage(error);
  if (!silent) toast.error(message);
  return message;
}

/** Captura erros que ninguém tratou, com limite para não "metralhar" toasts. */
export function installGlobalErrorHandlers() {
  const report = (error) => {
    console.error('[erro não tratado]', error);
    const now = Date.now();
    if (now - lastGlobalToast < GLOBAL_TOAST_INTERVAL_MS) return;
    lastGlobalToast = now;
    toast.error(getErrorMessage(error));
  };

  window.addEventListener('error', (event) => {
    // Ruído inofensivo de alguns navegadores
    if (/ResizeObserver loop/i.test(event.message ?? '')) return;
    report(event.error ?? event.message);
  });

  window.addEventListener('unhandledrejection', (event) => report(event.reason));
}

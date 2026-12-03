// =====================================================================
// components/avatar.js — foto de perfil com iniciais como alternativa
//
//   avatar({ name: 'Maria Souza', src: urlDaFoto, size: 'lg' })
// Sem foto (ou se a imagem falhar), mostra as iniciais sobre uma cor
// estável derivada do nome (a mesma pessoa tem sempre a mesma cor).
// =====================================================================
import { h } from '../utils/dom.js';

const COLOR_COUNT = 8;

export function initials(name = '') {
  const words = name.trim().split(/\s+/).filter(Boolean);
  if (words.length === 0) return '?';
  const first = words[0][0];
  const last = words.length > 1 ? words[words.length - 1][0] : '';
  return (first + last).toUpperCase();
}

function colorIndex(name = '') {
  let hash = 0;
  for (const char of name) hash = (hash * 31 + char.codePointAt(0)) >>> 0;
  return hash % COLOR_COUNT;
}

/** @param {{name?: string, src?: string|null, size?: 'sm'|'md'|'lg'|'xl'}} options */
export function avatar({ name = '', src = null, size = 'md' } = {}) {
  const sizeClass = size === 'md' ? '' : ` avatar--${size}`;
  const node = h('span', {
    class: `avatar avatar--c${colorIndex(name)}${sizeClass}`,
    role: 'img',
    'aria-label': name || 'Sem nome',
  });

  const showInitials = () => node.replaceChildren(initials(name));

  if (src) {
    const img = h('img', { class: 'avatar__img', alt: '', loading: 'lazy', decoding: 'async' });
    img.addEventListener('error', showInitials, { once: true });
    img.src = src;
    node.append(img);
  } else {
    showInitials();
  }
  return node;
}

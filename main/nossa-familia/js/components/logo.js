// =====================================================================
// components/logo.js — logotipo do app (casa com coração)
//
// Para trocar o logotipo, edite o desenho abaixo (e assets/icons/favicon.svg).
// A cor do quadrado vem de "currentColor", definida pelo CSS (.brand).
// =====================================================================

const SVG_NS = 'http://www.w3.org/2000/svg';

export function logoMark({ size = 36 } = {}) {
  const svg = document.createElementNS(SVG_NS, 'svg');
  svg.setAttribute('viewBox', '0 0 32 32');
  svg.setAttribute('width', String(size));
  svg.setAttribute('height', String(size));
  svg.setAttribute('aria-hidden', 'true');
  svg.setAttribute('focusable', 'false');
  svg.innerHTML =
    '<rect width="32" height="32" rx="9" fill="currentColor"/>' +
    '<path d="M16 7.5 6.5 15.5V24a1.2 1.2 0 0 0 1.2 1.2h16.6A1.2 1.2 0 0 0 25.5 24v-8.5L16 7.5Z" fill="#fff"/>' +
    '<path d="M16 22.2s-3.4-2.1-3.4-4.5a1.9 1.9 0 0 1 3.4-1.2 1.9 1.9 0 0 1 3.4 1.2c0 2.4-3.4 4.5-3.4 4.5Z" fill="currentColor"/>';
  return svg;
}

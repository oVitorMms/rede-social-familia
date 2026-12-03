// =====================================================================
// utils/dom.js — criação segura de elementos HTML
//
// Em vez de montar HTML com strings (innerHTML), usamos h() para criar
// elementos. Textos viram nós de texto, então conteúdo digitado por
// usuários NUNCA é interpretado como HTML (protege contra XSS).
//
// Exemplo:
//   h('button', { class: 'btn', type: 'button', onclick: salvar }, 'Salvar')
// =====================================================================

// Propriedades que precisam ser atribuídas ao objeto (não ao atributo)
const PROPERTY_KEYS = new Set(['value', 'checked', 'disabled', 'selected', 'hidden']);

/**
 * Cria um elemento.
 * @param {string} tag
 * @param {Record<string, any>|null} props  class, dataset, style (objeto), onXxx, atributos
 * @param {...(Node|string|number|null|false|Array)} children
 */
export function h(tag, props = null, ...children) {
  const node = document.createElement(tag);

  if (props) {
    for (const [key, value] of Object.entries(props)) {
      if (value === null || value === undefined || value === false) continue;

      if (key === 'class') {
        node.className = value;
      } else if (key === 'dataset') {
        Object.assign(node.dataset, value);
      } else if (key === 'style') {
        // A CSP bloqueia o atributo style="..."; via objeto (CSSOM) é permitido.
        Object.assign(node.style, value);
      } else if (key.startsWith('on') && typeof value === 'function') {
        node.addEventListener(key.slice(2).toLowerCase(), value);
      } else if (PROPERTY_KEYS.has(key)) {
        node[key] = value;
      } else {
        node.setAttribute(key, value === true ? '' : String(value));
      }
    }
  }

  appendChildren(node, children);
  return node;
}

function appendChildren(parent, children) {
  for (const child of children) {
    if (child === null || child === undefined || child === false) continue;
    if (Array.isArray(child)) {
      appendChildren(parent, child);
    } else if (child instanceof Node) {
      parent.append(child);
    } else {
      parent.append(document.createTextNode(String(child)));
    }
  }
}

/** Remove todos os filhos de um elemento. */
export function clear(node) {
  node.replaceChildren();
}

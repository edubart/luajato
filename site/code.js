// Colours for the code in the pages: <pre data-lang="..."> with a language of RULES.  Comments are
// marked in the pages themselves.  Without this script the code is plain, and otherwise the same.
const RULES = {
  lua: /(?<k>\b(?:and|break|do|else|elseif|end|false|for|function|goto|if|in|local|nil|not|or|repeat|return|then|true|until|while)\b)|(?<s>"[^"]*")|(?<n>\b\d[\w.]*)|(?<f>\b\w+(?=\())/g,
  c: /(?<k>\b(?:if|else|return|lua_State)\b)|(?<s>"[^"]*")|(?<n>\b\d[\w.]*)|(?<f>\b\w+(?=\())/g,
  sh: /(?<s>https?:\S+)|(?<f>^(?:git|cd|make|gcc|\.\/lua)(?= ))|(?<n>(?<= )-\S+)/gm,
  asm: /(?<f>\b(?:[A-Z]{3,}|\w+(?=:)|(?<=jae +)loop|(?<=jne +)slower)\b)|(?<k>\b(?:movzx|mov|add|sub|cmp|jae|jne|byte)\b)|(?<r>\b(?:r[a-ds][xip]|rbp|r\d+w?|eax|[ac]l)\b)|(?<n>\b\d+\b)/g,
  values: /(?<f>\b(?:loop|exit)(?=:)|(?<=go to )loop\b)|(?<k>\b(?:slot|check|array of|address of|load|add|phi|loop if|leave if|go to)\b)|(?<r>\bv\d+\b)|(?<n>\b\d+\b)/g,
};

function colour(node, lang) {
  const text = node.data, out = document.createDocumentFragment();
  let at = 0;
  for (const m of text.matchAll(RULES[lang])) {
    const e = document.createElement("span");
    e.className = "c-" + Object.keys(m.groups).find(k => m.groups[k] !== undefined);
    e.textContent = m[0];
    out.append(text.slice(at, m.index), e);
    at = m.index + m[0].length;
  }
  out.append(text.slice(at));
  node.replaceWith(out);
}

function colourAll(root, lang) {
  const nodes = [], walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  while (walk.nextNode()) if (!walk.currentNode.parentElement.closest(".dim")) nodes.push(walk.currentNode);
  for (const n of nodes) colour(n, lang);
}

for (const pre of document.querySelectorAll("pre[data-lang]")) colourAll(pre, pre.dataset.lang);

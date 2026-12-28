// The one place for the repository's address and branch. The links in the pages work without this
// script too, with the address and branch written there.
const REPO = "https://github.com/edubart/luajato";
const BRANCH = "jit";

for (const a of document.querySelectorAll("a[data-repo]")) a.href = REPO + a.dataset.repo.replace("BRANCH", BRANCH);
for (const e of document.querySelectorAll("[data-repo-text]")) e.textContent = REPO;

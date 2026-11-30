// Coolify demo: keeps the navigations of a page in the unkernel preview
// under its /vm/<id>/<port>/ prefix (nginx adds this script to each HTML
// page: etc/nginx/http.d/coolify-demo.conf). The page's service worker
// relays only what is under that prefix, plus the page's own fetches. A
// root-relative link or form (href="/x", action="/login") would navigate to
// the unkernel page's server instead, and a form's POST body would be lost.
// So the URL of each link click, form submit and history entry is changed
// to the prefix just before the browser uses it.
(() => {
	const m = /^\/vm\/[\w-]+\/\d+(?=\/)/.exec(location.pathname);
	if (!m) return;
	const prefix = m[0];

	/** The URL under the prefix, or null when it is not on this origin or is under /vm/ already. */
	const fix = (value) => {
		try {
			const url = new URL(value, location.href);
			if (url.origin !== location.origin || url.pathname.startsWith("/vm/")) return null;
			return prefix + url.pathname + url.search + url.hash;
		} catch {
			return null;
		}
	};

	addEventListener("click", (e) => {
		const a = e.target instanceof Element ? e.target.closest("a[href]") : null;
		if (!a) return;
		const v = fix(a.getAttribute("href"));
		if (v) a.setAttribute("href", v);
	}, true);

	addEventListener("submit", (e) => {
		const form = e.target;
		if (!(form instanceof HTMLFormElement)) return;
		const by = e.submitter;
		if (by && by.hasAttribute("formaction")) {
			const v = fix(by.getAttribute("formaction"));
			if (v) by.setAttribute("formaction", v);
			return;
		}
		const v = fix(form.getAttribute("action") ?? location.href);
		if (v) form.setAttribute("action", v);
	}, true);

	for (const name of ["pushState", "replaceState"]) {
		const original = history[name];
		history[name] = function (state, title, url) {
			const v = url == null ? null : fix(String(url));
			return original.call(this, state, title, v ?? url);
		};
	}
})();

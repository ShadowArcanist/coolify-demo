// The visitor's cookies, kept in the guest (njs; etc/nginx/http.d/coolify-demo.conf).
// The unkernel page relays the preview's requests through a service worker,
// whose made-up responses cannot set browser cookies, so Coolify's session
// and CSRF cookies never reach the browser. This guest serves exactly one
// visitor (the browser tab that runs it), so nginx keeps one jar for that
// visitor: store() takes the cookies of each response, cookie() gives them
// back as the Cookie header of each request.
// njs has no destructuring: plain loops and indexes.

function cookie(r) {
	const items = ngx.shared.jar.items();
	const pairs = [];
	for (let i = 0; i < items.length; i++) pairs.push(items[i][0] + "=" + items[i][1]);
	return pairs.join("; ");
}

function store(r) {
	let all = r.headersOut["Set-Cookie"];
	if (!all) return;
	if (!Array.isArray(all)) all = [all];
	for (let i = 0; i < all.length; i++) {
		const parts = all[i].split(";");
		const eq = parts[0].indexOf("=");
		if (eq < 1) continue;
		const name = parts[0].slice(0, eq).trim();
		const value = parts[0].slice(eq + 1).trim();
		let expired = value === "" || value === "deleted";
		for (let j = 1; j < parts.length; j++) {
			const at = parts[j].indexOf("=");
			const key = (at < 0 ? parts[j] : parts[j].slice(0, at)).trim().toLowerCase();
			const val = at < 0 ? "" : parts[j].slice(at + 1).trim();
			if (key === "max-age" && Number(val) <= 0) expired = true;
			if (key === "expires" && Date.parse(val) < Date.now()) expired = true;
		}
		if (expired) ngx.shared.jar.delete(name);
		else ngx.shared.jar.set(name, value);
	}
}

export default { cookie, store };

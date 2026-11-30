// The visitor's cookies, kept in the guest (njs; etc/nginx/http.d/coolify-demo.conf).
// The unkernel page relays the preview's requests through a service worker,
// whose made-up responses cannot set browser cookies, so Coolify's session
// and CSRF cookies never reach the browser. This guest serves exactly one
// visitor (the browser tab that runs it), so nginx keeps one jar for that
// visitor: store() takes the cookies of each response, cookie() gives them
// back as the Cookie header of each request.
//
// Requests run at the same time (the page's warm-up, the preview, Livewire),
// and one that started before a login may answer after it. So a response
// changes a cookie only if the jar still has the value its request was
// sent with: a stale response cannot log the visitor out.
// njs has no destructuring: plain loops and indexes.

function parse(header) {
	const jar = {};
	const pairs = header ? header.split("; ") : [];
	for (let i = 0; i < pairs.length; i++) {
		const eq = pairs[i].indexOf("=");
		if (eq > 0) jar[pairs[i].slice(0, eq)] = pairs[i].slice(eq + 1);
	}
	return jar;
}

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
	// $jar_cookie is evaluated once per request: what this request was sent with.
	const sent = parse(r.variables.jar_cookie);
	for (let i = 0; i < all.length; i++) {
		const parts = all[i].split(";");
		const eq = parts[0].indexOf("=");
		if (eq < 1) continue;
		const name = parts[0].slice(0, eq).trim();
		const value = parts[0].slice(eq + 1).trim();
		if (sent[name] !== ngx.shared.jar.get(name)) continue; // the jar changed since: stale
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

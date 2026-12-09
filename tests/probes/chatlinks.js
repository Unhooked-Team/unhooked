// async
// Thread addresses on the messages list (no names, no text). For picking a chat to look at.
await new Promise(r => setTimeout(r, 3000));
const links = Array.from(document.querySelectorAll('a[href*="/direct/t/"]')).map(a => a.getAttribute('href'));
const rows = document.querySelectorAll('[role="listitem"], [role="button"]').length;
return JSON.stringify({ path: location.pathname, links: Array.from(new Set(links)).slice(0, 10), rows });

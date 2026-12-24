// Minimal client for the REST API and the MCP server, shared by the smoke test and the demo data.
export const API = process.env.API_URL ?? 'http://localhost:5180';

export async function http(method, path, body, token, headers = {}) {
  const res = await fetch(API + path, {
    method,
    headers: {
      ...(body !== undefined && { 'Content-Type': 'application/json' }),
      ...(token && { Authorization: `Bearer ${token}` }),
      ...headers,
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let data = text;
  try { data = text ? JSON.parse(text) : null; } catch { /* csv, html */ }
  return { status: res.status, data };
}

export async function must(method, path, body, token) {
  const r = await http(method, path, body, token);
  if (r.status >= 300) throw new Error(`${method} ${path} → ${r.status} ${JSON.stringify(r.data)}`);
  return r.data;
}

let id = 0;
export async function mcp(key, method, params) {
  const res = await fetch(`${API}/mcp`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Accept: 'application/json, text/event-stream',
      Authorization: `Bearer ${key}`,
    },
    body: JSON.stringify({ jsonrpc: '2.0', id: ++id, method, params }),
  });
  if (!res.ok) return { httpStatus: res.status };
  const text = await res.text();
  const line = text.split('\n').find((l) => l.startsWith('data:'));
  return JSON.parse(line ? line.slice(5) : text);
}

/** Calls a tool the way Claude does and returns its parsed answer. */
export async function tool(key, name, args = {}) {
  const r = await mcp(key, 'tools/call', { name, arguments: args });
  const text = r.result?.content?.[0]?.text ?? JSON.stringify(r.error ?? r);
  if (r.result?.isError || r.error) return { error: text };
  return JSON.parse(text);
}

export const day = (offset) => {
  const d = new Date();
  d.setDate(d.getDate() + offset);
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
};

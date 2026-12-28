/** Files kept in the browser's own storage for this site. The names look like addresses, but nothing is ever fetched from them. */
const shelf = () => caches.open('palier-files');
const address = (name: string) => `/kept-on-this-device/${name}`;

export const deviceFiles = {
  async read(name: string) {
    const kept = await (await shelf()).match(address(name));
    return kept ? new Uint8Array(await kept.arrayBuffer()) : null;
  },
  async write(name: string, bytes: Uint8Array) {
    await (await shelf()).put(address(name), new Response(bytes as Uint8Array<ArrayBuffer>));
  },
  async delete(name: string) {
    await (await shelf()).delete(address(name));
  },
};

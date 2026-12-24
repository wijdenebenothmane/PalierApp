// Creates the secrets a server needs. `node tools/keys.mjs` prints them as environment variables for your host.
import { generateKeyPairSync, randomBytes } from 'node:crypto';
import { pathToFileURL } from 'node:url';

export function createKeys() {
  const { publicKey, privateKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const { x, y } = publicKey.export({ format: 'jwk' }), { d } = privateKey.export({ format: 'jwk' });
  const point = Buffer.concat([Buffer.from([4]), Buffer.from(x, 'base64url'), Buffer.from(y, 'base64url')]);
  return {
    jwt: randomBytes(48).toString('base64url'),
    pushPublic: point.toString('base64url'),
    pushPrivate: d,
    job: randomBytes(24).toString('base64url'),
  };
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const k = createKeys();
  console.log(`Jwt__Key=${k.jwt}
Push__PublicKey=${k.pushPublic}
Push__PrivateKey=${k.pushPrivate}
Push__Subject=https://your-address
Jobs__Key=${k.job}`);
}

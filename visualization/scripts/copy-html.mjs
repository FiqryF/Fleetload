import { copyFile, readFile, writeFile } from 'node:fs/promises';

const bundle = new URL('../bundle/', import.meta.url);
await copyFile(new URL('../index.html', import.meta.url), new URL('index.html', bundle));

const threeLicense = await readFile(new URL('../node_modules/three/LICENSE', import.meta.url), 'utf8');
const gsap = JSON.parse(await readFile(new URL('../node_modules/gsap/package.json', import.meta.url), 'utf8'));
await writeFile(
  new URL('THIRD_PARTY_NOTICES.txt', bundle),
  'Three.js\n' + threeLicense + '\nGSAP ' + gsap.version + '\n' + gsap.license + '\n',
);

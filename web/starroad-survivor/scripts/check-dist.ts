// 배포 빌드에 디버그·치트 코드가 남지 않았는지 확인한다 (npm run build 마지막 단계).
import { fileURLToPath } from 'node:url';
import { scanDist } from './dist-scan';

const root = fileURLToPath(new URL('../dist/', import.meta.url));
const found = scanDist(root);
if (found.length) {
  for (const f of found) console.error(`[check-dist] ${f.file}: ${f.label}`);
  console.error('debug/cheat code found in production build');
  process.exit(1);
}
console.log('[check-dist] no debug/cheat markers in dist/');

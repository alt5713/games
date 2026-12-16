import { execFileSync } from 'node:child_process';

export default function setup() {
  execFileSync('node', ['playables/build.mjs', '--dry-run'], { stdio: 'inherit' });
}

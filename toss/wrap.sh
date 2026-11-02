#!/usr/bin/env bash
# Usage: toss/wrap.sh <game-dir-name> "<앱 이름(영문 kebab)>" "#색상"
# public/<game> 을 앱인토스용(.ait)으로 빌드한다. 웹 파일은 복사하지 않고 public/<game>을 직접 가리킨다.
set -euo pipefail
cd "$(dirname "$0")"
game="$1"; name="${2:-$1}"; color="${3:-#3182F6}"
mkdir -p "$game"
cat > "$game/apps-in-toss.config.ts" <<EOC
import { defineConfig } from '@apps-in-toss/web-framework/config';

export default defineConfig({
  appName: '$name',
  brand: { primaryColor: '$color' },
  permissions: [],
  webBundleDir: '../../public/$game',
});
EOC
cat > "$game/package.json" <<EOP
{
  "name": "$name-toss",
  "version": "0.1.0",
  "private": true,
  "type": "module",
  "scripts": { "build": "ait build" },
  "dependencies": { "@apps-in-toss/web-framework": "^3.9.0" }
}
EOP
(cd "$game" && npm i --silent && npx ait build)

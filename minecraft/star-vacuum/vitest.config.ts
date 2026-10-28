import { fileURLToPath } from "node:url";
import { defineConfig } from "vitest/config";

const fake = (f: string) => fileURLToPath(new URL(`./tests/fake/${f}`, import.meta.url));

export default defineConfig({
  test: { include: ["tests/**/*.test.ts"], environment: "node" },
  define: { __DEV__: "true" },
  // Scripts run against a fake game in Node (see tests/fake/).
  resolve: {
    alias: {
      "@minecraft/server-ui": fake("ui.ts"),
      "@minecraft/server": fake("server.ts"),
    },
  },
});

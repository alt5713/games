import js from "@eslint/js";
import tseslint from "typescript-eslint";
import prettier from "eslint-config-prettier";

export default tseslint.config(
  { ignores: ["node_modules/", "dist/", "build/", "build-dev/", "packs/"] },
  js.configs.recommended,
  ...tseslint.configs.recommended,
  {
    files: ["scripts/**/*.mjs"],
    languageOptions: {
      globals: { console: "readonly", process: "readonly", Buffer: "readonly" },
    },
  },
  {
    files: ["src/core/**/*.ts"],
    rules: {
      // core must stay pure: no game API imports, so it can be unit-tested in Node.
      "no-restricted-imports": ["error", { patterns: ["@minecraft/*"] }],
    },
  },
  prettier,
);

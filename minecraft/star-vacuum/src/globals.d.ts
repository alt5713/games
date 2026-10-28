// The Bedrock script runtime provides a console global (output goes to the content log).
declare const console: {
  log(...args: unknown[]): void;
  warn(...args: unknown[]): void;
  error(...args: unknown[]): void;
};

/** True only in dev builds (`npm run build:dev`) and tests; release builds compile it to false. */
declare const __DEV__: boolean;

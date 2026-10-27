// The Bedrock script runtime provides a console global (output goes to the content log).
declare const console: {
  log(...args: unknown[]): void;
  warn(...args: unknown[]): void;
  error(...args: unknown[]): void;
};

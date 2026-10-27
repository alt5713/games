import type { App } from '../../src/app';

declare global {
  interface Window {
    __app?: App;
  }
}
export {};

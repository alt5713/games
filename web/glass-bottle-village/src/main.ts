import './ui/style.css';
import { App } from './ui/app';
import { createInitialState } from './core/state';

const root = document.getElementById('app')!;
const app = new App(root, createInitialState(Date.now()));
(window as unknown as { __gbv?: App }).__gbv = app;

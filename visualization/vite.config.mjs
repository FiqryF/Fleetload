import { defineConfig } from 'vite';

export default defineConfig({
  build: {
    outDir: 'bundle',
    lib: { entry: 'src/main.ts', name: 'FleetLoadViewer', formats: ['iife'], fileName: () => 'viewer.js' },
  },
});

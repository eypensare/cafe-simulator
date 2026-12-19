import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';
import { VitePWA } from 'vite-plugin-pwa';

export default defineConfig({
  base: '/cafe-simulator/',
  plugins: [
    react(),
    tailwindcss(),
    VitePWA({
      registerType: 'autoUpdate',
      includeAssets: ['icon.svg'],
      manifest: {
        name: 'Cafe Simulator (by nyxlabs)',
        short_name: 'Cafe Simulator',
        description: 'Cafe Simulator by nyxlabs — Online Kafe, Döviz/Emtia Borsası & Mahkeme Ekosistemi',
        lang: 'tr',
        start_url: '/cafe-simulator/',
        scope: '/cafe-simulator/',
        display: 'standalone',
        orientation: 'any',
        background_color: '#101218',
        theme_color: '#101218',
        icons: [
          {
            src: '/cafe-simulator/icon.svg',
            sizes: 'any',
            type: 'image/svg+xml',
            purpose: 'any maskable',
          },
        ],
      },
    }),
  ],
});

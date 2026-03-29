import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';

// https://vitejs.dev/config/
export default defineConfig({
  plugins: [
    react(),
    tailwindcss(),
  ],
  server: {
    port: Number(process.env.PORT) || 3000,
    host: true, // Listen on all addresses, including LAN and public IPs
    strictPort: false, // try next available port if current is taken
  },
  preview: {
    port: Number(process.env.PORT) || 4000,
    host: true,
  },
  build: {
    outDir: 'dist',
    sourcemap: false,
    minify: 'esbuild',
    rollupOptions: {
      output: {
        manualChunks: {
          vendor: ['react', 'react-dom'],
          icons: ['lucide-react'],
          animations: ['gsap', 'motion'],
        },
      },
    },
  },
});

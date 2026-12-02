import { defineConfig } from "vite"

export default defineConfig({
  publicDir: false,
  build: {
    outDir: "public/assets",
    emptyOutDir: true,
    rollupOptions: {
      input: "frontend/main.tsx",
      output: {
        entryFileNames: "readout.js",
        manualChunks(id) {
          if (id.includes("/node_modules/zrender/")) return "chart-renderer"
          if (id.includes("/node_modules/echarts/")) return "charts"
        },
        assetFileNames: (asset) =>
          asset.names.some((name) => name.endsWith(".css")) ? "readout.css" : "[name]-[hash][extname]",
      },
    },
  },
})

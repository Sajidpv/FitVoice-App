{{flutter_js}}
{{flutter_build_config}}

// The database is needed before the first screen. Fetching it now, beside the
// app rather than after it, saves a wait.
for (const file of ['sqlite3.wasm', 'drift_worker.js']) {
  fetch(file + '?v=__FILES_VERSION__').catch(() => {});
}

_flutter.loader.load({
  config: { canvasKitBaseUrl: '__RENDERER__/' },
  onEntrypointLoaded: async (initializer) => {
    try {
      const app = await initializer.initializeEngine();
      await app.runApp();
    } catch (error) {
      console.error(error);
      window.fitvoiceFailed();
    }
  },
}).catch(() => window.fitvoiceFailed());

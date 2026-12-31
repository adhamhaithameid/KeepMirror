import adapter from "@sveltejs/adapter-static";
import { sveltekit } from "@sveltejs/kit/vite";
import { defineConfig } from "vite";

export default defineConfig({
  plugins: [
    sveltekit({
      adapter: adapter(),
      // SvelteKit writes the policy into each page, with a hash for its own start script.
      csp: {
        mode: "hash",
        directives: {
          "default-src": ["self"],
          "style-src": ["self", "unsafe-inline"],
          "script-src": ["self"],
          "connect-src": ["self", "https://api.github.com"],
          "img-src": ["self", "data:"],
          "media-src": ["self", "blob:"],
          "base-uri": ["none"],
        },
      },
      prerender: {
        // Repodeck builds /links/ after this build.
        handleHttpError: ({ path, message }) => {
          if (path.startsWith("/links")) return;
          throw new Error(message);
        },
      },
    }),
  ],
});

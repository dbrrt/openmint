import { defineConfig } from 'astro/config';

// SITE_URL is the public address. Without it the page has no canonical link.
export default defineConfig({
  site: process.env.SITE_URL || undefined,
});

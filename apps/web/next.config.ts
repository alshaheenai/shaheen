import type { NextConfig } from "next";
import path from "path";

const nextConfig: NextConfig = {
  // Self-contained server bundle for the Docker production image (Phase 10).
  output: "standalone",
  // Pin the workspace root to the monorepo (avoids picking up a stray
  // lockfile in the home directory). Also where standalone traces from.
  outputFileTracingRoot: path.resolve(__dirname, "..", ".."),
  turbopack: {
    root: path.resolve(__dirname, "..", ".."),
  },
};

export default nextConfig;

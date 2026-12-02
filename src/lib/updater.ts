import { $ } from "bun";
import { renameSync, rmSync } from "node:fs";
import { join, basename, dirname } from "node:path";
import { readConfig, getLastCheckTime, setLastCheckTime } from "./config.js";
import pkg from "../../package.json" with { type: "json" };

const REPO = "brady-zip/pipeline";
const ONE_HOUR_MS = 60 * 60 * 1000;

export function getAssetName(
  platform: NodeJS.Platform = process.platform,
  arch: string = process.arch,
): string | null {
  if (platform === "darwin" && arch === "arm64") {
    return "pipeline-darwin-arm64";
  }
  if (platform === "linux" && arch === "x64") {
    return "pipeline-linux-x64";
  }
  if (platform === "linux" && arch === "arm64") {
    return "pipeline-linux-arm64";
  }
  return null;
}

export async function checkForUpdates(): Promise<void> {
  let tmpPath: string | null = null;

  try {
    // Only self-update the installed standalone binary. When running from source
    // (e.g. `bun run src/index.ts`), process.execPath is the interpreter, and
    // replacing it would clobber the user's bun/node install.
    const exe = basename(process.execPath);
    if (exe === "bun" || exe === "node") return;

    const assetName = getAssetName();
    if (!assetName) return;

    const config = readConfig();
    if (!config.autoUpdate) return;

    const lastCheck = getLastCheckTime();
    if (Date.now() - lastCheck < ONE_HOUR_MS) return;

    setLastCheckTime();

    const targetVersion = config.pinnedVersion || (await getLatestVersion());
    if (!targetVersion) return;

    const currentVersion = pkg.version;
    if (normalizeVersion(targetVersion) === normalizeVersion(currentVersion))
      return;

    tmpPath = join(
      dirname(process.execPath),
      `.pipeline-update-${process.pid}-${Date.now()}`,
    );
    const tag = targetVersion.startsWith("v")
      ? targetVersion
      : `v${targetVersion}`;

    await $`gh release download ${tag} --repo ${REPO} --pattern ${assetName} --output ${tmpPath}`.quiet();
    await $`chmod +x ${tmpPath}`.quiet();

    renameSync(tmpPath, process.execPath);
    tmpPath = null;

    console.log(
      `pipeline updated: v${currentVersion} → ${tag} (takes effect next run)`,
    );
  } catch {
    if (tmpPath) {
      try {
        rmSync(tmpPath, { force: true });
      } catch {
        // ignore cleanup failure
      }
    }
    // best-effort — silent failure
  }
}

async function getLatestVersion(): Promise<string | null> {
  try {
    const tag =
      await $`gh api repos/${REPO}/releases/latest --jq '.tag_name'`.text();
    return tag.trim() || null;
  } catch {
    return null;
  }
}

function normalizeVersion(v: string): string {
  return v.replace(/^v/, "");
}

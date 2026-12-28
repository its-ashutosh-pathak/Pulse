export interface ReleaseAsset {
  name: string;
  browser_download_url: string;
  size: number;
  download_count: number;
}

export interface GitHubRelease {
  id: number;
  tag_name: string;
  name: string;
  body: string;
  published_at: string;
  html_url: string;
  assets: ReleaseAsset[];
}

export interface PulseReleaseSummary {
  stars: number;
  latestTag: string;
  apkUrl: string;
  exeUrl: string;
  releasePageUrl: string;
  releases: GitHubRelease[];
}

const REPO = "its-ashutosh-pathak/Pulse";
const FALLBACK_URL = `https://github.com/${REPO}/releases/latest`;

export async function getPulseGitHubData(): Promise<PulseReleaseSummary> {
  let stars = 7;
  let releases: GitHubRelease[] = [];

  try {
    const [repoRes, relRes] = await Promise.all([
      fetch(`https://api.github.com/repos/${REPO}`, {
        next: { revalidate: 300 },
        headers: { Accept: "application/vnd.github+json" },
      }),
      fetch(`https://api.github.com/repos/${REPO}/releases?per_page=10`, {
        next: { revalidate: 300 },
        headers: { Accept: "application/vnd.github+json" },
      }),
    ]);

    if (repoRes.ok) {
      const repoJson = await repoRes.json();
      if (typeof repoJson.stargazers_count === "number") {
        stars = repoJson.stargazers_count;
      }
    }

    if (relRes.ok) {
      const relJson = await relRes.json();
      if (Array.isArray(relJson)) {
        releases = relJson;
      }
    }
  } catch {
    // Graceful fallback if GitHub API rate-limits during build
  }

  const latest = releases[0];
  const assets = latest?.assets ?? [];
  const apk = assets.find((a) => a.name.toLowerCase().endsWith(".apk"));
  const exe = assets.find((a) => a.name.toLowerCase().endsWith(".exe"));

  return {
    stars,
    latestTag: latest?.tag_name ?? "Latest",
    apkUrl: apk?.browser_download_url ?? FALLBACK_URL,
    exeUrl: exe?.browser_download_url ?? FALLBACK_URL,
    releasePageUrl: latest?.html_url ?? FALLBACK_URL,
    releases,
  };
}

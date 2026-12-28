import type { Metadata } from "next";
import { Download, Tag } from "lucide-react";
import { getPulseGitHubData } from "@/lib/github";

export const metadata: Metadata = {
  title: "Changelog — Pulse Music Player",
  description: "Auto-updated release history and downloads for Pulse.",
};

export default async function ChangelogPage() {
  const gh = await getPulseGitHubData();

  return (
    <main className="mx-auto max-w-4xl px-6 py-14">
      <div className="mb-10 text-center">
        <h1 className="mb-3 text-4xl font-extrabold tracking-tight">
          Pulse <span className="pulse-grad-text">Changelog</span>
        </h1>
        <p className="text-sm text-white/65">
          Automatically synced with GitHub Releases. Every release includes Android APK &amp;
          Windows builds.
        </p>
      </div>

      <div className="space-y-5">
        {gh.releases.length === 0 ? (
          <div className="glass-card rounded-3xl p-8 text-center text-sm text-white/65">
            Unable to load releases right now.{" "}
            <a
              href="https://github.com/its-ashutosh-pathak/Pulse/releases"
              target="_blank"
              rel="noopener noreferrer"
              className="text-pulseSoft underline"
            >
              View releases on GitHub →
            </a>
          </div>
        ) : (
          gh.releases.map((rel) => (
            <article key={rel.id} className="glass-card rounded-3xl p-6">
              <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
                <div className="flex items-center gap-2.5">
                  <span className="inline-flex items-center gap-1.5 rounded-full border border-pulseSoft/35 bg-pulseViolet/20 px-3 py-1 text-xs font-bold text-pulseSoft">
                    <Tag className="h-3 w-3" />
                    {rel.tag_name}
                  </span>
                  <h2 className="text-lg font-bold text-white">{rel.name || rel.tag_name}</h2>
                </div>
                <span className="text-xs text-white/45">
                  {new Date(rel.published_at).toLocaleDateString("en-US", {
                    year: "numeric",
                    month: "short",
                    day: "numeric",
                  })}
                </span>
              </div>

              {rel.body && (
                <pre className="mb-4 whitespace-pre-wrap font-sans text-sm leading-relaxed text-white/70">
                  {rel.body}
                </pre>
              )}

              <div className="flex flex-wrap gap-2">
                {rel.assets.map((asset) => (
                  <a
                    key={asset.name}
                    href={asset.browser_download_url}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="inline-flex items-center gap-1.5 rounded-xl border border-white/15 bg-white/5 px-3.5 py-2 text-xs font-semibold text-white transition hover:bg-white/10"
                  >
                    <Download className="h-3.5 w-3.5 text-pulseSoft" />
                    {asset.name}
                  </a>
                ))}
              </div>
            </article>
          ))
        )}
      </div>
    </main>
  );
}

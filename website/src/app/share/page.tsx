"use client";

import { useEffect, useState } from "react";
import { Check, Copy, Share2 } from "lucide-react";

const LATEST_RELEASE_URL = "https://github.com/its-ashutosh-pathak/Pulse/releases/latest";

const WHY_CHOOSE_ITEMS = [
  "100M+ Songs & Unlimited Streaming",
  "No Ads & Zero Paywalls",
  "Offline Caching (with Cover Art & Lyrics)",
  "Import Playlists from Spotify & YouTube Music",
  "3D-Flip Blended Synced Lyrics",
  "Built-in 10-Band Equalizer & DJ Crossfade",
  "Rust Audio Recognition",
  "Instant Session Resume",
  "Sleep Timer & Voice Search",
  "Background Playback & Lock-Screen Controls",
  "Modern Material You & OLED UI (Android & Windows)",
  "30 Languages & Privacy-Focused Experience",
];

const SHARE_TEXT = `Tired of music apps locking basic features behind a premium subscription?

Try Pulse Now!

Why Choose Pulse?

${WHY_CHOOSE_ITEMS.map((item) => `✅ ${item}`).join("\n")}

Music should be accessible to everyone, not locked behind a monthly paywall. Experience your music the way it was meant to be heard.

👇 Download Pulse today 👇
${LATEST_RELEASE_URL}`;

const SHARE_DATA = {
  title: "Pulse — Open-Source Music Player",
  text: SHARE_TEXT,
  url: LATEST_RELEASE_URL,
};

export default function SharePage() {
  const [status, setStatus] = useState("");
  const [copied, setCopied] = useState(false);

  const triggerShare = async () => {
    const siteUrl =
      typeof window !== "undefined" ? window.location.origin : "";
    const sharePayload = {
      title: SHARE_DATA.title,
      text: siteUrl ? `${SHARE_TEXT}\n\n🌐 Official Website` : SHARE_TEXT,
      url: siteUrl || LATEST_RELEASE_URL,
    };

    if (typeof navigator !== "undefined" && navigator.share) {
      try {
        await navigator.share(sharePayload);
        setStatus("Thanks for sharing Pulse!");
      } catch (err) {
        if ((err as Error)?.name !== "AbortError") {
          setStatus("Tap Copy Link below to share.");
        }
      }
    } else {
      await copyLink();
    }
  };

  const copyLink = async () => {
    try {
      await navigator.clipboard.writeText(LATEST_RELEASE_URL);
      setCopied(true);
      setStatus("Latest release link copied!");
      setTimeout(() => setCopied(false), 2500);
    } catch {
      setStatus(LATEST_RELEASE_URL);
    }
  };

  useEffect(() => {
    if (
      typeof navigator !== "undefined" &&
      "share" in navigator &&
      /Android|iPhone|iPad/i.test(navigator.userAgent)
    ) {
      const timer = setTimeout(() => {
        triggerShare();
      }, 350);
      return () => clearTimeout(timer);
    }
  }, []);

  return (
    <main className="mx-auto flex min-h-[75vh] max-w-lg items-center justify-center px-6 py-12">
      <div className="glass-card w-full overflow-hidden rounded-3xl shadow-[0_24px_80px_rgba(0,0,0,0.7)]">
        <img
          src="https://raw.githubusercontent.com/its-ashutosh-pathak/Pulse/main/assets/PULSE.png"
          alt="Pulse Banner"
          className="w-full"
        />
        <div className="p-6 sm:p-7">
          <h1 className="mb-2 text-center text-2xl font-extrabold">
            Share <span className="pulse-grad-text">Pulse</span> with Friends 🎧
          </h1>
          <p className="mb-4 text-center text-sm text-white/70">
            Tired of music apps locking basic features behind a premium subscription?{" "}
            <strong className="text-white">Try Pulse Now!</strong>
          </p>

          <div className="mb-5 rounded-2xl border border-white/10 bg-white/[0.03] p-4 text-left text-xs leading-relaxed text-white/80 sm:text-sm">
            <div className="mb-2 font-bold text-white">Why Choose Pulse?</div>
            <ul className="space-y-1">
              {WHY_CHOOSE_ITEMS.map((item) => (
                <li key={item}>✅ {item}</li>
              ))}
            </ul>
            <p className="mt-3 text-xs text-white/65">
              Music should be accessible to everyone, not locked behind a monthly paywall.
              Experience your music the way it was meant to be heard.
            </p>
          </div>

          <div className="space-y-2.5">
            <button
              type="button"
              onClick={triggerShare}
              className="pulse-grad-bg flex w-full items-center justify-center gap-2 rounded-xl px-4 py-3.5 text-sm font-bold text-white transition hover:brightness-110 active:scale-[0.98]"
            >
              <Share2 className="h-4 w-4" />
              Open Share Menu
            </button>

            <button
              type="button"
              onClick={copyLink}
              className="flex w-full items-center justify-center gap-2 rounded-xl border border-white/15 bg-white/5 px-4 py-3.5 text-sm font-bold text-white transition hover:bg-white/10"
            >
              {copied ? <Check className="h-4 w-4 text-emerald-400" /> : <Copy className="h-4 w-4" />}
              {copied ? "Copied!" : "Copy Download Link"}
            </button>
          </div>

          <div className="mt-3 min-h-[18px] text-center text-xs text-pulseSoft">{status}</div>
        </div>
      </div>
    </main>
  );
}

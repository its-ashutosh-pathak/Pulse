import type { Metadata } from "next";
import Link from "next/link";
import {
  BarChart3,
  BellRing,
  CheckCircle2,
  Disc3,
  Download,
  Globe,
  HardDriveDownload,
  ListMusic,
  Mic,
  Mic2,
  Palette,
  PlayCircle,
  Radio,
  SlidersHorizontal,
  Sparkles,
  Timer,
  Trophy,
  Zap,
} from "lucide-react";
import { getPulseGitHubData } from "@/lib/github";
import { getSiteUrl } from "@/lib/site";
import { HeroPhoneFan } from "@/components/HeroPhoneFan";
import { ScreenshotShowcase } from "@/components/ScreenshotShowcase";

const LATEST_RELEASE_URL = "https://github.com/its-ashutosh-pathak/Pulse/releases/latest";

const OBTAINIUM_URL =
  "https://apps.obtainium.imranr.dev/redirect?r=obtainium://app/%7B%22id%22%3A%22com.ashutosh.pulse%22%2C%22url%22%3A%22https%3A%2F%2Fgithub.com%2Fits-ashutosh-pathak%2FPulse%22%2C%22author%22%3A%22its-ashutosh-pathak%22%2C%22name%22%3A%22Pulse%22%7D";

export const metadata: Metadata = {
  alternates: {
    canonical: "/",
  },
};

interface FeatureItem {
  title: string;
  description: string;
  icon: React.ReactNode;
  href?: string;
}

const FEATURE_ROWS: FeatureItem[][] = [
  [
    {
      title: "Offline Caching",
      description:
        "Cache tracks and playlists locally with square cover art and lyrics to listen anywhere without internet.",
      icon: <HardDriveDownload className="h-5 w-5" />,
    },
    {
      title: "Import Playlists",
      description:
        "Bring your existing playlists straight from Spotify and YouTube Music into Pulse in seconds.",
      icon: <ListMusic className="h-5 w-5" />,
    },
    {
      title: "3D-Flip Blended Synced Lyrics",
      description:
        "Interactive 3D cover flip that dissolves into blurred album art with distance-faded lines and tap-to-seek.",
      icon: <Mic2 className="h-5 w-5" />,
    },
  ],
  [
    {
      title: "10-Band EQ & Crossfade",
      description:
        "Fine-tune your audio with 10-band equalizer presets, preamp control, and seamless DJ-style crossfade.",
      icon: <SlidersHorizontal className="h-5 w-5" />,
    },
    {
      title: "Rust Audio Recognition",
      description:
        "Identify songs playing around you in seconds via native Rust FFI and microphone fingerprinting.",
      icon: <Radio className="h-5 w-5" />,
    },
  ],
  [
    {
      title: "Instant Session Resume",
      description:
        "Close Pulse anytime — reopen to your exact song, exact timestamp, and exact FIFO queue.",
      icon: <Zap className="h-5 w-5" />,
    },
    {
      title: "Modern Material You & OLED UI",
      description:
        "Adaptive dynamic colors and frosted dark glassmorphism across Android mobile and Windows desktop.",
      icon: <Palette className="h-5 w-5" />,
    },
    {
      title: "30 Languages",
      description:
        "Localized by the community into 30 languages so Pulse feels native everywhere.",
      icon: <Globe className="h-5 w-5" />,
    },
  ],
  [
    {
      title: "Sleep Timer",
      description:
        "Set a countdown timer to automatically pause playback when you fall asleep.",
      icon: <Timer className="h-5 w-5" />,
    },
    {
      title: "Voice Search",
      description:
        "Search songs hands-free using built-in speech-to-text right from the search bar.",
      icon: <Mic className="h-5 w-5" />,
    },
  ],
  [
    {
      title: "Listening Stats & Custom Profile",
      description:
        "Track your total listening time, customize your display name, and pick from built-in avatars.",
      icon: <BarChart3 className="h-5 w-5" />,
    },
    {
      title: "Background & Lock-Screen Controls",
      description:
        "Seamless background playback with system media notifications, lock-screen controls, and wakelock support.",
      icon: <PlayCircle className="h-5 w-5" />,
    },
    {
      title: "Artist & Playlist Pages",
      description:
        "Explore dedicated artist discographies, personalized home picks, and custom playlist management.",
      icon: <Disc3 className="h-5 w-5" />,
    },
  ],
  [
    {
      title: "Announcements & In-App Support",
      description:
        "Stay updated with release announcements and send bug reports or feature requests via the Profile bell icon.",
      icon: <BellRing className="h-5 w-5" />,
    },
    {
      title: "Founding Listeners Hall of Fame",
      description:
        "Celebrating our Top 25 earliest supporters with exclusive upcoming VIP perks.",
      icon: <Trophy className="h-5 w-5" />,
      href: "/hall-of-fame",
    },
  ],
];

export default async function HomePage() {
  const gh = await getPulseGitHubData();
  const siteUrl = getSiteUrl();

  const jsonLd = {
    "@context": "https://schema.org",
    "@type": "SoftwareApplication",
    name: "Pulse Music",
    applicationCategory: "MultimediaApplication",
    operatingSystem: "Android, Windows",
    url: siteUrl,
    downloadUrl: LATEST_RELEASE_URL,
    softwareVersion: gh.latestTag,
    license: "https://github.com/its-ashutosh-pathak/Pulse/blob/main/LICENSE",
    author: {
      "@type": "Person",
      name: "Ashutosh Pathak",
      url: "https://github.com/its-ashutosh-pathak",
    },
    offers: {
      "@type": "Offer",
      price: "0",
      priceCurrency: "USD",
    },
    description:
      "Free, ad-free, open-source Flutter & Rust music player with 3D-flip synced lyrics, 10-band EQ, DJ crossfade, offline caching, and audio recognition.",
    image: `${siteUrl}/banner.png`,
  };

  return (
    <main className="mx-auto max-w-6xl px-6">
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: JSON.stringify(jsonLd) }}
      />
      {/* Hero */}
      <section className="grid grid-cols-1 items-center gap-10 py-14 lg:grid-cols-12 lg:py-20">
        <div className="text-center lg:col-span-6 lg:text-left">
          <div className="mb-5 inline-flex items-center gap-2 rounded-full border border-pulseSoft/35 bg-pulseViolet/15 px-3.5 py-1.5 text-xs font-bold tracking-wide text-pulseSoft">
            <span className="h-2 w-2 rounded-full bg-pulseOrchid shadow-[0_0_12px_#D01CFF]" />
            <span>Open Source • Android &amp; Windows</span>
          </div>

          <h1 className="mb-5 text-4xl font-extrabold leading-[1.06] tracking-tight sm:text-5xl lg:text-6xl">
            Pulse — Open-Source Music Player That Feels{" "}
            <span className="pulse-grad-text">alive.</span>
          </h1>

          <p className="mx-auto mb-8 max-w-xl text-base leading-relaxed text-white/65 sm:text-lg lg:mx-0">
            An open-source Flutter music player built with OLED glassmorphism — featuring 3D-flip
            synced lyrics, squiggly wave seekbar, custom DJ crossfade, 10-band EQ, Rust audio
            recognition, offline caching &amp; instant session resume.
          </p>

          <div className="mb-5 flex flex-wrap justify-center gap-3 lg:justify-start">
            <a
              href={LATEST_RELEASE_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="pulse-grad-bg inline-flex items-center gap-2 rounded-2xl px-6 py-3.5 text-sm font-bold text-white shadow-[0_10px_30px_rgba(208,28,255,0.28)] transition hover:brightness-110"
            >
              <Download className="h-4 w-4" />
              Download APK
            </a>
            <a
              href={LATEST_RELEASE_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="inline-flex items-center gap-2 rounded-2xl border border-white/15 bg-white/5 px-5 py-3.5 text-sm font-bold text-white transition hover:bg-white/10"
            >
              Download EXE
            </a>
            <a
              href={OBTAINIUM_URL}
              className="inline-flex items-center gap-2 rounded-2xl border border-white/15 bg-white/5 px-5 py-3.5 text-sm font-bold text-white transition hover:bg-white/10"
            >
              Install with Obtainium
            </a>
          </div>

          <div className="flex flex-wrap items-center justify-center gap-x-5 gap-y-2 text-xs font-medium text-white/60 lg:justify-start">
            <span>GPL-3.0</span>
            <span className="inline-flex items-center gap-1">
              <Globe className="h-3.5 w-3.5 text-pulseSoft" /> 30 Languages
            </span>
            <Link
              href="/hall-of-fame"
              className="inline-flex items-center gap-1 text-pulseSoft hover:underline"
            >
              <Trophy className="h-3.5 w-3.5" /> Founding Listeners Hall of Fame →
            </Link>
          </div>
        </div>

        <div className="flex justify-center lg:col-span-6">
          <HeroPhoneFan />
        </div>
      </section>

      {/* Asymmetrical Staggered Features */}
      <section id="features" className="py-12">
        <div className="mx-auto mb-10 max-w-2xl text-center">
          <div className="mb-4 inline-flex items-center gap-2 rounded-full border border-pulseSoft/35 bg-pulseViolet/20 px-4 py-1.5 text-xs font-bold tracking-wider text-pulseSoft">
            <Sparkles className="h-3.5 w-3.5" />
            FEATURES
          </div>
          <h2 className="mb-3 text-4xl font-extrabold tracking-tight sm:text-5xl">
            Pulse <span className="pulse-grad-text">Features</span>
          </h2>
          <p className="text-sm text-white/65 sm:text-base">
            Every detail — from dual-player crossfade DSP to instant session resume — crafted in
            Flutter &amp; Rust.
          </p>
        </div>

        {/* Outside Highlights (non-duplicated promises) */}
        <div className="mb-8 flex flex-wrap justify-center gap-2">
          {[
            "100M+ Songs",
            "Unlimited Streaming",
            "No Ads",
            "Zero Paywalls",
            "Open Source (GPL-3.0)",
            "Android & Windows",
          ].map((item) => (
            <span
              key={item}
              className="glass-card inline-flex items-center gap-1.5 rounded-full px-3.5 py-1.5 text-xs font-semibold text-white/85"
            >
              <CheckCircle2 className="h-3.5 w-3.5 text-pulseOrchid" />
              {item}
            </span>
          ))}
        </div>

        <div className="glass-card rounded-[32px] p-7 sm:p-10">

          <div className="space-y-4">
            {FEATURE_ROWS.map((row, rowIdx) => (
              <div
                key={rowIdx}
                className="flex flex-wrap justify-center gap-4"
              >
                {row.map((feature) => {
                  const content = (
                    <div className="flex h-full items-start gap-4 rounded-2xl border border-white/[0.07] bg-white/[0.03] p-5">
                      <div className="grid h-11 w-11 shrink-0 place-items-center rounded-full border border-pulseSoft/30 bg-pulseViolet/20 text-pulseSoft">
                        {feature.icon}
                      </div>
                      <div>
                        <h3 className="mb-1 text-base font-bold text-white">{feature.title}</h3>
                        <p className="text-sm leading-relaxed text-white/65">
                          {feature.description}
                        </p>
                      </div>
                    </div>
                  );

                  return (
                    <div
                      key={feature.title}
                      className="w-full md:w-[calc(50%-0.5rem)] lg:w-[calc(33.333%-0.75rem)]"
                    >
                      {feature.href ? (
                        <Link href={feature.href} className="block h-full">
                          {content}
                        </Link>
                      ) : (
                        content
                      )}
                    </div>
                  );
                })}
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* Screenshots */}
      <section id="screenshots" className="py-14">
        <div className="mx-auto mb-8 max-w-2xl text-center">
          <h2 className="mb-3 text-3xl font-extrabold tracking-tight sm:text-4xl">
            Designed for <span className="pulse-grad-text">OLED &amp; Desktop</span>
          </h2>
          <p className="text-sm text-white/65 sm:text-base">
            One unified dark glassmorphic experience across Android mobile and Windows desktop.
          </p>
        </div>
        <ScreenshotShowcase />
      </section>

      {/* Why Pulse — Long-tail SEO & Overview */}
      <section className="py-10">
        <div className="glass-card rounded-[32px] p-7 sm:p-10">
          <div className="mx-auto mb-8 max-w-2xl text-center">
            <h2 className="mb-2 text-2xl font-extrabold tracking-tight sm:text-3xl">
              Why Choose <span className="pulse-grad-text">Pulse Music</span>?
            </h2>
            <p className="text-sm text-white/65">
              A free, ad-free music streaming and offline player built for listeners on Android and
              Windows.
            </p>
          </div>
          <div className="grid grid-cols-1 gap-6 text-sm leading-relaxed text-white/70 md:grid-cols-3">
            <div>
              <h3 className="mb-1.5 font-bold text-white">Ad-Free Open-Source Streaming</h3>
              <p>
                No audio ads, no banner clutter, and no monthly paywalls. Pulse is licensed under
                GPL-3.0 so anyone can inspect the source code on GitHub.
              </p>
            </div>
            <div>
              <h3 className="mb-1.5 font-bold text-white">Synced Lyrics &amp; Offline Caching</h3>
              <p>
                Cache tracks and playlists locally with square cover art and 3D-flip synced lyrics
                for uninterrupted listening without an internet connection.
              </p>
            </div>
            <div>
              <h3 className="mb-1.5 font-bold text-white">Easy Playlist Migration</h3>
              <p>
                Import your existing playlists from Spotify and YouTube Music in seconds, customize
                sound with the 10-band equalizer, and resume sessions instantly.
              </p>
            </div>
          </div>
        </div>
      </section>
    </main>
  );
}

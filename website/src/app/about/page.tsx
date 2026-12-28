import type { Metadata } from "next";
import Link from "next/link";
import { Heart, Sparkles } from "lucide-react";
import { FaqAccordion } from "@/components/FaqAccordion";

export const metadata: Metadata = {
  title: "About Pulse — Open-Source Music Player",
  description:
    "About Pulse, a personal open-source Flutter & Rust music player created by Ashutosh Pathak.",
  alternates: {
    canonical: "/about",
  },
};

const OBTAINIUM_URL =
  "https://apps.obtainium.imranr.dev/redirect?r=obtainium://app/%7B%22id%22%3A%22com.ashutosh.pulse%22%2C%22url%22%3A%22https%3A%2F%2Fgithub.com%2Fits-ashutosh-pathak%2FPulse%22%2C%22author%22%3A%22its-ashutosh-pathak%22%2C%22name%22%3A%22Pulse%22%7D";

export default function AboutPage() {
  const faqJsonLd = {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    mainEntity: [
      {
        "@type": "Question",
        name: "Is Pulse really free?",
        acceptedAnswer: {
          "@type": "Answer",
          text: "Yes. Pulse is free and open source under the GPL-3.0 license. There are no subscriptions, in-app purchases, or advertisements inside the app.",
        },
      },
      {
        "@type": "Question",
        name: "Which platforms are supported?",
        acceptedAnswer: {
          "@type": "Answer",
          text: "Pulse is available for Android (APK) and Windows (EXE) via GitHub Releases and Obtainium.",
        },
      },
      {
        "@type": "Question",
        name: "Can I listen offline?",
        acceptedAnswer: {
          "@type": "Answer",
          text: "Yes. Cache any track or playlist from within the app and it stays stored locally on your device with square cover art and synced lyrics so you can play it without an internet connection.",
        },
      },
      {
        "@type": "Question",
        name: "Does Pulse collect my personal data?",
        acceptedAnswer: {
          "@type": "Answer",
          text: "Pulse uses Firebase Authentication, Analytics, and Crashlytics to manage your account, sync your profile, and improve app stability — with zero advertising trackers.",
        },
      },
      {
        "@type": "Question",
        name: "Where can I report a bug or request a feature?",
        acceptedAnswer: {
          "@type": "Answer",
          text: "Use the built-in Announcements & Communication system inside Pulse (tap the bell icon on the Profile page), open an issue on GitHub, or email support.pulse.music.app@gmail.com.",
        },
      },
      {
        "@type": "Question",
        name: "Is this website the only official source?",
        acceptedAnswer: {
          "@type": "Answer",
          text: "Pulse's official sources are this website, the official GitHub repository, and Obtainium.",
        },
      },
    ],
  };

  return (
    <main className="mx-auto max-w-4xl px-6 py-14">
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: JSON.stringify(faqJsonLd) }}
      />
      <div className="mb-10 text-center">
        <div className="mb-4 inline-flex items-center gap-2 rounded-full border border-pulseSoft/35 bg-pulseViolet/20 px-4 py-1.5 text-xs font-bold tracking-wider text-pulseSoft">
          <Sparkles className="h-3.5 w-3.5" />
          ABOUT PULSE
        </div>
        <h1 className="mb-3 text-4xl font-extrabold tracking-tight sm:text-5xl">
          About <span className="pulse-grad-text">Pulse</span>
        </h1>
        <p className="text-sm text-white/65 sm:text-base">
          Pulse is a personal open-source project, created and run by one developer.
        </p>
      </div>

      <article className="glass-card space-y-7 rounded-3xl p-7 text-sm leading-relaxed text-white/75 sm:p-10 sm:text-base">
        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">What is Pulse?</h2>
          <p>
            Pulse is a free, open-source music player for Android and Windows that lets you search
            for songs, stream them, build playlists, read 3D-flip synced lyrics, identify tracks
            with Rust audio recognition, and cache tracks for offline listening. Built with
            Flutter and Rust around a sleek OLED glassmorphic UI, it includes a squiggly wave
            seekbar, custom DJ crossfade, a 10-band equalizer, and instant session resume.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">Our mission</h2>
          <p>
            We believe a music app should feel alive, fast, and respectful. Pulse has no
            advertisements and no paywalls. All of the application&apos;s source code is public on
            GitHub under the GPL-3.0 license, so anyone can inspect, audit, improve, or fork it.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">Who builds it?</h2>
          <p>
            Pulse is a personal project — it is not a company or a commercial service. It was
            created and is maintained by <strong className="text-white">Ashutosh Pathak</strong>, an
            independent developer, with support for 30 languages and feedback from our community of
            listeners. Contributions of any kind, such as code, translations, bug reports, and
            ideas, are welcome on{" "}
            <a
              href="https://github.com/its-ashutosh-pathak/Pulse"
              target="_blank"
              rel="noopener noreferrer"
              className="text-pulseSoft hover:underline"
            >
              GitHub
            </a>
            .
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">What this website is for</h2>
          <p>
            This website is the home of my personal project. It showcases Pulse&apos;s features,
            links to official downloads, and celebrates our Top 25 Founding Listeners in the{" "}
            <Link href="/hall-of-fame" className="text-pulseSoft hover:underline">
              Pulse Hall of Fame
            </Link>
            . Pulse&apos;s official download sources are{" "}
            <a
              href="https://github.com/its-ashutosh-pathak/Pulse/releases/latest"
              target="_blank"
              rel="noopener noreferrer"
              className="text-pulseSoft hover:underline"
            >
              GitHub Releases
            </a>{" "}
            and{" "}
            <a href={OBTAINIUM_URL} className="text-pulseSoft hover:underline">
              Obtainium
            </a>
            .
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">Supporting the project</h2>
          <p>
            Pulse is developed in spare time and kept free for everyone. If you enjoy it, you can{" "}
            <a
              href="https://github.com/its-ashutosh-pathak/Pulse"
              target="_blank"
              rel="noopener noreferrer"
              className="text-pulseSoft hover:underline"
            >
              star the repository on GitHub
            </a>
            ,{" "}
            <Link href="/share" className="text-pulseSoft hover:underline">
              share Pulse with friends
            </Link>
            , or contribute code and translations.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">Content disclaimer</h2>
          <p>
            Pulse does not host any music files on this website or on its own servers. The app is a
            client that accesses publicly available content. Users are responsible for complying
            with the laws and terms of service that apply in their country.
          </p>
        </section>

        <div className="flex flex-wrap items-center gap-3 border-t border-white/10 pt-5 text-xs text-white/60">
          <Heart className="h-4 w-4 text-pulseOrchid" />
          <span>
            Questions or feedback? Reach out at{" "}
            <a
              href="mailto:support.pulse.music.app@gmail.com"
              className="font-semibold text-pulseSoft hover:underline"
            >
              support.pulse.music.app@gmail.com
            </a>
          </span>
        </div>
      </article>

      <FaqAccordion />

      <div className="mt-10 text-center">
        <Link
          href="/"
          className="inline-flex items-center gap-2 rounded-xl border border-white/15 bg-white/5 px-5 py-2.5 text-xs font-bold text-white transition hover:bg-white/10"
        >
          ← Back to Pulse Home
        </Link>
      </div>
    </main>
  );
}

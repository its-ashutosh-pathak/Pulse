"use client";

import { useState } from "react";
import Link from "next/link";
import { HelpCircle, Plus, X } from "lucide-react";

const OBTAINIUM_URL =
  "https://apps.obtainium.imranr.dev/redirect?r=obtainium://app/%7B%22id%22%3A%22com.ashutosh.pulse%22%2C%22url%22%3A%22https%3A%2F%2Fgithub.com%2Fits-ashutosh-pathak%2FPulse%22%2C%22author%22%3A%22its-ashutosh-pathak%22%2C%22name%22%3A%22Pulse%22%7D";

interface FaqItem {
  question: string;
  answer: React.ReactNode;
}

const FAQ_ITEMS: FaqItem[] = [
  {
    question: "Is Pulse really free?",
    answer:
      "Yes. Pulse is free and open source under the GPL-3.0 license. There are no subscriptions, in-app purchases, or advertisements inside the app.",
  },
  {
    question: "Which platforms are supported?",
    answer: (
      <>
        Pulse is available for Android (APK) and Windows (EXE). Grab the latest builds from{" "}
        <a
          href="https://github.com/its-ashutosh-pathak/Pulse/releases/latest"
          target="_blank"
          rel="noopener noreferrer"
          className="text-pulseSoft hover:underline"
        >
          GitHub Releases
        </a>{" "}
        or install via{" "}
        <a href={OBTAINIUM_URL} className="text-pulseSoft hover:underline">
          Obtainium
        </a>{" "}
        for automatic updates.
      </>
    ),
  },
  {
    question: "Can I listen offline?",
    answer:
      "Yes. Cache any track or playlist from within the app and it stays stored locally on your device with square cover art and synced lyrics so you can play it without an internet connection.",
  },
  {
    question: "Does Pulse collect my personal data?",
    answer: (
      <>
        Pulse uses Firebase Authentication, Analytics, and Crashlytics to manage your account, sync
        your profile, and improve app stability — with zero advertising trackers. Read our{" "}
        <Link href="/privacy-policy" className="text-pulseSoft hover:underline">
          Privacy Policy
        </Link>{" "}
        for full details.
      </>
    ),
  },
  {
    question: "Where can I report a bug or request a feature?",
    answer: (
      <>
        You can use the built-in{" "}
        <strong className="text-white">Announcements &amp; Communication</strong> system right
        inside the Pulse app (tap the <strong className="text-white">bell icon</strong> on the
        Profile page) to report bugs or request features directly. You can also open an issue on{" "}
        <a
          href="https://github.com/its-ashutosh-pathak/Pulse/issues"
          target="_blank"
          rel="noopener noreferrer"
          className="text-pulseSoft hover:underline"
        >
          GitHub
        </a>{" "}
        or email us at{" "}
        <a
          href="mailto:support.pulse.music.app@gmail.com?subject=Pulse%20Feedback"
          className="text-pulseSoft hover:underline"
        >
          support.pulse.music.app@gmail.com
        </a>
        .
      </>
    ),
  },
  {
    question: "Is this website the only official source?",
    answer: (
      <>
        Pulse&apos;s official sources are this website, our{" "}
        <a
          href="https://github.com/its-ashutosh-pathak/Pulse"
          target="_blank"
          rel="noopener noreferrer"
          className="text-pulseSoft hover:underline"
        >
          GitHub repository
        </a>
        , and Obtainium. Be careful with modified copies of the app from other sites.
      </>
    ),
  },
];

export function FaqAccordion() {
  const [openIndices, setOpenIndices] = useState<number[]>([0]);

  const toggle = (idx: number) => {
    setOpenIndices((prev) =>
      prev.includes(idx) ? prev.filter((i) => i !== idx) : [...prev, idx],
    );
  };

  return (
    <section id="faq" className="mt-16">
      <div className="mb-8 flex items-center justify-center gap-3 text-center">
        <div className="grid h-10 w-10 place-items-center rounded-2xl border border-pulseSoft/35 bg-pulseViolet/20 text-pulseSoft">
          <HelpCircle className="h-5 w-5" />
        </div>
        <h2 className="text-3xl font-extrabold tracking-tight sm:text-4xl">
          Frequently Asked <span className="pulse-grad-text">Questions</span>
        </h2>
      </div>

      <div className="space-y-3">
        {FAQ_ITEMS.map((item, idx) => {
          const isOpen = openIndices.includes(idx);
          return (
            <div
              key={item.question}
              className="glass-card overflow-hidden rounded-2xl transition hover:border-pulseSoft/40"
            >
              <button
                type="button"
                onClick={() => toggle(idx)}
                className="flex w-full items-center justify-between gap-4 px-6 py-4 text-left"
              >
                <span className="text-sm font-bold text-white sm:text-base">{item.question}</span>
                <span className="shrink-0 text-pulseSoft">
                  {isOpen ? <X className="h-4 w-4" /> : <Plus className="h-4 w-4" />}
                </span>
              </button>
              {isOpen && (
                <div className="border-t border-white/[0.06] px-6 py-4 text-sm leading-relaxed text-white/70">
                  {item.answer}
                </div>
              )}
            </div>
          );
        })}
      </div>
    </section>
  );
}

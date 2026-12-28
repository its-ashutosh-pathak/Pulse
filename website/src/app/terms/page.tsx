import type { Metadata } from "next";
import Link from "next/link";
import { FileText } from "lucide-react";

export const metadata: Metadata = {
  title: "Terms of Use — Pulse",
  description: "Terms of Use for Pulse Music and its official website.",
  alternates: {
    canonical: "/terms",
  },
};

const OBTAINIUM_URL =
  "https://apps.obtainium.imranr.dev/redirect?r=obtainium://app/%7B%22id%22%3A%22com.ashutosh.pulse%22%2C%22url%22%3A%22https%3A%2F%2Fgithub.com%2Fits-ashutosh-pathak%2FPulse%22%2C%22author%22%3A%22its-ashutosh-pathak%22%2C%22name%22%3A%22Pulse%22%7D";

export default function TermsOfUsePage() {
  return (
    <main className="mx-auto max-w-4xl px-6 py-14">
      <div className="mb-10 text-center">
        <div className="mb-4 inline-flex items-center gap-2 rounded-full border border-pulseSoft/35 bg-pulseViolet/20 px-4 py-1.5 text-xs font-bold tracking-wider text-pulseSoft">
          <FileText className="h-3.5 w-3.5" />
          TERMS OF USE
        </div>
        <h1 className="mb-2 text-3xl font-extrabold tracking-tight sm:text-4xl">
          Terms of Use for <span className="pulse-grad-text">Pulse</span>
        </h1>
        <p className="text-sm text-white/60">Last updated: December 2026</p>
      </div>

      <article className="glass-card space-y-6 rounded-3xl p-7 text-sm leading-relaxed text-white/75 sm:p-10 sm:text-base">
        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">1. Acceptance of Terms</h2>
          <p>
            Pulse is a personal, non-commercial, open-source project by{" "}
            <strong className="text-white">Ashutosh Pathak</strong>. By using this website or the
            Pulse app, you agree to these terms. If you do not agree, please do not use them.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">2. License</h2>
          <p>
            The Pulse application is free software released under the{" "}
            <a
              href="https://github.com/its-ashutosh-pathak/Pulse/blob/main/LICENSE"
              target="_blank"
              rel="noopener noreferrer"
              className="text-pulseSoft hover:underline"
            >
              GNU General Public License v3.0
            </a>
            . You may use, study, modify, and share it under the conditions of that license. The
            text and design of this website are provided for informational purposes about the
            project.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">3. Acceptable Use</h2>
          <p>
            You agree to use Pulse lawfully and to respect the rights of artists and content owners.
            You are solely responsible for how you use the app and for complying with the copyright
            laws and the terms of any third-party service in your country.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">4. Content</h2>
          <p>
            Pulse does not host, upload, or distribute copyrighted music files. The app is a client
            that accesses publicly available metadata and content provided by third parties, and is
            not affiliated with or endorsed by any third-party media platform. If you are a rights
            holder with a concern, please contact us at{" "}
            <a
              href="mailto:support.pulse.music.app@gmail.com?subject=Pulse%20Content%20Inquiry"
              className="font-semibold text-pulseSoft hover:underline"
            >
              support.pulse.music.app@gmail.com
            </a>
            .
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">5. Official Downloads</h2>
          <p>
            Download Pulse only from the official{" "}
            <a
              href="https://github.com/its-ashutosh-pathak/Pulse/releases/latest"
              target="_blank"
              rel="noopener noreferrer"
              className="text-pulseSoft hover:underline"
            >
              GitHub repository
            </a>{" "}
            or via{" "}
            <a href={OBTAINIUM_URL} className="text-pulseSoft hover:underline">
              Obtainium
            </a>
            . We are not responsible for modified or unofficial builds from other sources.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">6. No Warranty</h2>
          <p>
            The software and this website are provided &ldquo;as is&rdquo;, without warranty of any
            kind. To the maximum extent permitted by law, the developer is not liable for any damages
            arising from their use.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">7. External Links</h2>
          <p>
            This website links to third-party sites (such as GitHub and Firebase). We do not control
            and are not responsible for their content or practices.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">8. Advertising</h2>
          <p>
            Neither the Pulse app nor this website displays third-party advertisements. See our{" "}
            <Link href="/privacy-policy" className="text-pulseSoft hover:underline">
              Privacy Policy
            </Link>{" "}
            for details on how data is handled.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">9. Changes</h2>
          <p>
            We may update these terms at any time. Continued use of the website or the app means you
            accept the updated terms.
          </p>
        </section>
      </article>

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

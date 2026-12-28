import type { Metadata } from "next";
import Link from "next/link";
import { ShieldCheck } from "lucide-react";

export const metadata: Metadata = {
  title: "Privacy Policy — Pulse",
  description: "Privacy Policy for Pulse music streaming application.",
  alternates: {
    canonical: "/privacy-policy",
  },
};

export default function PrivacyPolicyPage() {
  return (
    <main className="mx-auto max-w-4xl px-6 py-14">
      <div className="mb-10 text-center">
        <div className="mb-4 inline-flex items-center gap-2 rounded-full border border-pulseSoft/35 bg-pulseViolet/20 px-4 py-1.5 text-xs font-bold tracking-wider text-pulseSoft">
          <ShieldCheck className="h-3.5 w-3.5" />
          PRIVACY POLICY
        </div>
        <h1 className="mb-2 text-3xl font-extrabold tracking-tight sm:text-4xl">
          Privacy Policy for <span className="pulse-grad-text">Pulse</span>
        </h1>
        <p className="text-sm text-white/60">Effective Date: December 2026</p>
      </div>

      <article className="glass-card space-y-6 rounded-3xl p-7 text-sm leading-relaxed text-white/75 sm:p-10 sm:text-base">
        <p>
          Welcome to Pulse. This Privacy Policy outlines how we collect, use, disclose, and
          safeguard your personal information when you use our mobile application (the
          &ldquo;App&rdquo;). Please read this Privacy Policy carefully. By accessing or using the
          App, you signify your understanding and agreement to the practices described in this
          Privacy Policy. If you do not agree with the terms of this Privacy Policy, please do not
          use the application.
        </p>

        <section className="space-y-3">
          <h2 className="text-lg font-extrabold text-white">1. Information We Collect</h2>

          <div className="space-y-2">
            <h3 className="text-base font-bold text-pulseSoft">A. Personal Data</h3>
            <p>
              When you register for an account, we may collect personally identifiable information,
              including but not limited to your:
            </p>
            <ul className="list-disc space-y-1 pl-6 text-white/70">
              <li>Name</li>
              <li>Email address</li>
            </ul>
            <p>
              This information is primarily collected and managed through secure third-party
              authentication services, such as Firebase Authentication.
            </p>
          </div>

          <div className="space-y-2">
            <h3 className="text-base font-bold text-pulseSoft">B. Usage Data and Analytics</h3>
            <p>
              We automatically collect certain information regarding your interaction with the App,
              which may include:
            </p>
            <ul className="list-disc space-y-1 pl-6 text-white/70">
              <li>Media preferences, such as songs, playlists, and artists you engage with.</li>
              <li>
                Feature utilization, including offline caching activities and listening statistics.
              </li>
              <li>
                Device information, such as your mobile device type and operating system version.
              </li>
              <li>Diagnostic data, including crash reports and overall performance metrics.</li>
            </ul>
            <p>
              We utilize third-party tools, such as Firebase Analytics and Crashlytics, to aggregate
              this data to enhance app performance and optimize user experience.
            </p>
          </div>

          <div className="space-y-2">
            <h3 className="text-base font-bold text-pulseSoft">C. Voice Data</h3>
            <p>
              If you utilize the voice search feature (via Speech-to-Text), the App processes your
              voice input to transcribe it into text. This processing may occur locally on your
              device or be facilitated through third-party speech recognition APIs. We do not
              record, store, or retain your voice audio files on our servers.
            </p>
          </div>

          <div className="space-y-2">
            <h3 className="text-base font-bold text-pulseSoft">D. Local Storage</h3>
            <p>
              To enable features such as offline playback and personalized settings, the App stores
              certain data—including cached media, listening history, and user
              preferences—locally on your device.
            </p>
          </div>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">2. How We Use Your Information</h2>
          <p>We use the collected information for various purposes, including to:</p>
          <ul className="list-disc space-y-1 pl-6 text-white/70">
            <li>Create, manage, and authenticate your account.</li>
            <li>Provide, operate, and maintain the App&apos;s core functionalities.</li>
            <li>Improve, personalize, and expand the App&apos;s features and user interface.</li>
            <li>Monitor and analyze usage trends and user interactions.</li>
            <li>Provide user support and respond to inquiries.</li>
            <li>Ensure the technical functionality, security, and integrity of the App.</li>
          </ul>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">3. Third-Party Services</h2>
          <p>
            The App integrates with and relies upon third-party services that may independently
            collect information to identify you. These providers include:
          </p>
          <ul className="list-disc space-y-2 pl-6 text-white/70">
            <li>
              <strong className="text-white">Firebase (Google LLC):</strong> We employ Firebase for
              authentication, database management (Firestore), and analytical services. We encourage
              you to review the{" "}
              <a
                href="https://firebase.google.com/support/privacy"
                target="_blank"
                rel="noopener noreferrer"
                className="text-pulseSoft hover:underline"
              >
                Firebase Privacy Policy
              </a>{" "}
              for more details.
            </li>
            <li>
              <strong className="text-white">Third-Party Media Access:</strong> The application may
              access publicly available media information or content through third-party services to
              provide streaming functionality. Pulse is an independent application and is not
              affiliated, partnered, endorsed, or authorized by these third-party media platforms
              (such as Google or YouTube). Your interactions with these third-party services may be
              subject to their respective privacy policies and terms of use.
            </li>
          </ul>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">4. Data Security</h2>
          <p>
            We implement commercially reasonable administrative, technical, and physical security
            measures designed to protect your personal information. However, please be aware that no
            security measures are entirely infallible, and no method of data transmission over the
            internet or electronic storage can be guaranteed against unauthorized interception or
            misuse.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">
            5. Your Data Rights &amp; Account Deletion
          </h2>
          <p>You retain rights concerning the personal data we hold about you:</p>
          <ul className="list-disc space-y-1 pl-6 text-white/70">
            <li>
              <strong className="text-white">Account Deletion:</strong> You may request deletion of
              your account and associated personal data by contacting us at{" "}
              <a
                href="mailto:support.pulse.music.app@gmail.com?subject=Pulse%20Account%20Deletion%20Request"
                className="font-semibold text-pulseSoft hover:underline"
              >
                support.pulse.music.app@gmail.com
              </a>
              .
            </li>
            <li>
              <strong className="text-white">Local Data:</strong> You may delete cached media
              and clear search history directly within the App, or remove all locally stored data
              (including listening history) at any time by clearing the App&apos;s storage via your
              device settings.
            </li>
          </ul>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">6. Children&apos;s Privacy</h2>
          <p>
            The App is not intended for use by children under 13 years of age. We do not knowingly
            solicit or collect personal information from children under 13. If we become aware that
            we have collected personal information from a child under the age of 13, we will take
            reasonable steps to delete that information promptly. If you believe that a child has
            provided us with personal information, please contact us immediately.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">
            7. Jurisdiction and Data Transfer
          </h2>
          <p>
            The App is operated from India. By using the application, you acknowledge and expressly
            consent to the processing, transfer, and storage of your information in India and
            potentially other jurisdictions, as described in this Privacy Policy. Privacy laws in
            these jurisdictions may differ from those in your country of residence.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="text-lg font-extrabold text-white">8. Contact Us</h2>
          <p>
            If you have any questions, comments, or concerns regarding this Privacy Policy or our
            data practices, please contact us at:
          </p>
          <p>
            Email:{" "}
            <a
              href="mailto:support.pulse.music.app@gmail.com"
              className="font-semibold text-pulseSoft hover:underline"
            >
              support.pulse.music.app@gmail.com
            </a>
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

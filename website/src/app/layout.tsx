import type { Metadata } from "next";
import { Plus_Jakarta_Sans } from "next/font/google";
import "./globals.css";
import { Navbar } from "@/components/Navbar";
import { Footer } from "@/components/Footer";
import { getPulseGitHubData } from "@/lib/github";
import { getSiteUrl } from "@/lib/site";

const jakarta = Plus_Jakarta_Sans({
  subsets: ["latin"],
  variable: "--font-jakarta",
  weight: ["400", "500", "600", "700", "800"],
});

const siteUrl = getSiteUrl();

export const metadata: Metadata = {
  metadataBase: new URL(siteUrl),
  title: {
    default: "Pulse — Free Open-Source Music Player for Android & Windows",
    template: "%s",
  },
  description:
    "Pulse is a free, ad-free, open-source music player for Android & Windows built with Flutter and Rust — featuring 3D-flip synced lyrics, 10-band EQ, DJ crossfade, offline caching, Spotify & YouTube Music playlist import, and audio recognition.",
  keywords: [
    "Pulse music player",
    "Pulse app",
    "open source music player",
    "ad-free music streaming app",
    "free music app Android",
    "Flutter music player",
    "offline music player Windows Android",
    "synced lyrics music player",
    "Spotify playlist import",
    "YouTube Music open source client",
    "Ashutosh Pathak Pulse",
  ],
  authors: [{ name: "Ashutosh Pathak", url: "https://github.com/its-ashutosh-pathak" }],
  creator: "Ashutosh Pathak",
  publisher: "Ashutosh Pathak",
  verification: {
    google: "r-YEBe5DV5u0fec8expH80cOr8BIDZJwqF0b2b8nC5g",
  },
  robots: {
    index: true,
    follow: true,
    googleBot: {
      index: true,
      follow: true,
      "max-image-preview": "large",
      "max-snippet": -1,
      "max-video-preview": -1,
    },
  },
  icons: {
    icon: "/icon.png",
    shortcut: "/icon.png",
    apple: "/icon.png",
  },
  openGraph: {
    type: "website",
    siteName: "Pulse Music",
    url: siteUrl,
    title: "Pulse — Free Open-Source Music Player for Android & Windows",
    description:
      "Ad-free, open-source music player with 3D-flip synced lyrics, custom DJ crossfade, 10-band EQ, offline caching & Rust audio recognition.",
    images: [
      {
        url: "https://raw.githubusercontent.com/its-ashutosh-pathak/Pulse/main/assets/PULSE.png",
        width: 1280,
        height: 640,
        alt: "Pulse Music Player",
      },
    ],
  },
  twitter: {
    card: "summary_large_image",
    title: "Pulse — Free Open-Source Music Player",
    description:
      "Ad-free, open-source music player for Android & Windows with 3D-flip synced lyrics, 10-band EQ, offline caching & Rust audio recognition.",
    images: [
      "https://raw.githubusercontent.com/its-ashutosh-pathak/Pulse/main/assets/PULSE.png",
    ],
  },
};

export default async function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  const gh = await getPulseGitHubData();

  return (
    <html lang="en" className={jakarta.variable}>
      <body className="min-h-screen bg-oled font-sans text-white antialiased">
        <div
          className="pointer-events-none fixed inset-0 -z-10"
          style={{
            background:
              "radial-gradient(700px circle at 16% 12%, rgba(134, 90, 164, 0.22), transparent 60%), radial-gradient(620px circle at 86% 24%, rgba(208, 28, 255, 0.14), transparent 55%), radial-gradient(720px circle at 50% 88%, rgba(134, 90, 164, 0.12), transparent 60%)",
          }}
        />
        <Navbar latestTag={gh.latestTag} releaseUrl={gh.releasePageUrl} />
        {children}
        <Footer />
      </body>
    </html>
  );
}

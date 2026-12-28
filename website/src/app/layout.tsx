import type { Metadata } from "next";
import { Plus_Jakarta_Sans } from "next/font/google";
import "./globals.css";
import { Navbar } from "@/components/Navbar";
import { Footer } from "@/components/Footer";
import { getPulseGitHubData } from "@/lib/github";

const jakarta = Plus_Jakarta_Sans({
  subsets: ["latin"],
  variable: "--font-jakarta",
  weight: ["400", "500", "600", "700", "800"],
});

export const metadata: Metadata = {
  title: "Pulse — Feel Every Beat | Open-Source Music Player",
  description:
    "Open-source Flutter music player for Android & Windows with 3D-flip synced lyrics, squiggly wave seekbar, DJ crossfade, 10-band EQ, offline caching & Rust audio recognition.",
  icons: {
    icon: "/icon.png",
    shortcut: "/icon.png",
    apple: "/icon.png",
  },
  openGraph: {
    title: "Pulse — Open-Source Music Player",
    description:
      "3D-flip synced lyrics, custom DJ crossfade, 10-band EQ, offline caching & cloud sync for Android & Windows.",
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

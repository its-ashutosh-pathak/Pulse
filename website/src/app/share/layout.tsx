import type { Metadata } from "next";

export const metadata: Metadata = {
  title: "Share Pulse — Open-Source Music Player",
  description: "Share Pulse with friends and download the latest release.",
  robots: {
    index: false,
    follow: true,
  },
};

export default function ShareLayout({ children }: { children: React.ReactNode }) {
  return children;
}
